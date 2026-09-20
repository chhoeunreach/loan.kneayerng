import 'dart:convert';

import '../../../core/constants/storage_keys.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../models/auth_session.dart';
import '../models/user_model.dart';
import 'auth_service.dart';

class AuthRepository {
  AuthRepository({
    required AuthService service,
    required SecureStorageService storage,
  })  : _service = service,
        _storage = storage;

  final AuthService _service;
  final SecureStorageService _storage;

  Future<AuthSession?> loadSession() async {
    final token = await _storage.read(key: StorageKeys.token);
    final userType = await _storage.read(key: StorageKeys.userType);
    final profileJson = await _storage.read(key: StorageKeys.userProfile);
    final permsJson = await _storage.read(key: StorageKeys.permissions);
    if (token == null || token.isEmpty || userType == null || userType.isEmpty || profileJson == null) return null;
    final user = UserModel.fromJson(jsonDecode(profileJson) as Map<String, dynamic>);
    final permissions = permsJson == null ? <String>[] : (jsonDecode(permsJson) as List).map((e) => e.toString()).toList();
    return AuthSession(token: token, userType: userType, user: user, permissions: permissions);
  }

  Future<AuthSession> loginStaff({required String username, required String password}) async {
    final response = await _service.staffLogin(username: username, password: password);
    if (!response.success) throw Exception(response.message);
    final data = response.data ?? const {};
    final token = (data['token'] ?? data['access_token'] ?? '').toString();
    final userJson = (data['user'] as Map?)?.cast<String, dynamic>() ?? data.cast<String, dynamic>();
    final user = UserModel.fromJson(userJson);
    final permissions = (data['permissions'] as List?)?.map((e) => e.toString()).toList() ?? const [];
    final session = AuthSession(token: token, userType: UserType.staff.value, user: user, permissions: permissions);
    await persistSession(session);
    return session;
  }

  Future<AuthSession> loginCustomer({required String identifier, required String password}) async {
    final response = await _service.customerLogin(identifier: identifier, password: password);
    if (!response.success) throw Exception(response.message);
    final data = response.data ?? const {};
    final token = (data['token'] ?? data['access_token'] ?? '').toString();
    final userJson = (data['user'] as Map?)?.cast<String, dynamic>() ?? data.cast<String, dynamic>();
    final user = UserModel.fromJson(userJson);
    final session = AuthSession(token: token, userType: UserType.customer.value, user: user, permissions: const []);
    await persistSession(session);
    return session;
  }

  Future<void> persistSession(AuthSession session) async {
    await _storage.write(key: StorageKeys.token, value: session.token);
    await _storage.write(key: StorageKeys.userType, value: session.userType);
    await _storage.write(key: StorageKeys.userProfile, value: jsonEncode(session.user.toJson()));
    await _storage.write(key: StorageKeys.permissions, value: jsonEncode(session.permissions));
  }

  Future<void> logout() async {
    await _storage.deleteAll();
  }
}

