import 'dart:io';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;

/// Service for offline Cebuano speech recognition using embedded TFLite model
class CebuanoTFLiteService {
  static Interpreter? _interpreter;
  static List<String>? _labels;
  static bool _isInitialized = false;

  /// Initialize the TFLite model
  static Future<bool> initialize() async {
    if (_isInitialized) return true;

    try {
      print('Loading TFLite model...');
      
      // Load the model
      _interpreter = await Interpreter.fromAsset('assets/models/cebuano_cnn.tflite');
      
      // Load labels (word list)
      final labelsData = await rootBundle.loadString('assets/models/cebuano_labels.txt');
      _labels = labelsData.split('\n').where((line) => line.trim().isNotEmpty).toList();
      
      print('✓ TFLite model loaded: ${_labels?.length} classes');
      _isInitialized = true;
      return true;
      
    } catch (e) {
      print('❌ Failed to load TFLite model: $e');
      return false;
    }
  }

  /// Check if model is ready
  static bool isReady() {
    return _isInitialized && _interpreter != null && _labels != null;
  }

  /// Recognize audio from file path using embedded model
  static Future<String?> recognizeAudio(String audioPath) async {
    if (!isReady()) {
      print('Model not initialized. Call initialize() first.');
      return null;
    }

    try {
      // 1. Load audio file
      final audioFile = File(audioPath);
      if (!await audioFile.exists()) {
        print('Audio file not found: $audioPath');
        return null;
      }

      // 2. Preprocess audio to mel-spectrogram
      // Note: You'll need to implement audio preprocessing in Dart
      // or use a plugin like flutter_sound for FFT/mel-spectrogram
      final melSpectrogram = await _preprocessAudio(audioPath);
      
      if (melSpectrogram == null) {
        print('Failed to preprocess audio');
        return null;
      }

      // 3. Run inference
      final input = _prepareInput(melSpectrogram);
      final output = List.filled(_labels!.length, 0.0).reshape([1, _labels!.length]);
      
      _interpreter!.run(input, output);

      // 4. Get prediction
      final probabilities = output[0] as List<double>;
      int maxIndex = 0;
      double maxProb = probabilities[0];
      
      for (int i = 1; i < probabilities.length; i++) {
        if (probabilities[i] > maxProb) {
          maxProb = probabilities[i];
          maxIndex = i;
        }
      }

      final predictedWord = _labels![maxIndex];
      final confidence = maxProb * 100;
      
      print('Recognized: $predictedWord (${confidence.toStringAsFixed(1)}%)');
      
      // Return word if confidence is high enough
      if (confidence > 30.0) {  // Adjust threshold as needed
        return predictedWord;
      } else {
        print('Low confidence prediction');
        return null;
      }
      
    } catch (e) {
      print('Error during recognition: $e');
      return null;
    }
  }

  /// Preprocess audio file to mel-spectrogram
  /// TODO: Implement audio preprocessing in Dart
  /// This needs to match the Python preprocessing exactly:
  /// - Load WAV file
  /// - Resample to 16kHz
  /// - Convert to mel-spectrogram (n_mels=128, hop_length=512)
  /// - Normalize
  static Future<List<List<double>>?> _preprocessAudio(String audioPath) async {
    // PLACEHOLDER: This is the most complex part
    // Options:
    // 1. Use flutter_sound + fft packages
    // 2. Use platform channels to call native code
    // 3. Use a Dart FFT library + mel filterbank implementation
    
    print('⚠️ Audio preprocessing not implemented yet');
    print('This requires FFT and mel-spectrogram conversion in Dart');
    
    // For now, return null to indicate preprocessing is needed
    return null;
  }

  /// Prepare input tensor for model
  static List<List<List<List<double>>>> _prepareInput(List<List<double>> melSpectrogram) {
    // Reshape to (1, n_mels, time_steps, 1)
    int nMels = melSpectrogram.length;
    int timeSteps = melSpectrogram[0].length;
    
    List<List<List<List<double>>>> input = List.generate(
      1,
      (_) => List.generate(
        nMels,
        (i) => List.generate(
          timeSteps,
          (j) => [melSpectrogram[i][j]],
        ),
      ),
    );
    
    return input;
  }

  /// Clean up resources
  static void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _labels = null;
    _isInitialized = false;
  }
}
