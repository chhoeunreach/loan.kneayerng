import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../../../core/constants/storage_keys.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../core/utils/parsers.dart';
import '../models/auth_session.dart';
import '../models/auth_response_model.dart';
import '../models/user_model.dart';
import 'auth_service.dart';

class AuthRepository {
  AuthRepository({
    required AuthService service,
    required DioClient authedClient,
    required SecureStorageService storage,
  })  : _service = service,
        _authedClient = authedClient,
        _storage = storage;

  final AuthService _service;
  final DioClient _authedClient;
  final SecureStorageService _storage;

  void _debugLog(String message, {Object? error}) {
    if (!kDebugMode) return;
    developer.log(message, name: 'AuthRepository', error: error);
  }

  Future<AuthSession?> loadSession() async {
    _debugLog('loadSession() started');
    final token = await _storage.read(key: StorageKeys.token);
    _debugLog('loadSession() token read: ${token != null}');
    final userType = await _storage.read(key: StorageKeys.userType);
    _debugLog('loadSession() userType read: $userType');
    final profileJson = await _storage.read(key: StorageKeys.userProfile);
    _debugLog('loadSession() profileJson read: ${profileJson != null}');
    final permsJson = await _storage.read(key: StorageKeys.permissions);
    _debugLog('loadSession() permsJson read: ${permsJson != null}');
    if (token == null || token.isEmpty || userType == null || userType.isEmpty || profileJson == null) {
      _debugLog('loadSession() returning null');
      return null;
    }
    final user = UserModel.fromJson(parseMap(jsonDecode(profileJson)));
    final permissions = permsJson == null ? const <String>[] : parseList(jsonDecode(permsJson), (e) => parseString(e));
    _debugLog('loadSession() returning session');
    return AuthSession(token: token, userType: userType, user: user, permissions: permissions);
  }

  Future<AuthSession> loginStaff({required String username, required String password}) async {
    _debugLog('loginStaff() started for $username');
    final AuthResponseModel response = await _service.staffLogin(username: username, password: password);
    _debugLog('loginStaff() response success: ${response.success}');
    if (!response.success) {
      _debugLog('loginStaff() failed: ${response.message}');
      throw ApiException(message: response.message.isEmpty ? 'Incorrect username or password' : response.message, statusCode: 401);
    }

    final token = response.token;
    _debugLog('loginStaff() token obtained: ${token.isNotEmpty}');
    if (token.isEmpty) {
      _debugLog('loginStaff() error: Token is empty.');
      throw ApiException(message: 'Login response missing token', statusCode: 500);
    }

    final user = response.profile;
    if (user == null) {
      throw ApiException(message: 'Login response missing user profile', statusCode: 500);
    }

    // Optional.
    final permissions = response.permissions;
    
    final session = AuthSession(token: token, userType: UserType.staff.value, user: user, permissions: permissions);
    await persistSession(session);
    _debugLog('loginStaff() session persisted successfully');
    return session;
  }

  Future<AuthSession> loginCustomer({required String identifier, required String password}) async {
    _debugLog('loginCustomer() started for $identifier');
    final AuthResponseModel response = await _service.customerLogin(identifier: identifier, password: password);
    _debugLog('loginCustomer() response success: ${response.success}');
    if (!response.success) {
      _debugLog('loginCustomer() failed: ${response.message}');
      throw ApiException(message: response.message.isEmpty ? 'Incorrect username or password' : response.message, statusCode: 401);
    }

    final token = response.token;
    _debugLog('loginCustomer() token obtained: ${token.isNotEmpty}');
    if (token.isEmpty) {
      _debugLog('loginCustomer() error: Token is empty.');
      throw ApiException(message: 'Login response missing token', statusCode: 500);
    }

    // Persist token first so subsequent authed calls include Bearer token.
    _debugLog('loginCustomer() persisting temporary token');
    await _storage.write(key: StorageKeys.token, value: token);
    await _storage.write(key: StorageKeys.userType, value: UserType.customer.value);

    // Prefer login response profile, fallback to /customer/profile.
    var user = response.profile;
    if (user == null) {
      _debugLog('loginCustomer() login response missing profile, fetching /customer/profile...');
      user = await fetchCustomerProfile();
    }
    _debugLog('loginCustomer() profile resolved: ${user.name}');
    final session = AuthSession(token: token, userType: UserType.customer.value, user: user, permissions: const []);
    await persistSession(session);
    _debugLog('loginCustomer() session persisted successfully');
    return session;
  }

  Future<UserModel> fetchCustomerProfile() async {
    final res = await _authedClient.get<dynamic>('/customer/profile');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw ApiException(message: api.message.isEmpty ? 'Failed to load profile' : api.message);
    }
    return UserModel.fromJson(parseMap(api.data));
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
