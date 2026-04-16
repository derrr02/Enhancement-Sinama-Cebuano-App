class ApiConfig {
  // Set to true to force offline TFLite model only (no Hugging Face fallback).
  static const bool forceOfflineStt = false;

  // Set to true to bypass online translation APIs during offline evaluation.
  static const bool forceOfflineTranslation = false;

  // Primary hardcoded host for real-device testing.
  // Update this to your computer's LAN IP when running local Python APIs.
  static const String primaryHost = 'http://192.168.1.10:5000';

  // Fallback hosts for emulator/simulator setups.
  static const List<String> fallbackHosts = [
    'http://10.0.2.2:5000',
    'http://localhost:5000',
  ];

  static List<String> get allHosts => [primaryHost, ...fallbackHosts];

  // Hugging Face Space API — used when local server is unreachable.
  // This points to your deployed HF Space running FastAPI.
  static const String huggingFaceSpaceUrl =
      'https://der02-sinama-translator.hf.space';

  // HF Inference API — used as fallback when the HF Space is unavailable.
  static const String huggingFaceModelUrl =
      'https://api-inference.huggingface.co/models/der02/CEFiMa';
    // Provide this at build time, for example:
    // flutter run --dart-define=HF_TOKEN=your_token_here
    static const String huggingFaceToken =
      String.fromEnvironment('HF_TOKEN', defaultValue: '');
}
