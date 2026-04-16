import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:fftea/fftea.dart';

/// Cebuano Speech Recognition using trained CNN model (best_model.keras → TFLite)
///
/// Preprocessing matches the Python training pipeline exactly:
///   - Sample rate : 22 050 Hz
///   - Duration    : 4.0 s  (pad / trim)
///   - Feature     : 128-band log-power Mel Spectrogram
///   - Norm        : zero-mean / unit-variance per sample
///   - Input shape : [1, 128, 173, 1]
///   - Output      : 906 classes (Cebuano words)
class CebuanoSpeechRecognizer {
  static final CebuanoSpeechRecognizer _instance =
      CebuanoSpeechRecognizer._internal();
  factory CebuanoSpeechRecognizer() => _instance;
  CebuanoSpeechRecognizer._internal();

  Interpreter? _interpreter;
  List<String>? _labels;
  bool _isInitialized = false;

  // ---- Must match training (preprocess.py) ----
  static const int _sampleRate = 22050;
  static const double _duration = 4.0;
  static const int _nMels = 128;
  static const int _nFft = 2048;
  static const int _hopLength = 512;
  // Expected time frames: (sampleRate * duration) / hopLength + 1 = 173
  static const int _targetTimeFrames = 173;

  /// Precomputed Mel filterbank matrix [nMels × (nFft/2+1)]
  List<List<double>>? _melFilterbank;

  /// Initialize the model
  Future<bool> initialize() async {
    if (_isInitialized) return true;

    try {
      final options = InterpreterOptions()..threads = 2;

      // Primary: load directly from Flutter asset bundle.
      // Fallback: copy to temp file first (needed on some Android versions
      // where the APK compresses assets or mmap is unavailable).
      try {
        _interpreter = await Interpreter.fromAsset(
          'assets/models/cebuano_speech_model.tflite',
          options: options,
        );
        print('✅ TFLite model loaded from asset');
      } catch (assetErr) {
        print('⚠️ fromAsset failed ($assetErr), trying temp-file fallback...');
        final data = await rootBundle.load(
          'assets/models/cebuano_speech_model.tflite',
        );
        final bytes = data.buffer.asUint8List();
        final tempDir = await getTemporaryDirectory();
        final tempFile = File('${tempDir.path}/cebuano_model.tflite');
        await tempFile.writeAsBytes(bytes, flush: true);
        _interpreter = await Interpreter.fromFile(tempFile, options: options);
        print('✅ TFLite model loaded via temp file');
      }

      // Load labels (one word per line, ordered by class index)
      final labelsData = await rootBundle.loadString(
        'assets/models/labels.txt',
      );
      _labels = labelsData
          .split('\n')
          .where((line) => line.isNotEmpty)
          .map((line) => line.trim())
          .toList();

      // Build Mel filterbank once
      _melFilterbank = _buildMelFilterbank(_sampleRate, _nFft, _nMels);

      print('✅ Cebuano model loaded: ${_labels!.length} words');
      _isInitialized = true;
      return true;
    } catch (e, st) {
      print('❌ Error loading Cebuano model: $e');
      print('Stack trace: $st');
      return false;
    }
  }

  /// Check if model is initialized
  bool get isInitialized => _isInitialized;

  /// Get available words
  List<String> get availableWords => _labels ?? [];

  /// Recognize speech from audio file
  /// Returns: Map with 'word', 'confidence', and 'success'
  Future<Map<String, dynamic>> recognizeFromFile(String audioPath) async {
    if (!_isInitialized) {
      return {
        'word': '',
        'confidence': 0.0,
        'success': false,
        'error': 'Model not initialized',
      };
    }

    try {
      // STEP 1: Load audio file
      final audioFile = File(audioPath);
      if (!await audioFile.exists()) {
        throw Exception('Audio file not found: $audioPath');
      }

      // STEP 2: Extract Mel spectrogram features (matches training pipeline)
      final features = await extractMelSpectrogram(audioPath);

      // STEP 3: Prepare input and output buffers — shape [1, 128, 173, 1]
      var input = [features];
      var output = List.filled(
        1,
        List.filled(_labels!.length, 0.0),
      ).reshape([1, _labels!.length]);

      // STEP 4: Run inference
      _interpreter!.run(input, output);

      // STEP 5: Get prediction
      List<double> probabilities = output[0] as List<double>;
      int predictedIndex = 0;
      double maxConfidence = 0.0;

      for (int i = 0; i < probabilities.length; i++) {
        if (probabilities[i] > maxConfidence) {
          maxConfidence = probabilities[i];
          predictedIndex = i;
        }
      }

      String predictedWord = _labels![predictedIndex];

      // Get top 3 predictions
      List<Map<String, dynamic>> topPredictions = [];
      var sortedIndices = List.generate(probabilities.length, (i) => i);
      sortedIndices.sort(
        (a, b) => probabilities[b].compareTo(probabilities[a]),
      );

      for (int i = 0; i < min(3, sortedIndices.length); i++) {
        int idx = sortedIndices[i];
        topPredictions.add({
          'word': _labels![idx],
          'confidence': probabilities[idx],
        });
      }

      // Log top predictions for debugging
      print('🎤 Cebuano Recognition Results:');
      print(
        '   Predicted: $predictedWord (${(maxConfidence * 100).toStringAsFixed(1)}%)',
      );
      print('   Top 3:');
      for (var pred in topPredictions) {
        print(
          '      ${pred['word']}: ${(pred['confidence'] * 100).toStringAsFixed(1)}%',
        );
      }

      return {
        'word': predictedWord,
        'confidence': maxConfidence,
        'success': maxConfidence > 0.3,
        'topPredictions': topPredictions,
      };
    } catch (e, stackTrace) {
      print('❌ Recognition error: $e');
      print('Stack trace: $stackTrace');
      return {
        'word': '',
        'confidence': 0.0,
        'success': false,
        'error': e.toString(),
      };
    }
  }

  // ===================================================================
  //  Audio preprocessing — matches Python training pipeline exactly
  // ===================================================================

  /// Extract Mel Spectrogram features from a WAV file.
  /// Returns: 3D array [128, 173, 1]
  Future<List<List<List<double>>>> extractMelSpectrogram(
    String audioPath,
  ) async {
    try {
      // ---- 1. Load WAV → float samples ----
      final audioBytes = await File(audioPath).readAsBytes();
      List<double> samples = _parseWav(audioBytes);
      final int recordedSampleRate = _getWavSampleRate(audioBytes);

      print(
        '📊 Audio loaded: ${samples.length} samples @ ${recordedSampleRate}Hz',
      );

      // ---- 2. Resample to training sample rate (22 050 Hz) ----
      if (recordedSampleRate != _sampleRate) {
        samples = _resample(samples, recordedSampleRate, _sampleRate);
        print('   Resampled to $_sampleRate Hz: ${samples.length} samples');
      }

      // ---- 3. Pad / trim to fixed duration (4.0 s) ----
      final int targetLength = (_sampleRate * _duration).toInt();
      if (samples.length < targetLength) {
        samples.addAll(List.filled(targetLength - samples.length, 0.0));
      } else if (samples.length > targetLength) {
        samples = samples.sublist(0, targetLength);
      }

      // ---- 4. Compute power Mel spectrogram ----
      //   STFT → power spectrum → Mel filterbank → dB conversion
      final fft = FFT(_nFft);
      final int nFreqBins = _nFft ~/ 2 + 1; // 1025

      // Compute STFT frames → power spectrum
      List<List<double>> powerFrames = [];
      for (int i = 0; i + _nFft <= samples.length; i += _hopLength) {
        final frame = samples.sublist(i, i + _nFft);

        // Hann window (librosa default)
        final windowed = List<double>.generate(_nFft, (j) {
          final w = 0.5 * (1.0 - cos(2.0 * pi * j / _nFft));
          return frame[j] * w;
        });

        final fftResult = fft.realFft(windowed);

        // Power spectrum |X|^2
        final power = List<double>.generate(nFreqBins, (k) {
          final re = fftResult[k].x;
          final im = fftResult[k].y;
          return re * re + im * im;
        });
        powerFrames.add(power);
      }

      // Apply Mel filterbank → [nMels × time]
      // Each frame: dot product of filterbank row with power spectrum
      final filterbank = _melFilterbank!;
      List<List<double>> melSpec = List.generate(_nMels, (_) => <double>[]);
      for (final power in powerFrames) {
        for (int m = 0; m < _nMels; m++) {
          double val = 0.0;
          for (int k = 0; k < nFreqBins; k++) {
            val += filterbank[m][k] * power[k];
          }
          melSpec[m].add(val);
        }
      }

      // ---- 5. power_to_db (ref = max) — matches librosa default ----
      double refValue = 0.0;
      for (final row in melSpec) {
        for (final v in row) {
          if (v > refValue) refValue = v;
        }
      }
      if (refValue <= 0) refValue = 1.0;

      for (int m = 0; m < _nMels; m++) {
        for (int t = 0; t < melSpec[m].length; t++) {
          double val = melSpec[m][t];
          if (val < 1e-10) val = 1e-10;
          melSpec[m][t] = 10.0 * log(val / refValue) / ln10;
          // Clip to top_db = 80 dB (librosa default)
          if (melSpec[m][t] < -80.0) melSpec[m][t] = -80.0;
        }
      }

      // ---- 6. Zero-mean / unit-variance normalisation (per sample) ----
      double mean = 0.0;
      int count = 0;
      for (final row in melSpec) {
        for (final v in row) {
          mean += v;
          count++;
        }
      }
      mean /= count;

      double variance = 0.0;
      for (final row in melSpec) {
        for (final v in row) {
          variance += (v - mean) * (v - mean);
        }
      }
      final double stdDev = sqrt(variance / count);

      for (int m = 0; m < _nMels; m++) {
        for (int t = 0; t < melSpec[m].length; t++) {
          melSpec[m][t] = (melSpec[m][t] - mean) / (stdDev + 1e-9);
        }
      }

      // ---- 7. Ensure time dimension is exactly _targetTimeFrames ----
      for (int m = 0; m < _nMels; m++) {
        if (melSpec[m].length < _targetTimeFrames) {
          melSpec[m].addAll(
            List.filled(_targetTimeFrames - melSpec[m].length, 0.0),
          );
        } else if (melSpec[m].length > _targetTimeFrames) {
          melSpec[m] = melSpec[m].sublist(0, _targetTimeFrames);
        }
      }

      // ---- 8. Convert to [128, 173, 1] for the model ----
      List<List<List<double>>> result = List.generate(
        _nMels,
        (m) => List.generate(_targetTimeFrames, (t) => [melSpec[m][t]]),
      );

      print('   Feature shape: ${result.length}×${result[0].length}×1');
      return result;
    } catch (e) {
      print('❌ Error extracting features: $e');
      rethrow;
    }
  }

  // ===================================================================
  //  WAV parsing helpers
  // ===================================================================

  /// Parse WAV bytes → signed float samples in [-1, 1]
  List<double> _parseWav(Uint8List bytes) {
    // Find 'data' chunk
    int dataOffset = 44; // default
    int dataSize = bytes.length - 44;
    for (int i = 0; i < bytes.length - 8; i++) {
      if (bytes[i] == 0x64 &&
          bytes[i + 1] == 0x61 &&
          bytes[i + 2] == 0x74 &&
          bytes[i + 3] == 0x61) {
        // 'data'
        dataSize =
            bytes[i + 4] |
            (bytes[i + 5] << 8) |
            (bytes[i + 6] << 16) |
            (bytes[i + 7] << 24);
        dataOffset = i + 8;
        break;
      }
    }

    final int bitsPerSample = bytes[34] | (bytes[35] << 8);

    List<double> samples = [];
    if (bitsPerSample == 16) {
      for (
        int i = dataOffset;
        i < dataOffset + dataSize && i + 1 < bytes.length;
        i += 2
      ) {
        int sample = bytes[i] | (bytes[i + 1] << 8);
        if (sample > 32767) sample -= 65536;
        samples.add(sample / 32768.0);
      }
    } else if (bitsPerSample == 32) {
      // 32-bit float WAV
      final bd = ByteData.sublistView(bytes);
      for (
        int i = dataOffset;
        i < dataOffset + dataSize && i + 3 < bytes.length;
        i += 4
      ) {
        samples.add(bd.getFloat32(i, Endian.little));
      }
    }
    return samples;
  }

  /// Read sample rate from WAV header
  int _getWavSampleRate(Uint8List bytes) {
    return bytes[24] | (bytes[25] << 8) | (bytes[26] << 16) | (bytes[27] << 24);
  }

  // ===================================================================
  //  Resampling (linear interpolation)
  // ===================================================================

  /// Resample audio from [fromRate] to [toRate] using linear interpolation.
  List<double> _resample(List<double> samples, int fromRate, int toRate) {
    if (fromRate == toRate) return samples;
    final double ratio = fromRate / toRate;
    final int outLen = (samples.length / ratio).ceil();
    final List<double> out = List.filled(outLen, 0.0);
    for (int i = 0; i < outLen; i++) {
      final double pos = i * ratio;
      final int idx = pos.floor();
      final double frac = pos - idx;
      if (idx + 1 < samples.length) {
        out[i] = samples[idx] * (1.0 - frac) + samples[idx + 1] * frac;
      } else if (idx < samples.length) {
        out[i] = samples[idx];
      }
    }
    return out;
  }

  // ===================================================================
  //  Mel filterbank — matches librosa.filters.mel(sr, n_fft, n_mels)
  // ===================================================================

  static double _hzToMel(double hz) => 2595.0 * log(1.0 + hz / 700.0) / ln10;
  static double _melToHz(double mel) => 700.0 * (pow(10.0, mel / 2595.0) - 1.0);

  /// Build a librosa-compatible Mel filterbank matrix.
  /// Returns: [nMels × (nFft/2+1)]
  List<List<double>> _buildMelFilterbank(int sampleRate, int nFft, int nMels) {
    final int nFreqBins = nFft ~/ 2 + 1;
    final double fMin = 0.0;
    final double fMax = sampleRate / 2.0;

    final double melMin = _hzToMel(fMin);
    final double melMax = _hzToMel(fMax);

    // nMels + 2 equally-spaced points in Mel scale
    final melPoints = List<double>.generate(
      nMels + 2,
      (i) => melMin + i * (melMax - melMin) / (nMels + 1),
    );

    // Convert back to Hz then to FFT bin indices
    final hzPoints = melPoints.map(_melToHz).toList();
    final binPoints = hzPoints
        .map((hz) => ((nFft + 1) * hz / sampleRate).floor())
        .toList();

    // Build triangular filters
    final filterbank = List.generate(nMels, (m) {
      final row = List<double>.filled(nFreqBins, 0.0);
      final int left = binPoints[m];
      final int center = binPoints[m + 1];
      final int right = binPoints[m + 2];

      for (int k = left; k < center && k < nFreqBins; k++) {
        if (center != left) {
          row[k] = (k - left) / (center - left);
        }
      }
      for (int k = center; k <= right && k < nFreqBins; k++) {
        if (right != center) {
          row[k] = (right - k) / (right - center);
        }
      }
      return row;
    });

    // Slaney normalisation (librosa default: norm='slaney')
    for (int m = 0; m < nMels; m++) {
      final double enorm =
          2.0 / (_melToHz(melPoints[m + 2]) - _melToHz(melPoints[m]));
      for (int k = 0; k < nFreqBins; k++) {
        filterbank[m][k] *= enorm;
      }
    }

    return filterbank;
  }

  /// Dispose resources
  void dispose() {
    _interpreter?.close();
    _isInitialized = false;
  }
}
