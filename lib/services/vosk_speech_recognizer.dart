import 'package:flutter/services.dart';

/// Vosk Speech Recognition Service
/// Handles offline speech recognition for Tagalog and English using Vosk
class VoskSpeechRecognizer {
  static final VoskSpeechRecognizer _instance =
      VoskSpeechRecognizer._internal();
  factory VoskSpeechRecognizer() => _instance;
  VoskSpeechRecognizer._internal();

  static const MethodChannel _channel = MethodChannel(
    'com.example.translation_app/vosk',
  );

  bool _isInitialized = false;
  bool _isListening = false;
  String? _currentLanguage;

  /// Initialize Vosk recognizer with model for specific language
  Future<bool> initialize(String language) async {
    // Always reinitialize if language changed
    if (_isInitialized && _currentLanguage == language) {
      print('✅ Vosk already initialized for $language');
      return true;
    }

    try {
      // Map language to model name
      final modelName = _getModelName(language);

      print('🔧 Initializing Vosk for $language (model: $modelName)');

      // Retry logic for initialization (up to 2 attempts)
      for (int attempt = 1; attempt <= 2; attempt++) {
        try {
          final result = await _channel
              .invokeMethod<bool>('initialize', {
                'language': language.toLowerCase(),
                'modelName': modelName,
              })
              .timeout(Duration(seconds: 30));

          _isInitialized = result ?? false;
          if (_isInitialized) {
            _currentLanguage = language;
            print('✅ Vosk initialized for $language on attempt $attempt');
            return true;
          }
        } catch (e) {
          print('❌ Attempt $attempt failed: $e');
          if (attempt == 2) rethrow;
          await Future.delayed(Duration(seconds: 1));
        }
      }

      print('❌ Failed to initialize Vosk for $language after retries');
      return false;
    } catch (e) {
      print('❌ Error initializing Vosk: $e');
      return false;
    }
  }

  /// Start listening and recognizing speech
  Future<void> startListening({
    required String language,
    required Function(String) onResult,
    Function(String)? onPartialResult,
    Function()? onError,
  }) async {
    if (_isListening) {
      print('⚠️ Already listening');
      return;
    }

    if (!_isInitialized || _currentLanguage != language) {
      print('⚠️ Not initialized for $language, initializing now...');
      final initialized = await initialize(language);
      if (!initialized) {
        print('❌ Vosk not initialized - cannot start listening');
        onError?.call();
        return;
      }
    }

    try {
      _isListening = true;
      print('🎤 Setting up method call handler for $language...');

      // Set up result handler
      _channel.setMethodCallHandler((call) async {
        print('📱 Received method call: ${call.method}');
        switch (call.method) {
          case 'onPartialResult':
            final text = call.arguments as String;
            print('🔊 Partial: $text');
            onPartialResult?.call(text);
            break;

          case 'onResult':
            final text = call.arguments as String;
            print('✅ Final: $text');
            _isListening = false;
            onResult(text);
            break;

          case 'onError':
            final error = call.arguments as String;
            print('❌ Error: $error');
            _isListening = false;
            onError?.call();
            break;
        }
      });

      // Start recognition
      print('🎤 Calling native startListening...');
      final result = await _channel.invokeMethod('startListening', {
        'language': language.toLowerCase(),
      });

      print('✅ Native startListening returned: $result');

      if (result != true) {
        print('❌ startListening returned false or null');
        _isListening = false;
        onError?.call();
        return;
      }

      print('🎤 Vosk listening started for $language');
    } catch (e, stackTrace) {
      print('❌ Error starting Vosk listening: $e');
      print('Stack trace: $stackTrace');
      _isListening = false;
      onError?.call();
    }
  }

  /// Stop listening
  Future<void> stopListening() async {
    if (!_isListening) {
      print('⚠️ Not listening');
      return;
    }

    try {
      await _channel.invokeMethod('stopListening');
      _isListening = false;
      print('🎤 Vosk listening stopped');
    } catch (e) {
      print('❌ Error stopping Vosk: $e');
      _isListening = false;
    }
  }

  /// Check if currently listening
  bool get isListening => _isListening;

  /// Check if initialized
  bool get isInitialized => _isInitialized;

  /// Dispose and cleanup
  Future<void> dispose() async {
    try {
      await _channel.invokeMethod('dispose');
      _isInitialized = false;
      _isListening = false;
      print('🗑️ Vosk disposed');
    } catch (e) {
      print('❌ Error disposing Vosk: $e');
    }
  }

  /// Get model name for language
  String _getModelName(String language) {
    switch (language.toUpperCase()) {
      case 'TAGALOG':
        // Note: Tagalog model has nested folder structure
        return 'vosk-model-tl-ph-generic-0.6/vosk-model-tl-ph-generic-0.6';
      case 'ENGLISH':
        return 'vosk-model-small-en-us-0.15';
      default:
        return 'vosk-model-small-en-us-0.15';
    }
  }

  /// Check if Vosk models are available
  Future<bool> isModelAvailable(String language) async {
    try {
      final modelName = _getModelName(language);
      final result = await _channel.invokeMethod<bool>('isModelAvailable', {
        'modelName': modelName,
      });
      return result ?? false;
    } catch (e) {
      print('❌ Error checking model availability: $e');
      return false;
    }
  }

  /// Health check - verify Vosk is working
  Future<bool> healthCheck(String language) async {
    try {
      print('🏥 Running health check for $language...');

      // Check if already initialized
      if (!_isInitialized || _currentLanguage != language) {
        print('⚠️ Not initialized, attempting initialization...');
        final init = await initialize(language);
        if (!init) {
          print('❌ Health check failed: initialization failed');
          return false;
        }
      }

      // Check model availability
      final available = await isModelAvailable(language);
      if (!available) {
        print('❌ Health check failed: model not available');
        return false;
      }

      print('✅ Health check passed for $language');
      return true;
    } catch (e) {
      print('❌ Health check error: $e');
      return false;
    }
  }
}
