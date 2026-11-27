import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../core/constants/storage_keys.dart';
import '../core/storage/secure_storage_service.dart';

class ServerProvider extends ChangeNotifier {
  ServerProvider({
    required AppConfig config,
    required SecureStorageService storage,
  })  : _defaultBaseUrl = config.baseUrl,
        _storage = storage;

  final String _defaultBaseUrl;
  final SecureStorageService _storage;

  String? _customBaseUrl;
  bool _initialized = false;

  String get baseUrl => _customBaseUrl ?? _defaultBaseUrl;
  String get defaultBaseUrl => _defaultBaseUrl;
  bool get isUsingCustom => _customBaseUrl != null;
  bool get initialized => _initialized;

  String apiBaseUrl(String apiPrefix) => '$baseUrl$apiPrefix';

  Future<void> init() async {
    final saved = await _storage.read(key: StorageKeys.customBaseUrl);
    if (saved != null && saved.isNotEmpty) {
      final parsed = Uri.tryParse(saved);
      if (parsed != null && parsed.host == 'pos.kneayerng.com') {
        _customBaseUrl = null;
        await _storage.delete(key: StorageKeys.customBaseUrl);
      } else {
        _customBaseUrl = saved;
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> setBaseUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty || trimmed == _defaultBaseUrl) {
      _customBaseUrl = null;
      await _storage.delete(key: StorageKeys.customBaseUrl);
    } else {
      _customBaseUrl = trimmed;
      await _storage.write(key: StorageKeys.customBaseUrl, value: trimmed);
    }
    notifyListeners();
  }

  Future<void> resetToDefault() async {
    _customBaseUrl = null;
    await _storage.delete(key: StorageKeys.customBaseUrl);
    notifyListeners();
  }
}
