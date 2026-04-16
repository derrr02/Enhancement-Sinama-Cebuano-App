import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'api_config.dart';
import 'cebuano_cnn_service.dart';
import 'cebuano_speech_recognizer.dart';
import 'vosk_speech_recognizer.dart';
import '../data/word_repository.dart';

/// Hybrid speech service:
/// - Cebuano: Python API CNN (with offline fallback)
/// - Tagalog & English: Offline Vosk models
class SpeechService {
  static final SpeechService _instance = SpeechService._internal();
  factory SpeechService() => _instance;
  SpeechService._internal();

  final FlutterTts _tts = FlutterTts();
  final AudioRecorder _recorder = AudioRecorder();
  final CebuanoSpeechRecognizer _cebuanoRecognizer = CebuanoSpeechRecognizer();
  final VoskSpeechRecognizer _voskRecognizer = VoskSpeechRecognizer();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final WordRepository _repository = WordRepository();

  bool _isListening = false;
  bool _isInitialized = false;
  bool _isCebuanoInitialized = false;
  bool _isVoskInitialized = false;
  bool _isTtsInitialized = false;
  String? _currentRecordingPath;
  String? _currentLanguage;
  StreamSubscription<Amplitude>? _cebuanoAmplitudeSubscription;
  bool _cebuanoSpeechDetected = false;
  bool _isStoppingCebuano = false;
  DateTime? _lastCebuanoVoiceAt;
  DateTime? _cebuanoListeningStartedAt;
  // Callback fired when the recording file is saved but before TFLite runs.
  // Lets the UI switch from "recording" to "processing" state.
  VoidCallback? _cebuanoOnRecordingStopped;
  Map<String, String>? _cebuanoAudioPathIndex;
  Map<String, String>? _sinamaAudioPathIndex;

  static const double _cebuanoVoiceThresholdDb = -35.0;
  static const Duration _cebuanoSilenceDuration = Duration(milliseconds: 900);
  static const Duration _cebuanoMaxListenDuration = Duration(seconds: 8);

  // Language code mapping for TTS
  final Map<String, String> _ttsLanguageCodes = {
    'SINAMA': 'en-US', // Using English as fallback
    'CEBUANO': 'en-US', // Using English as fallback
    'TAGALOG': 'fil-PH', // Filipino/Tagalog
    'ENGLISH': 'en-US',
  };

  /// Initialize Cebuano speech recognition.
  ///
  /// Always returns true once microphone permission is granted — recording
  /// works regardless of whether the embedded TFLite model loads.  When the
  /// model is unavailable the recognition falls back to Hugging Face API.
  Future<bool> initializeCebuanoSpeech() async {
    if (_isCebuanoInitialized) return true;

    try {
      // Microphone permission is the only hard requirement.
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        print('❌ Microphone permission denied');
        return false;
      }

      // Try to load the embedded TFLite model (best effort — offline use).
      // Failure is non-fatal: Hugging Face will handle recognition instead.
      try {
        final tfliteOk = await _cebuanoRecognizer.initialize();
        if (tfliteOk) {
          print(
            '✅ Cebuano offline TFLite model ready '
            '(${_cebuanoRecognizer.availableWords.length} words)',
          );
        } else {
          print('⚠️ TFLite model failed — will use Hugging Face API');
        }
      } catch (e) {
        print('⚠️ TFLite init error ($e) — will use Hugging Face API');
      }

      // Mark as initialized so recording can proceed.
      _isCebuanoInitialized = true;
      return true;
    } catch (e) {
      print('❌ Error initializing Cebuano speech: $e');
      return false;
    }
  }

  /// Initialize Vosk speech recognition (for Tagalog & English)
  Future<bool> initializeVosk(String language) async {
    try {
      // Request microphone permission first
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        print('❌ Microphone permission denied');
        return false;
      }

      print('🔧 Initializing Vosk for $language...');
      bool result = await _voskRecognizer.initialize(language);

      if (result) {
        print('✅ Vosk speech recognition initialized for $language');
        _isVoskInitialized = true;
      } else {
        print('❌ Failed to initialize Vosk for $language');
      }

      return result;
    } catch (e) {
      print('❌ Error initializing Vosk: $e');
      return false;
    }
  }

  /// Initialize speech recognition (both systems)
  Future<bool> initializeSpeech() async {
    if (_isInitialized) return true;

    // Initialize Cebuano system
    final cebuano = await initializeCebuanoSpeech();

    _isInitialized = cebuano;
    return _isInitialized;
  }

  /// Initialize text-to-speech
  Future<bool> initializeTts() async {
    if (_isTtsInitialized) return true;

    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);

      _isTtsInitialized = true;
      return true;
    } catch (e) {
      print('Error initializing TTS: $e');
      return false;
    }
  }

  /// Start listening for speech (routes to appropriate recognition system)
  Future<void> startListening({
    required Function(String) onResult,
    required String language,
    Function()? onError,

    /// Called as soon as the recording stops (before TFLite inference).
    /// Use this to show a processing/loading indicator in the UI.
    VoidCallback? onRecordingStopped,
  }) async {
    if (_isListening) {
      print('Already listening');
      return;
    }

    _currentLanguage = language;

    // Route to appropriate recognition system
    if (language == 'CEBUANO') {
      await _startCebuanoListening(
        onResult: onResult,
        onError: onError,
        onRecordingStopped: onRecordingStopped,
      );
    } else if (language == 'TAGALOG' || language == 'ENGLISH') {
      await _startVoskListening(
        language: language,
        onResult: onResult,
        onError: onError,
      );
    } else {
      print('❌ Language $language not supported for speech recognition');
      onError?.call();
    }
  }

  /// Start Cebuano offline recognition (existing implementation)
  Future<void> _startCebuanoListening({
    required Function(String) onResult,
    Function()? onError,
    VoidCallback? onRecordingStopped,
  }) async {
    _cebuanoOnRecordingStopped = onRecordingStopped;
    if (!_isCebuanoInitialized) {
      final initialized = await initializeCebuanoSpeech();
      if (!initialized) {
        print('❌ Cebuano speech recognition not initialized');
        onError?.call();
        return;
      }
    }

    try {
      // Check if recorder has permission
      if (!await _recorder.hasPermission()) {
        print('❌ No recording permission');
        onError?.call();
        return;
      }

      // Create temporary file for recording
      final tempDir = await getTemporaryDirectory();
      _currentRecordingPath =
          '${tempDir.path}/recording_${DateTime.now().millisecondsSinceEpoch}.wav';

      // Start recording with 22050Hz sample rate (must match training pipeline)
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 22050,
          numChannels: 1,
          bitRate: 128000,
        ),
        path: _currentRecordingPath!,
      );

      _isListening = true;
      _cebuanoSpeechDetected = false;
      _isStoppingCebuano = false;
      _lastCebuanoVoiceAt = null;
      _cebuanoListeningStartedAt = DateTime.now();

      await _cebuanoAmplitudeSubscription?.cancel();
      _cebuanoAmplitudeSubscription = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 200))
          .listen((amplitude) {
            if (!_isListening || _currentLanguage != 'CEBUANO') return;
            if (_isStoppingCebuano) return;

            final now = DateTime.now();

            if (_cebuanoListeningStartedAt != null &&
                now.difference(_cebuanoListeningStartedAt!) >=
                    _cebuanoMaxListenDuration) {
              _autoStopCebuano(onResult: onResult, onError: onError);
              return;
            }

            if (amplitude.current > _cebuanoVoiceThresholdDb) {
              _cebuanoSpeechDetected = true;
              _lastCebuanoVoiceAt = now;
              return;
            }

            if (_cebuanoSpeechDetected && _lastCebuanoVoiceAt != null) {
              final silentFor = now.difference(_lastCebuanoVoiceAt!);
              if (silentFor >= _cebuanoSilenceDuration) {
                _autoStopCebuano(onResult: onResult, onError: onError);
              }
            }
          });

      print('🎤 Cebuano recording started: $_currentRecordingPath');
    } catch (e) {
      print('❌ Error starting Cebuano recording: $e');
      _isListening = false;
      onError?.call();
    }
  }

  /// Start Vosk recognition (for Tagalog & English)
  Future<void> _startVoskListening({
    required String language,
    required Function(String) onResult,
    Function()? onError,
  }) async {
    // Initialize Vosk for this language if needed
    final initialized = await initializeVosk(language);
    if (!initialized) {
      print('❌ Vosk not initialized for $language');
      onError?.call();
      return;
    }

    try {
      _isListening = true;
      print('🎤 $language Vosk listening started');

      await _voskRecognizer.startListening(
        language: language,
        onResult: (text) {
          final canonicalText = text
              // Normalize quote/apostrophe variants for stable dictionary lookup.
              .replaceAll('\u2018', "'")
              .replaceAll('\u2019', "'")
              .replaceAll('`', "'")
              .replaceAll('´', "'")
              .replaceAll('\u201C', '"')
              .replaceAll('\u201D', '"');

          final recognizedText = canonicalText
              .toLowerCase()
              .trim()
              // Keep apostrophes/quotes because many entries depend on them.
              // Strip only punctuation that is not semantically part of words.
              .replaceAll(RegExp(r'[?!.,;:]'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          print('   Vosk recognized: $recognizedText');
          _isListening = false;
          onResult(recognizedText);
        },
        onPartialResult: (text) {
          print('   Partial: $text');
        },
        onError: () {
          print('❌ Vosk recognition error');
          _isListening = false;
          onError?.call();
        },
      );
    } catch (e) {
      print('❌ Error starting Vosk listening: $e');
      _isListening = false;
      onError?.call();
    }
  }

  /// Stop listening and process the recording
  Future<void> stopListening({
    Function(String)? onResult,
    Function()? onError,
  }) async {
    if (!_isListening) {
      print('Not listening');
      return;
    }

    // Route to appropriate stop method
    if (_currentLanguage == 'CEBUANO') {
      await _stopCebuanoListening(onResult: onResult, onError: onError);
    } else if (_currentLanguage == 'TAGALOG' || _currentLanguage == 'ENGLISH') {
      await _stopVoskListening();
    }
  }

  /// Stop Cebuano offline recognition
  Future<void> _stopCebuanoListening({
    Function(String)? onResult,
    Function()? onError,
  }) async {
    try {
      await _cebuanoAmplitudeSubscription?.cancel();
      _cebuanoAmplitudeSubscription = null;

      // Stop recording
      final path = await _recorder.stop();
      _isListening = false;
      _cebuanoSpeechDetected = false;
      _lastCebuanoVoiceAt = null;
      _cebuanoListeningStartedAt = null;

      // Notify UI: recording is done, TFLite inference is about to start.
      final onStopped = _cebuanoOnRecordingStopped;
      _cebuanoOnRecordingStopped = null;
      onStopped?.call();

      if (path == null || _currentRecordingPath == null) {
        print('❌ No recording path');
        onError?.call();
        return;
      }

      print('🎤 Cebuano recording stopped: $path');

      // Recognize speech using offline TFLite model.
      print('🔍 Processing Cebuano audio...');
      final recognizedWord = await _recognizeCebuanoWithFallback(path);

      if (recognizedWord != null && recognizedWord.isNotEmpty) {
        print('✅ Recognized: $recognizedWord');
        onResult?.call(recognizedWord);
      } else {
        print('❌ Recognition failed from both API and offline fallback');
        onError?.call();
      }

      // Clean up recording file
      try {
        await File(path).delete();
      } catch (e) {
        print('Warning: Could not delete recording file: $e');
      }
      _currentRecordingPath = null;
    } catch (e) {
      print('❌ Error processing Cebuano recording: $e');
      _isListening = false;
      onError?.call();
    }
  }

  Future<void> _autoStopCebuano({
    Function(String)? onResult,
    Function()? onError,
  }) async {
    if (_isStoppingCebuano || !_isListening) return;

    _isStoppingCebuano = true;
    try {
      await _stopCebuanoListening(onResult: onResult, onError: onError);
    } finally {
      _isStoppingCebuano = false;
    }
  }

  Future<String?> _recognizeCebuanoWithFallback(String path) async {
    // ── Strategy 1: Hugging Face Space API (primary — hosted FastAPI) ──
    if (!ApiConfig.forceOfflineStt) {
      try {
        print('🌐 Sending to Hugging Face Space...');
        final word = await CebuanoCNNService.recognizeAudioViaHuggingFace(path);
        if (word.trim().isNotEmpty) {
          print('✅ Recognized via Hugging Face Space: ${word.trim()}');
          return word.trim();
        }
      } catch (e) {
        print('⚠️ Hugging Face Space failed: $e');
      }

      // Strategy 1b: HF Inference API (direct model call with token)
      try {
        print('🌐 Trying Hugging Face Inference API...');
        final word = await CebuanoCNNService.recognizeAudioViaInferenceApi(
          path,
        );
        if (word.trim().isNotEmpty) {
          print('✅ Recognized via Hugging Face Inference API: ${word.trim()}');
          return word.trim();
        }
      } catch (e) {
        print('⚠️ Hugging Face Inference API failed: $e');
      }

      // Strategy 1c: Local Python server (same WiFi, faster than HF)
      try {
        final apiOnline = await CebuanoCNNService.isServerOnline();
        if (apiOnline) {
          final word = await CebuanoCNNService.recognizeAudio(path);
          if (word.trim().isNotEmpty) {
            print('✅ Recognized via local server');
            return word.trim();
          }
        }
      } catch (e) {
        print('⚠️ Local server recognition failed: $e');
      }
    }

    // ── Strategy 2: Embedded TFLite model (offline fallback) ──
    if (_cebuanoRecognizer.isInitialized) {
      try {
        final result = await _cebuanoRecognizer.recognizeFromFile(path);
        if (result['success'] == true) {
          final word = (result['word'] as String).trim();
          if (word.isNotEmpty) {
            print('✅ Recognized via embedded TFLite model');
            return word;
          }
        }
      } catch (e) {
        print('⚠️ Offline TFLite recognition failed: $e');
      }
    }

    return null;
  }

  /// Stop Vosk recognition (for Tagalog & English)
  Future<void> _stopVoskListening() async {
    try {
      await _voskRecognizer.stopListening();
      _isListening = false;
      print('🎤 Vosk listening stopped');
    } catch (e) {
      print('❌ Error stopping Vosk: $e');
      _isListening = false;
    }
  }

  /// Check if currently listening
  bool get isListening => _isListening;

  /// Check if speech recognition is available
  Future<bool> isAvailable() async {
    // If either recognition system is already ready, report available.
    if (_isInitialized || _isCebuanoInitialized || _isVoskInitialized) {
      return true;
    }
    return await initializeSpeech();
  }

  /// Speak text using TTS
  Future<void> speak(String text, {String? language}) async {
    if (text.isEmpty) return;

    // If speaking Sinama, try to play recorded audio first
    if (language != null && language.toUpperCase() == 'SINAMA') {
      final success = await _playSinamaRecordedAudio(text);
      if (success) {
        return; // Successfully played recorded audio
      }
      // If no recorded audio found, fall back to TTS
      print('⚠️ No recorded audio for "$text", falling back to TTS');
    }

    // If speaking Cebuano, try to play recorded audio first
    if (language != null && language.toUpperCase() == 'CEBUANO') {
      final success = await _playCebuanoRecordedAudio(text);
      if (success) {
        return; // Successfully played recorded audio
      }
      // Strict mode: Cebuano output must use recorded audio only.
      print('⚠️ No Cebuano recorded audio for "$text". Skipping TTS fallback.');
      return;
    }

    if (!_isTtsInitialized) {
      await initializeTts();
    }

    try {
      // Set language if provided
      if (language != null) {
        final localeId = _ttsLanguageCodes[language.toUpperCase()] ?? 'en-US';
        await _tts.setLanguage(localeId);
      }

      await _tts.speak(text);
    } catch (e) {
      print('Error speaking text: $e');
    }
  }

  /// Play recorded Cebuano audio for a given word
  /// Returns true if audio was played successfully, false if not found
  Future<bool> _playCebuanoRecordedAudio(String word) async {
    try {
      final audioPath = await _getCebuanoAudioPath(word);

      if (audioPath == null || audioPath.isEmpty) {
        print('❌ No audio path found for Cebuano word: "$word"');
        return false;
      }

      print('🔊 Playing recorded Cebuano audio: $audioPath');

      await _audioPlayer.stop();
      await _audioPlayer.play(
        AssetSource(audioPath.replaceFirst('assets/', '')),
      );

      return true;
    } catch (e) {
      print('❌ Error playing Cebuano recorded audio for "$word": $e');
      return false;
    }
  }

  Future<String?> _getCebuanoAudioPath(String word) async {
    _cebuanoAudioPathIndex ??= await _buildCebuanoAudioPathIndex();
    final index = _cebuanoAudioPathIndex!;

    for (final candidate in _buildCebuanoAudioCandidates(word)) {
      final keyVariants = <String>{
        candidate,
        candidate.replaceAll('-', ' '),
        candidate.replaceAll("'", ''),
        candidate.replaceAll('-', ' ').replaceAll("'", ''),
      };

      for (final key in keyVariants) {
        final path = index[key];
        if (path != null) {
          return path;
        }
      }
    }

    // If translation text has punctuation/formatting variants, normalize it
    // against the Cebuano dictionary first, then try the index again.
    final canonicalWord = await _repository.findExactWord(word, 'CEBUANO');
    if (canonicalWord != null && canonicalWord.isNotEmpty) {
      for (final candidate in _buildCebuanoAudioCandidates(canonicalWord)) {
        final keyVariants = <String>{
          candidate,
          candidate.replaceAll('-', ' '),
          candidate.replaceAll("'", ''),
          candidate.replaceAll('-', ' ').replaceAll("'", ''),
        };

        for (final key in keyVariants) {
          final path = index[key];
          if (path != null) {
            return path;
          }
        }
      }
    }

    return null;
  }

  Future<Map<String, String>> _buildCebuanoAudioPathIndex() async {
    final manifestJson = await rootBundle.loadString('AssetManifest.json');
    final manifestMap = jsonDecode(manifestJson) as Map<String, dynamic>;
    final index = <String, String>{};
    const audioRoots = {'assets/cebuRecords/', 'assets/Cebuano_records/'};

    for (final assetPath in manifestMap.keys) {
      if (!audioRoots.any(assetPath.startsWith)) {
        continue;
      }

      if (!(assetPath.endsWith('.wav') || assetPath.endsWith('.mp3'))) {
        continue;
      }

      final pathSegments = assetPath.split('/');
      final filename = pathSegments.last;
      final basename = filename.replaceFirst(
        RegExp(r'\.(wav|mp3)$', caseSensitive: false),
        '',
      );
      final parentFolder = pathSegments.length > 2
          ? pathSegments[pathSegments.length - 2]
          : '';
      final candidates = <String>{basename, parentFolder};

      for (final candidate in candidates) {
        final normalized = _normalizeCebuanoAudioKey(candidate);

        if (normalized.isEmpty) {
          continue;
        }

        index.putIfAbsent(normalized, () => assetPath);
        index.putIfAbsent(normalized.replaceAll('-', ' '), () => assetPath);
        index.putIfAbsent(normalized.replaceAll("'", ''), () => assetPath);
        index.putIfAbsent(
          normalized.replaceAll('-', ' ').replaceAll("'", ''),
          () => assetPath,
        );
      }
    }

    print('✅ Indexed ${index.length} Cebuano audio key variants');
    return index;
  }

  List<String> _buildCebuanoAudioCandidates(String text) {
    final raw = text.trim();
    if (raw.isEmpty) {
      return const [];
    }

    final candidates = <String>[];
    final seen = <String>{};

    void addCandidate(String value) {
      final normalized = _normalizeCebuanoAudioKey(value);
      if (normalized.isEmpty || !seen.add(normalized)) {
        return;
      }
      candidates.add(normalized);
    }

    final cleanedRaw = raw
        .replaceAll('•', '\n')
        .replaceAll(RegExp(r'^\s*[-*]\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    addCandidate(cleanedRaw);
    addCandidate(cleanedRaw.replaceAll(RegExp(r'^[0-9]+[.)]\s*'), '').trim());

    for (final segment in raw.split(RegExp(r'[\n/,;]+'))) {
      final cleanedSegment = segment
          .replaceAll('•', ' ')
          .replaceAll(RegExp(r'^[\s\-–—*]+'), '')
          .replaceAll(RegExp(r'^[0-9]+[.)]\s*'), '')
          .replaceAll(RegExp(r'[?!.,;:"()\[\]{}]+'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      addCandidate(cleanedSegment);
    }

    for (final segment in raw.split(RegExp(r'\s+-\s+|\s+ug\s+|\s+o\s+'))) {
      final cleanedSegment = segment
          .replaceAll(RegExp(r'^[\s\-–—*]+'), '')
          .replaceAll(RegExp(r'^[0-9]+[.)]\s*'), '')
          .replaceAll(RegExp(r'[?!.,;:"()\[\]{}]+'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      addCandidate(cleanedSegment);
    }

    return candidates;
  }

  String _normalizeCebuanoAudioKey(String input) {
    return input
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'^[\s\-–—*•]+'), '')
        .replaceAll(RegExp(r'[?!.,;:"()\[\]{}]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Play recorded Sinama audio for a given word
  /// Returns true if audio was played successfully, false if not found
  Future<bool> _playSinamaRecordedAudio(String word) async {
    try {
      final audioPath = await _getSinamaAudioPath(word);

      if (audioPath == null || audioPath.isEmpty) {
        print('❌ No audio path found for Sinama word: "$word"');
        return false;
      }

      print('🔊 Playing recorded Sinama audio: $audioPath');

      // Stop any currently playing audio
      await _audioPlayer.stop();

      // Build path variants to try (e.g. apostrophe vs underscore variants)
      final pathsToTry = <String>[audioPath];
      final underscorePath = audioPath
          .replaceAll("'", '_')
          .replaceAll('\u2019', '_')
          .replaceAll('\u2018', '_');
      if (underscorePath != audioPath) pathsToTry.add(underscorePath);

      for (final path in pathsToTry) {
        try {
          await _audioPlayer.play(
            AssetSource(path.replaceFirst('assets/', '')),
          );
          return true;
        } catch (_) {
          // Try next variant
        }
      }
      print('❌ Could not play audio for any path variant: $audioPath');
      return false;
    } catch (e) {
      print('❌ Error playing Sinama recorded audio for "$word": $e');
      return false;
    }
  }

  Future<String?> _getSinamaAudioPath(String word) async {
    final directPath = await _repository.getSinamaAudioPath(word);
    if (directPath != null && directPath.isNotEmpty) {
      return directPath;
    }

    final canonicalWord = await _repository.findExactWord(word, 'SINAMA');
    if (canonicalWord != null && canonicalWord.isNotEmpty) {
      final canonicalPath = await _repository.getSinamaAudioPath(canonicalWord);
      if (canonicalPath != null && canonicalPath.isNotEmpty) {
        return canonicalPath;
      }
    }

    _sinamaAudioPathIndex ??= await _buildSinamaAudioPathIndex();
    final index = _sinamaAudioPathIndex!;

    for (final candidate in _buildSinamaAudioCandidates(word)) {
      final keyVariants = <String>{
        candidate,
        candidate.replaceAll('-', ' '),
        candidate.replaceAll("'", ''),
        candidate.replaceAll('-', ' ').replaceAll("'", ''),
      };

      for (final key in keyVariants) {
        final path = index[key];
        if (path != null) {
          return path;
        }
      }
    }

    return null;
  }

  Future<Map<String, String>> _buildSinamaAudioPathIndex() async {
    final manifestJson = await rootBundle.loadString('AssetManifest.json');
    final manifestMap = jsonDecode(manifestJson) as Map<String, dynamic>;
    final index = <String, String>{};

    for (final assetPath in manifestMap.keys) {
      if (!assetPath.startsWith('assets/samaRecords/')) {
        continue;
      }

      if (!(assetPath.endsWith('.wav') || assetPath.endsWith('.mp3'))) {
        continue;
      }

      final filename = assetPath.split('/').last;
      final basename = filename.replaceFirst(
        RegExp(r'\.(wav|mp3)$', caseSensitive: false),
        '',
      );

      final normalized = _normalizeSinamaAudioKey(basename);
      if (normalized.isEmpty) {
        continue;
      }

      index.putIfAbsent(normalized, () => assetPath);
      index.putIfAbsent(normalized.replaceAll('-', ' '), () => assetPath);
      index.putIfAbsent(normalized.replaceAll("'", ''), () => assetPath);
      index.putIfAbsent(
        normalized.replaceAll('-', ' ').replaceAll("'", ''),
        () => assetPath,
      );
      // Also index with _ replaced by ' (actual files use _ for Sinama glottal stop)
      final withApostrophe = normalized.replaceAll('_', "'");
      if (withApostrophe != normalized) {
        index.putIfAbsent(withApostrophe, () => assetPath);
        index.putIfAbsent(withApostrophe.replaceAll('-', ' '), () => assetPath);
      }
    }

    print('✅ Indexed ${index.length} Sinama audio key variants');
    return index;
  }

  List<String> _buildSinamaAudioCandidates(String text) {
    final raw = text.trim();
    if (raw.isEmpty) {
      return const [];
    }

    final candidates = <String>[];
    final seen = <String>{};

    void addCandidate(String value) {
      final normalized = _normalizeSinamaAudioKey(value);
      if (normalized.isEmpty || !seen.add(normalized)) {
        return;
      }
      candidates.add(normalized);
    }

    final cleanedRaw = raw
        .replaceAll('•', '\n')
        .replaceAll(RegExp(r'^\s*[-*]\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    addCandidate(cleanedRaw);
    addCandidate(cleanedRaw.replaceAll(RegExp(r'^[0-9]+[.)]\s*'), '').trim());

    for (final segment in raw.split(RegExp(r'[\n/,;]+'))) {
      final cleanedSegment = segment
          .replaceAll('•', ' ')
          .replaceAll(RegExp(r'^[\s\-–—*]+'), '')
          .replaceAll(RegExp(r'^[0-9]+[.)]\s*'), '')
          .replaceAll(RegExp(r'[?!.,;:"()\[\]{}]+'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      addCandidate(cleanedSegment);
    }

    return candidates;
  }

  String _normalizeSinamaAudioKey(String input) {
    return input
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'^[\s\-–—*•]+'), '')
        .replaceAll(RegExp(r'[?!.,;:"()\[\]{}]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Stop speaking
  Future<void> stopSpeaking() async {
    await _tts.stop();
  }

  /// Check if TTS is currently speaking
  Future<bool> isSpeaking() async {
    return false; // FlutterTts doesn't provide this directly
  }

  /// Dispose resources
  void dispose() {
    _cebuanoAmplitudeSubscription?.cancel();
    _tts.stop();
    _audioPlayer.dispose();
    _recorder.dispose();
    _cebuanoRecognizer.dispose();
    _voskRecognizer.dispose();
  }
}
