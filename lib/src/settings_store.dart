import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  const AppSettings({
    required this.apiKey,
    required this.folderPrefix,
  });

  final String apiKey;
  final String folderPrefix;

  AppSettings copyWith({
    String? apiKey,
    String? folderPrefix,
  }) {
    return AppSettings(
      apiKey: apiKey ?? this.apiKey,
      folderPrefix: folderPrefix ?? this.folderPrefix,
    );
  }
}

class SettingsStore {
  static const _apiKeyKey = 'api_key';
  static const _folderPrefixKey = 'folder_prefix';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      apiKey: prefs.getString(_apiKeyKey) ?? '',
      folderPrefix: prefs.getString(_folderPrefixKey) ?? '观星云盘',
    );
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiKeyKey, settings.apiKey);
    await prefs.setString(_folderPrefixKey, settings.folderPrefix);
  }
}
