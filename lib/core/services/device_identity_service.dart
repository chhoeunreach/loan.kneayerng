import 'dart:math';

import 'package:flutter/foundation.dart';

import '../constants/storage_keys.dart';
import '../storage/secure_storage_service.dart';

class DeviceIdentityService {
  DeviceIdentityService({required SecureStorageService storage})
      : _storage = storage;

  final SecureStorageService _storage;
  String? _cachedDeviceId;

  Future<String> getDeviceId() async {
    if (_cachedDeviceId != null && _cachedDeviceId!.isNotEmpty) {
      return _cachedDeviceId!;
    }
    try {
      final existing = await _storage.read(key: StorageKeys.deviceId);
      if (existing != null && existing.trim().isNotEmpty) {
        _cachedDeviceId = existing.trim();
        return _cachedDeviceId!;
      }
    } catch (_) {}

    final generated = '${platformName()}-${_randomHex(16)}';
    _cachedDeviceId = generated;
    try {
      await _storage.write(key: StorageKeys.deviceId, value: generated);
    } catch (_) {}
    return generated;
  }

  String platformName() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.windows => 'windows',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'android',
    };
  }

  String deviceDisplayName() {
    return switch (platformName()) {
      'android' => 'KneaYerng Android',
      'ios' => 'KneaYerng iOS',
      'web' => 'KneaYerng Web',
      'macos' => 'KneaYerng macOS',
      'windows' => 'KneaYerng Windows',
      'linux' => 'KneaYerng Linux',
      _ => 'KneaYerng Mobile',
    };
  }

  String _randomHex(int bytesLength) {
    final rng = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < bytesLength; i++) {
      buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
