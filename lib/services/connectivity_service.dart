import 'dart:io';

/// Connectivity checker service
/// Checks for internet connectivity
class ConnectivityService {
  static final ConnectivityService _instance = ConnectivityService._internal();
  factory ConnectivityService() => _instance;
  ConnectivityService._internal();

  /// Check if device has internet connection
  /// Returns true if internet is available
  Future<bool> hasInternetConnection() async {
    try {
      // Try to lookup Google's DNS server
      final result = await InternetAddress.lookup('google.com');
      if (result.isNotEmpty && result[0].rawAddress.isNotEmpty) {
        return true;
      }
      return false;
    } on SocketException catch (_) {
      return false;
    } catch (e) {
      print('Error checking connectivity: $e');
      return false;
    }
  }

  /// Check if a specific host is reachable
  Future<bool> canReachHost(String host) async {
    try {
      final result = await InternetAddress.lookup(host);
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } on SocketException catch (_) {
      return false;
    } catch (e) {
      print('Error checking host $host: $e');
      return false;
    }
  }

  /// Ping a specific URL to check if it's reachable
  Future<bool> pingUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      final request = await HttpClient().getUrl(uri);
      request.close();
      return true;
    } catch (e) {
      return false;
    }
  }
}
