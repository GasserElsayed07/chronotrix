import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Base URL and API key. Stored in Android's encrypted storage, not in code.
class SettingsStore {
  SettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const baseUrlKey = 'base_url';
  static const apiKeyKey = 'api_key';

  final FlutterSecureStorage _storage;

  Future<AppSettings> read() async {
    final baseUrl = await _storage.read(key: baseUrlKey) ?? '';
    final apiKey = await _storage.read(key: apiKeyKey) ?? '';
    return AppSettings(baseUrl: baseUrl, apiKey: apiKey);
  }

  Future<void> write(AppSettings settings) async {
    await _storage.write(key: baseUrlKey, value: settings.baseUrl);
    await _storage.write(key: apiKeyKey, value: settings.apiKey);
  }
}

class AppSettings {
  const AppSettings({required this.baseUrl, required this.apiKey});

  final String baseUrl;
  final String apiKey;

  bool get isComplete => baseUrl.isNotEmpty && apiKey.isNotEmpty;

  /// Drops a trailing slash so we can safely append `/api/...`.
  static String normalizeBaseUrl(String raw) {
    var url = raw.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }
}
