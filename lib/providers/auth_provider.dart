import 'package:flutter/foundation.dart';

import '../core/network/api_error_helper.dart';
import '../core/network/api_exception.dart';
import '../core/network/auth_event_bus.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/auth/data/auth_service.dart';
import '../features/auth/models/auth_response_model.dart';
import '../features/auth/models/auth_session.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required AuthRepository repository,
    required AuthEventBus authEvents,
  })  : _repository = repository,
        _authEvents = authEvents {
    _authEvents.onUnauthorized = () async {
      await logout();
    };
  }

  AuthRepository _repository;
  final AuthEventBus _authEvents;

  AuthSession? _session;
  PendingDeviceApprovalException? _pendingApproval;
  bool _initializing = true;
  bool _loading = false;
  String? _error;

  AuthSession? get session => _session;
  PendingDeviceApprovalException? get pendingApproval => _pendingApproval;
  bool get isAuthenticated => _session != null && _session!.token.isNotEmpty;
  String get actorType => (_session?.isStaff ?? false) ? 'staff' : 'customer';
  bool get initializing => _initializing;
  bool get loading => _loading;
  String? get error => _error;

  void updateRepository(AuthRepository repository) {
    _repository = repository;
  }

  bool hasPermission(String permission) =>
      _session?.hasPermission(permission) ?? false;

  int? get activeLocationId => _session?.selectedLocationId;

  Future<void> init() async {
    _initializing = true;
    notifyListeners();
    try {
      _session = await _repository.loadSession();
      if (_session != null && _session!.isStaff) {
        try {
          _session = await _repository.fetchStaffMe(_session!);
          await _repository.persistSession(_session!);
        } catch (_) {
          // Keep cached session if offline.
        }
      }
    } catch (_) {
      _session = null;
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> refreshStaffProfile() async {
    final current = _session;
    if (current == null || !current.isStaff) return;
    _session = await _repository.fetchStaffMe(current);
    await _repository.persistSession(_session!);
    notifyListeners();
  }

  Future<void> selectBranch(int? locationId) async {
    final current = _session;
    if (current == null || !current.isStaff) return;
    _session = locationId == null
        ? current.copyWith(clearSelectedLocation: true)
        : current.copyWith(selectedLocationId: locationId);
    await _repository.persistSession(_session!);
    notifyListeners();
  }

  Future<void> loginStaff(
      {required String username, required String password}) async {
    await _run(() async {
      _session = await _repository.loginStaff(
          username: username, password: password);
    });
  }

  Future<void> loginCustomer(
      {required String identifier, required String password}) async {
    await _run(() async {
      _session = await _repository.loginCustomer(
          identifier: identifier, password: password);
    });
  }

  Future<void> registerCustomer({
    required String name,
    required String phone,
    required String password,
    String? email,
  }) async {
    await _run(() async {
      _session = await _repository.registerCustomer(
        name: name,
        phone: phone,
        password: password,
        email: email,
      );
    });
  }

  Future<TelegramAuthInitResult> initTelegramLogin() =>
      _repository.initTelegramLogin();

  Future<bool> checkTelegramLogin(String loginToken) async {
    final completed = await _repository.pollAndCompleteTelegramLogin(loginToken);
    if (completed == null) return false;
    _session = completed;
    _error = null;
    notifyListeners();
    return true;
  }

  Future<void> logout() async {
    _authEvents.onUnauthorized = null;
    try {
      await _repository.logout();
      _session = null;
      _error = null;
      notifyListeners();
    } finally {
      _authEvents.onUnauthorized = () async {
        await logout();
      };
    }
  }

  void clearPendingApproval() {
    _pendingApproval = null;
    notifyListeners();
  }

  Future<bool> pollPendingApproval() async {
    final pending = _pendingApproval;
    if (pending == null) return false;
    final completed = await _repository.pollPendingLogin(
      sessionId: pending.sessionId,
      approvalCode: pending.approvalCode,
      userType: pending.userType,
    );
    if (completed == null) return false;
    _session = completed;
    _pendingApproval = null;
    _error = null;
    notifyListeners();
    return true;
  }

  Future<void> verifyDeviceSession() async {
    final current = _session;
    if (current == null || current.token.isEmpty) return;
    final active = await _repository.verifyDeviceSession(
      isCustomer: current.isCustomer,
    );
    if (!active) {
      await logout();
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    _loading = true;
    _error = null;
    _pendingApproval = null;
    notifyListeners();
    try {
      await action();
    } on PendingDeviceApprovalException catch (e) {
      _pendingApproval = e;
      _error = null;
      rethrow;
    } on ApiException catch (e) {
      _error = extractApiMessage(e);
      rethrow;
    } catch (e) {
      _error = extractApiMessage(e);
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
