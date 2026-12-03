import 'package:flutter/material.dart';

import '../core/constants/storage_keys.dart';
import '../core/lang/app_localizations.dart';
import '../core/storage/secure_storage_service.dart';

/// Persisted Khmer-first application locale controller.
class LocaleProvider extends ChangeNotifier {
  LocaleProvider({SecureStorageService? storage, Locale? initialLocale})
      : _storage = storage,
        _locale = initialLocale ?? AppLocale.km;

  final SecureStorageService? _storage;
  Locale _locale;

  Locale get locale => _locale;
  String get languageCode => _locale.languageCode;
  bool get isKhmer => _locale.languageCode == 'km';

  Future<void> init() async {
    try {
      final saved = await _storage?.read(key: StorageKeys.appLocale);
      if (saved == 'en' || saved == 'km') {
        final next = Locale(saved!);
        if (next != _locale) {
          _locale = next;
          notifyListeners();
        }
      }
    } catch (_) {
      // Fall back to default Khmer locale when storage is unavailable in tests.
    }
  }

  Future<void> setLocale(Locale locale) async {
    final normalized = locale.languageCode == 'en' ? AppLocale.en : AppLocale.km;
    if (_locale == normalized) return;
    _locale = normalized;
    notifyListeners();
    try {
      await _storage?.write(
        key: StorageKeys.appLocale,
        value: normalized.languageCode,
      );
    } catch (_) {}
  }

  Future<void> toggleLanguage() =>
      setLocale(isKhmer ? AppLocale.en : AppLocale.km);
}
