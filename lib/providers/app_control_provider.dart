import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../core/network/dio_client.dart';

class AppControlState {
  const AppControlState({
    required this.currentVersion,
    this.latestVersion = '1.0.0',
    this.minVersion = '1.0.0',
    this.forceUpdate = false,
    this.updateRequired = false,
    this.optionalUpdateAvailable = false,
    this.maintenanceMode = false,
    this.requireLoginApproval = false,
    this.updateMessage = '',
    this.updateUrl = '',
    this.checkedAt,
  });

  final String currentVersion;
  final String latestVersion;
  final String minVersion;
  final bool forceUpdate;
  final bool updateRequired;
  final bool optionalUpdateAvailable;
  final bool maintenanceMode;
  final bool requireLoginApproval;
  final String updateMessage;
  final String updateUrl;
  final DateTime? checkedAt;

  factory AppControlState.fromJson(
    Map<String, dynamic> json, {
    required String currentVersion,
  }) {
    final payload = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : json;

    final latest = (payload['latest_version'] ?? payload['version'] ?? '1.0.0')
        .toString()
        .trim();
    final min =
        (payload['min_version'] ?? payload['min_flutter_version'] ?? '1.0.0')
            .toString()
            .trim();
    final maintenance = _toBool(payload['maintenance_mode']);
    final forceFlag = _toBool(payload['force_update']);
    final belowMin = compareSemVer(currentVersion, min) < 0;
    final belowLatest = compareSemVer(currentVersion, latest) < 0;
    final mustUpdate =
        !maintenance && (_toBool(payload['update_required']) || forceFlag || belowMin);
    final optional = !maintenance && !mustUpdate && belowLatest;

    return AppControlState(
      currentVersion: currentVersion,
      latestVersion: latest.isEmpty ? '1.0.0' : latest,
      minVersion: min.isEmpty ? '1.0.0' : min,
      forceUpdate: forceFlag,
      updateRequired: mustUpdate,
      optionalUpdateAvailable: optional,
      maintenanceMode: maintenance,
      requireLoginApproval: _toBool(payload['require_login_approval']),
      updateMessage: (payload['update_message'] ?? '').toString().trim(),
      updateUrl: (payload['update_url'] ?? '').toString().trim(),
      checkedAt: DateTime.now(),
    );
  }

  static bool _toBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final s = value?.toString().trim().toLowerCase() ?? '';
    return s == '1' || s == 'true' || s == 'yes' || s == 'on';
  }

  /// Compares two semantic version strings (e.g. `1.2.3` vs `1.10.0`).
  static int compareSemVer(String a, String b) {
    final pa = _parseParts(a);
    final pb = _parseParts(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static List<int> _parseParts(String raw) {
    var clean = raw.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      clean = clean.substring(1);
    }
    if (clean.contains('+')) {
      clean = clean.split('+').first;
    }
    if (clean.contains('-')) {
      clean = clean.split('-').first;
    }
    return clean
        .split('.')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .toList(growable: false);
  }
}

class AppControlProvider extends ChangeNotifier {
  AppControlProvider({
    required DioClient dioClient,
    required AppConfig config,
  })  : _dio = dioClient,
        _config = config,
        _state = AppControlState(currentVersion: config.appVersion);

  DioClient _dio;
  final AppConfig _config;
  AppControlState _state;
  bool _checking = false;
  bool _optionalDismissed = false;
  DateTime? _lastAttempt;

  AppControlState get state => _state;
  bool get checking => _checking;
  bool get optionalDismissed => _optionalDismissed;
  bool get shouldShowOptionalBanner =>
      _state.optionalUpdateAvailable && !_optionalDismissed;

  void updateClient(DioClient dioClient) {
    _dio = dioClient;
  }

  void dismissOptionalUpdate() {
    _optionalDismissed = true;
    notifyListeners();
  }

  void applyState(AppControlState nextState) {
    final prevVersion = _state.latestVersion;
    _state = nextState;
    if (nextState.latestVersion != prevVersion) {
      _optionalDismissed = false;
    }
    notifyListeners();
  }

  Future<void> checkAppControl({bool force = false}) async {
    if (_checking) return;
    if (!force &&
        _lastAttempt != null &&
        DateTime.now().difference(_lastAttempt!) < const Duration(seconds: 20)) {
      return;
    }
    _checking = true;
    _lastAttempt = DateTime.now();
    try {
      final res = await _dio.get<dynamic>(
        '/app-version',
        queryParameters: {'app_version': _config.appVersion},
      );
      if (res.data is Map) {
        final next = AppControlState.fromJson(
          Map<String, dynamic>.from(res.data as Map),
          currentVersion: _config.appVersion,
        );
        applyState(next);
      }
    } catch (_) {
      // Keep app usable offline unless server explicitly enforces maintenance/update.
    } finally {
      _checking = false;
    }
  }
}
