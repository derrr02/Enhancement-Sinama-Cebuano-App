import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'api_config.dart';

/// Translation API Service
/// Handles internet-based translation for Cebuano to Sama
/// Can be extended for other language pairs
class TranslationApiService {
  static final List<String> _candidateBaseUrls = ApiConfig.allHosts
      .map((host) => '$host/api')
      .toList();
  static String _baseUrl = _candidateBaseUrls.first;

  /// Set custom API URL
  static void setApiUrl(String url) {
    _baseUrl = _normalizeApiBaseUrl(url);
  }

  /// Get current API URL
  static String getApiUrl() => _baseUrl;

  static String _normalizeApiBaseUrl(String url) {
    final trimmed = url.trim();
    final noTrailingSlash = trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;

    if (noTrailingSlash.endsWith('/api')) {
      return noTrailingSlash;
    }
    return '$noTrailingSlash/api';
  }

  static List<String> _prioritizedBaseUrls() {
    return [
      _baseUrl,
      ..._candidateBaseUrls.where((candidate) => candidate != _baseUrl),
    ];
  }

  /// Check if translation API server is online
  static Future<bool> isOnline() async {
    for (final candidateBaseUrl in _prioritizedBaseUrls()) {
      try {
        final response = await http
            .get(Uri.parse('$candidateBaseUrl/health'))
            .timeout(const Duration(seconds: 3));

        if (response.statusCode == 200) {
          if (_baseUrl != candidateBaseUrl) {
            print('ℹ️ Translation API endpoint switched to: $candidateBaseUrl');
          }
          _baseUrl = candidateBaseUrl;
          return true;
        }
      } catch (_) {
        // Try next hardcoded candidate URL.
      }
    }

    print('Translation API offline on all configured hosts');
    return false;
  }

  /// Translate Cebuano word to Sama using API
  /// Returns list of possible translations
  static Future<List<String>> translateCebuanoToSama(String cebuanoWord) async {
    try {
      print('🌐 Translating via API: $cebuanoWord (Cebuano → Sama)');

      final response = await http
          .post(
            Uri.parse('$_baseUrl/translate'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': cebuanoWord,
              'from': 'cebuano',
              'to': 'sama',
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['success'] == true) {
          // Handle different response formats
          if (data['translations'] is List) {
            final translations = (data['translations'] as List)
                .map((t) => t.toString())
                .toList();
            print('✅ API Translations: $translations');
            return translations;
          } else if (data['translation'] != null) {
            print('✅ API Translation: ${data['translation']}');
            return [data['translation'].toString()];
          }
        } else {
          print('❌ API Error: ${data['error']}');
        }
      } else {
        print('❌ API Status: ${response.statusCode}');
      }

      return []; // Return empty list on failure
    } on SocketException catch (e) {
      print('❌ Network error: $e');
      return [];
    } on TimeoutException catch (e) {
      print('❌ Timeout: $e');
      return [];
    } catch (e) {
      print('❌ Translation API error: $e');
      return [];
    }
  }

  /// Translate Sama word to Cebuano using API
  static Future<List<String>> translateSamaToCebuano(String samaWord) async {
    try {
      print('🌐 Translating via API: $samaWord (Sama → Cebuano)');

      final response = await http
          .post(
            Uri.parse('$_baseUrl/translate'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': samaWord,
              'from': 'sama',
              'to': 'cebuano',
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['success'] == true) {
          if (data['translations'] is List) {
            final translations = (data['translations'] as List)
                .map((t) => t.toString())
                .toList();
            print('✅ API Translations: $translations');
            return translations;
          } else if (data['translation'] != null) {
            print('✅ API Translation: ${data['translation']}');
            return [data['translation'].toString()];
          }
        }
      }

      return [];
    } catch (e) {
      print('❌ Translation API error: $e');
      return [];
    }
  }

  /// Generic translation method - supports any language pair
  static Future<List<String>> translate({
    required String text,
    required String fromLang,
    required String toLang,
  }) async {
    try {
      print('🌐 API Translation: $text ($fromLang → $toLang)');

      final response = await http
          .post(
            Uri.parse('$_baseUrl/translate'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': text,
              'from': fromLang.toLowerCase(),
              'to': toLang.toLowerCase(),
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['success'] == true) {
          if (data['translations'] is List) {
            return (data['translations'] as List)
                .map((t) => t.toString())
                .toList();
          } else if (data['translation'] != null) {
            return [data['translation'].toString()];
          }
        }
      }

      return [];
    } catch (e) {
      print('❌ API Translation error: $e');
      return [];
    }
  }

  /// Test API connection and get server info
  static Future<Map<String, dynamic>?> getServerInfo() async {
    try {
      final response = await http
          .get(Uri.parse(_baseUrl))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      print('Failed to get server info: $e');
      return null;
    }
  }
}
