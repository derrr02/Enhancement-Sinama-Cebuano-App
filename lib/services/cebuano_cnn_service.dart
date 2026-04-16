import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'api_config.dart';

/// Cebuano Speech Recognition using CNN Model
/// Connects to Python API server with trained model
class CebuanoCNNService {
  static final List<String> _candidateBaseUrls = ApiConfig.allHosts;
  static String _baseUrl = _candidateBaseUrls.first;

  /// Set custom API URL (for real device testing)
  static void setApiUrl(String url) {
    _baseUrl = _normalizeBaseUrl(url);
  }

  /// Get current API URL
  static String getApiUrl() {
    return _baseUrl;
  }

  static String _normalizeBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static List<String> _prioritizedBaseUrls() {
    return [
      _baseUrl,
      ..._candidateBaseUrls.where((candidate) => candidate != _baseUrl),
    ];
  }

  /// Check if Python API server is online
  static Future<bool> isServerOnline() async {
    for (final candidateBaseUrl in _prioritizedBaseUrls()) {
      try {
        final response = await http
            .get(Uri.parse('$candidateBaseUrl/health'))
            .timeout(const Duration(seconds: 3));

        if (response.statusCode == 200) {
          if (_baseUrl != candidateBaseUrl) {
            print('ℹ️ Cebuano CNN endpoint switched to: $candidateBaseUrl');
          }
          _baseUrl = candidateBaseUrl;
          print('✓ Cebuano CNN server is online ($_baseUrl)');
          return true;
        }
      } catch (_) {
        // Try the next hardcoded candidate URL.
      }
    }

    print('✗ Cebuano CNN server offline on all configured hosts');
    return false;
  }

  /// Recognize Cebuano word from audio file
  ///
  /// [audioPath] - Full path to the WAV audio file
  /// Returns the recognized Cebuano word
  ///
  /// Throws exception if:
  /// - Server is offline
  /// - Audio file doesn't exist
  /// - Recognition fails
  static Future<String> recognizeAudio(String audioPath) async {
    try {
      // Check if file exists
      final file = File(audioPath);
      if (!await file.exists()) {
        throw Exception('Audio file not found: $audioPath');
      }

      print('📤 Sending audio to Cebuano CNN server...');

      // Create multipart request
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$_baseUrl/recognize'),
      );

      // Add audio file
      request.files.add(
        await http.MultipartFile.fromPath(
          'audio',
          audioPath,
          filename: 'audio.wav',
        ),
      );

      // Send request
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );

      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body);

        if (jsonData['success'] == true) {
          final cebuanoWord = jsonData['cebuano'];
          final confidence = jsonData['confidence'];

          print(
            '✓ Recognized: "$cebuanoWord" (${confidence.toStringAsFixed(1)}%)',
          );

          return cebuanoWord;
        } else {
          throw Exception(jsonData['error'] ?? 'Recognition failed');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } on SocketException catch (e) {
      throw Exception(
        'Cannot connect to server. Make sure Python API is running.\nError: $e',
      );
    } on TimeoutException catch (e) {
      throw Exception('Request timeout. Server may be busy.\nError: $e');
    } catch (e) {
      throw Exception('Recognition failed: $e');
    }
  }

  /// Recognize with detailed results (including alternatives)
  ///
  /// Returns a map with:
  /// - 'cebuano': Main recognized word
  /// - 'confidence': Confidence percentage
  /// - 'alternatives': List of alternative predictions
  static Future<Map<String, dynamic>> recognizeWithDetails(
    String audioPath,
  ) async {
    try {
      final file = File(audioPath);
      if (!await file.exists()) {
        throw Exception('Audio file not found: $audioPath');
      }

      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$_baseUrl/recognize'),
      );

      request.files.add(await http.MultipartFile.fromPath('audio', audioPath));

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );

      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body);

        if (jsonData['success'] == true) {
          return {
            'cebuano': jsonData['cebuano'],
            'confidence': jsonData['confidence'],
            'alternatives': jsonData['alternatives'] ?? [],
          };
        } else {
          throw Exception(jsonData['error'] ?? 'Recognition failed');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Recognition failed: $e');
    }
  }

  /// Test connection to server
  /// Returns server info if successful
  static Future<Map<String, dynamic>?> getServerInfo() async {
    try {
      final response = await http
          .get(Uri.parse(_baseUrl))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      print('Failed to get server info: $e');
      return null;
    }
  }

  /// Recognize Cebuano word by calling the Hugging Face Space API.
  /// Works over any internet connection — no local server needed.
  ///
  /// Sends audio as a multipart file upload to the FastAPI `/predict` endpoint
  /// running on HF Spaces. HF Spaces may sleep after inactivity and return 503;
  /// we retry up to [_hfMaxRetries] times.
  static const int _hfMaxRetries = 4;

  static Future<String> recognizeAudioViaHuggingFace(String audioPath) async {
    final file = File(audioPath);
    if (!await file.exists()) {
      throw Exception('Audio file not found: $audioPath');
    }

    print('📤 Sending audio to Hugging Face Space...');

    final spaceUrl = ApiConfig.huggingFaceSpaceUrl;
    final predictUrl = '$spaceUrl/predict';

    http.Response response;
    int attempt = 0;

    while (true) {
      // Send as multipart form (matches FastAPI's UploadFile)
      final request = http.MultipartRequest('POST', Uri.parse(predictUrl));
      request.headers['Authorization'] = 'Bearer ${ApiConfig.huggingFaceToken}';
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          audioPath,
          filename: 'audio.wav',
        ),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 90),
      );
      response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 503) break; // success or real error

      // Space is waking up — retry after a delay.
      attempt++;
      if (attempt >= _hfMaxRetries) {
        throw Exception(
          'Hugging Face Space did not wake up after $_hfMaxRetries attempts.',
        );
      }

      int waitSeconds = 20;
      try {
        final body = jsonDecode(response.body);
        final est = body['estimated_time'];
        if (est is num) waitSeconds = (est as num).ceil().clamp(5, 60);
      } catch (_) {}

      print(
        '⏳ HF Space loading (attempt $attempt/$_hfMaxRetries) — '
        'waiting ${waitSeconds}s...',
      );
      await Future<void>.delayed(Duration(seconds: waitSeconds));
    }

    if (response.statusCode != 200) {
      throw Exception(
        'Hugging Face Space error ${response.statusCode}: ${response.body}',
      );
    }

    final payload = jsonDecode(response.body);

    // Response format: [{"label": "ako", "score": 0.95}, ...]
    String word = '';
    if (payload is List && payload.isNotEmpty) {
      if (payload.first is Map && payload.first.containsKey('label')) {
        final sorted = List<Map<String, dynamic>>.from(payload)
          ..sort(
            (a, b) => ((b['score'] ?? 0.0) as num).compareTo(
              (a['score'] ?? 0.0) as num,
            ),
          );
        word = (sorted.first['label'] ?? '').toString().trim().toLowerCase();
        final score = sorted.first['score'] ?? 0.0;
        print(
          '✓ HF recognized: "$word" (${(score * 100).toStringAsFixed(1)}%)',
        );
      }
    }

    if (word.isEmpty) {
      throw Exception('No recognizable word from Hugging Face response');
    }

    return word;
  }

  /// Recognize Cebuano word using the Hugging Face Inference API directly.
  /// Requires a valid [ApiConfig.huggingFaceToken] and sends raw audio bytes.
  static Future<String> recognizeAudioViaInferenceApi(String audioPath) async {
    final file = File(audioPath);
    if (!await file.exists()) {
      throw Exception('Audio file not found: $audioPath');
    }

    print('📤 Sending audio to Hugging Face Inference API...');
    final bytes = await file.readAsBytes();

    final response = await http
        .post(
          Uri.parse(ApiConfig.huggingFaceModelUrl),
          headers: {
            'Authorization': 'Bearer ${ApiConfig.huggingFaceToken}',
            'Content-Type': 'application/octet-stream',
          },
          body: bytes,
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode != 200) {
      throw Exception(
        'Inference API error ${response.statusCode}: ${response.body}',
      );
    }

    final payload = jsonDecode(response.body);

    // Response format: [{"label": "ako", "score": 0.95}, ...]
    String word = '';
    if (payload is List && payload.isNotEmpty) {
      if (payload.first is Map && payload.first.containsKey('label')) {
        final sorted = List<Map<String, dynamic>>.from(payload)
          ..sort(
            (a, b) => ((b['score'] ?? 0.0) as num).compareTo(
              (a['score'] ?? 0.0) as num,
            ),
          );
        word = (sorted.first['label'] ?? '').toString().trim().toLowerCase();
        final score = sorted.first['score'] ?? 0.0;
        print(
          '✓ Inference API recognized: "$word" (${(score * 100).toStringAsFixed(1)}%)',
        );
      }
    }

    if (word.isEmpty) {
      throw Exception('No recognizable word from Inference API response');
    }

    return word;
  }
}
