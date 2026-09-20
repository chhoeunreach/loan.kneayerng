import 'package:flutter/foundation.dart';

import '../core/network/auth_event_bus.dart';
import '../core/network/api_exception.dart';
import '../core/network/api_error_helper.dart';
import '../features/auth/data/auth_repository.dart';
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
  bool _initializing = true;
  bool _loading = false;
  String? _error;

  AuthSession? get session => _session;
  bool get initializing => _initializing;
  bool get loading => _loading;
  String? get error => _error;

  void updateRepository(AuthRepository repository) {
    _repository = repository;
  }

  Future<void> init() async {
    _initializing = true;
    notifyListeners();
    try {
      _session = await _repository.loadSession();
    } catch (_) {
      _session = null;
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> loginStaff({required String username, required String password}) async {
    await _run(() async {
      _session = await _repository.loginStaff(username: username, password: password);
    });
  }

  Future<void> loginCustomer({required String identifier, required String password}) async {
    await _run(() async {
      _session = await _repository.loginCustomer(identifier: identifier, password: password);
    });
  }

  Future<void> logout() async {
    // Avoid re-entrant loops from 401 interceptor.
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

  Future<void> _run(Future<void> Function() action) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await action();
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
