import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/network/auth_interceptor.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../data/auth_repository.dart';
import '../data/auth_service.dart';
import '../models/auth_session.dart';

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
final secureStorageProvider = Provider<SecureStorageService>((ref) => SecureStorageService());

final authProvider = Provider<AuthController>((ref) {
  final controller = AuthController(ref);
  ref.onDispose(controller.dispose);
  return controller;
});

class AuthController {
  AuthController(this._ref) {
    unawaited(_init());
  }

  final Ref _ref;
  final _authStateController = StreamController<void>.broadcast();

  AuthSession? _session;
  AuthSession? get session => _session;

  Stream<void> get authStateStream => _authStateController.stream;

  Future<void> _init() async {
    final repo = _ref.read(authRepositoryProvider);
    _session = await repo.loadSession();
    _authStateController.add(null);
  }

  Future<void> loginStaff({required String username, required String password}) async {
    final repo = _ref.read(authRepositoryProvider);
    _session = await repo.loginStaff(username: username, password: password);
    _authStateController.add(null);
  }

  Future<void> loginCustomer({required String identifier, required String password}) async {
    final repo = _ref.read(authRepositoryProvider);
    _session = await repo.loginCustomer(identifier: identifier, password: password);
    _authStateController.add(null);
  }

  Future<void> logout() async {
    final repo = _ref.read(authRepositoryProvider);
    await repo.logout();
    _session = null;
    _authStateController.add(null);
  }

  void dispose() {
    _authStateController.close();
  }
}

final dioClientProvider = Provider<DioClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final auth = ref.watch(authProvider);
  final storage = ref.watch(secureStorageProvider);

  final interceptor = AuthInterceptor(
    readToken: () async => auth.session?.token ?? (await storage.read(key: StorageKeys.token)),
    onUnauthorized: () async => auth.logout(),
  );

  return DioClient(config: config, interceptors: [interceptor]);
});

final authServiceProvider = Provider<AuthService>((ref) => AuthService(ref.watch(dioClientProvider)));
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(service: ref.watch(authServiceProvider), storage: ref.watch(secureStorageProvider)),
);
