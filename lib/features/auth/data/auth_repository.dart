import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../../../core/constants/storage_keys.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../core/utils/parsers.dart';
import '../models/auth_response_model.dart';
import '../models/auth_session.dart';
import '../models/branch_location_model.dart';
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
    final userType = await _storage.read(key: StorageKeys.userType);
    final profileJson = await _storage.read(key: StorageKeys.userProfile);
    final permsJson = await _storage.read(key: StorageKeys.permissions);
    final rolesJson = await _storage.read(key: StorageKeys.roles);
    final locationsJson = await _storage.read(key: StorageKeys.locations);
    final businessIdRaw = await _storage.read(key: StorageKeys.businessId);
    final selectedLocRaw =
        await _storage.read(key: StorageKeys.selectedLocationId);

    if (token == null ||
        token.isEmpty ||
        userType == null ||
        userType.isEmpty ||
        profileJson == null) {
      return null;
    }

    final user = UserModel.fromJson(parseMap(jsonDecode(profileJson)));
    final permissions = permsJson == null
        ? const <String>[]
        : parseList(jsonDecode(permsJson), (e) => parseString(e));
    final roles = rolesJson == null
        ? const <String>[]
        : parseList(jsonDecode(rolesJson), (e) => parseString(e));
    final locations = locationsJson == null
        ? const <BranchLocationModel>[]
        : parseList(
            jsonDecode(locationsJson),
            (e) => BranchLocationModel.fromJson(parseMap(e)),
          );
    final businessId =
        businessIdRaw == null ? null : int.tryParse(businessIdRaw);
    final selectedLocationId =
        selectedLocRaw == null ? null : int.tryParse(selectedLocRaw);

    return AuthSession(
      token: token,
      userType: userType,
      user: user,
      permissions: permissions,
      roles: roles,
      locations: locations,
      businessId: businessId,
      selectedLocationId: selectedLocationId,
    );
  }

  Future<AuthSession> loginStaff(
      {required String username, required String password}) async {
    _debugLog('loginStaff() started for $username');
    final AuthResponseModel response =
        await _service.staffLogin(username: username, password: password);
    if (!response.success) {
      throw ApiException(
        message: response.message.isEmpty
            ? 'Incorrect username or password'
            : response.message,
        statusCode: 401,
      );
    }

    final token = response.token;
    if (token.isEmpty) {
      throw ApiException(
          message: 'Login response missing token', statusCode: 500);
    }

    final user = response.profile;
    if (user == null) {
      throw ApiException(
          message: 'Login response missing user profile', statusCode: 500);
    }

    await _storage.write(key: StorageKeys.token, value: token);
    await _storage.write(
        key: StorageKeys.userType, value: UserType.staff.value);

    var session = AuthSession(
      token: token,
      userType: UserType.staff.value,
      user: user,
      permissions: response.permissions,
      roles: response.roles,
      locations: response.locations,
      businessId: response.businessId,
      selectedLocationId: response.locations.length == 1
          ? response.locations.first.id
          : null,
    );

    // Fetch /me if login payload omitted roles/locations (POS 6.12 integration).
    if (session.locations.isEmpty && session.roles.isEmpty) {
      try {
        session = await fetchStaffMe(session);
      } catch (e) {
        _debugLog('fetchStaffMe fallback skipped: $e');
      }
    }

    await persistSession(session);
    return session;
  }

  Future<AuthSession> fetchStaffMe(AuthSession current) async {
    final res = await _authedClient.get<dynamic>('/me');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      return current;
    }
    final data = parseMap(api.data);
    final permissions =
        parseList(data['permissions'], (e) => parseString(e));
    final roles = parseList(data['roles'], (e) => parseString(e));
    final locations = parseList(
      data['locations'],
      (e) => BranchLocationModel.fromJson(parseMap(e)),
    );
    final rawBizId = data['business_id'];
    final businessId = rawBizId == null ? current.businessId : parseInt(rawBizId);

    int? selectedLoc = current.selectedLocationId;
    if (selectedLoc != null &&
        locations.isNotEmpty &&
        !locations.any((l) => l.id == selectedLoc)) {
      selectedLoc = null;
    }
    if (selectedLoc == null && locations.length == 1) {
      selectedLoc = locations.first.id;
    }

    return current.copyWith(
      permissions: permissions.isNotEmpty ? permissions : current.permissions,
      roles: roles.isNotEmpty ? roles : current.roles,
      locations: locations.isNotEmpty ? locations : current.locations,
      businessId: businessId,
      selectedLocationId: selectedLoc,
    );
  }

  Future<AuthSession> loginCustomer(
      {required String identifier, required String password}) async {
    _debugLog('loginCustomer() started for $identifier');
    final AuthResponseModel response = await _service.customerLogin(
        identifier: identifier, password: password);
    if (!response.success) {
      throw ApiException(
        message: response.message.isEmpty
            ? 'Incorrect username or password'
            : response.message,
        statusCode: 401,
      );
    }

    final token = response.token;
    if (token.isEmpty) {
      throw ApiException(
          message: 'Login response missing token', statusCode: 500);
    }

    await _storage.write(key: StorageKeys.token, value: token);
    await _storage.write(
        key: StorageKeys.userType, value: UserType.customer.value);

    var user = response.profile;
    user ??= await fetchCustomerProfile();

    final session = AuthSession(
      token: token,
      userType: UserType.customer.value,
      user: user,
      permissions: const [],
    );
    await persistSession(session);
    return session;
  }

  Future<AuthSession> registerCustomer({
    required String name,
    required String phone,
    required String password,
    String? email,
  }) async {
    final response = await _service.customerRegister(
      name: name,
      phone: phone,
      password: password,
      email: email,
    );

    if (!response.success) {
      throw ApiException(
        message: response.message.isEmpty
            ? 'Registration failed'
            : response.message,
        statusCode: 422,
      );
    }

    final token = response.token;
    if (token.isEmpty) {
      throw ApiException(
          message: 'Registration response missing token', statusCode: 500);
    }

    await _storage.write(key: StorageKeys.token, value: token);
    await _storage.write(
        key: StorageKeys.userType, value: UserType.customer.value);

    var user = response.profile;
    user ??= await fetchCustomerProfile();

    final session = AuthSession(
      token: token,
      userType: UserType.customer.value,
      user: user,
      permissions: const [],
    );
    await persistSession(session);
    return session;
  }

  Future<TelegramAuthInitResult> initTelegramLogin() =>
      _service.initTelegramAuth();

  Future<AuthSession?> pollAndCompleteTelegramLogin(String loginToken) async {
    final res = await _service.pollTelegramAuth(loginToken);
    if (res.status == 'expired') {
      throw ApiException(
          message: 'Telegram login expired. Please try again.', statusCode: 422);
    }
    if (res.status != 'verified' || res.apiToken.isEmpty) {
      return null;
    }

    await _storage.write(key: StorageKeys.token, value: res.apiToken);
    await _storage.write(
        key: StorageKeys.userType, value: UserType.customer.value);

    final user = res.userMap.isNotEmpty
        ? UserModel.fromJson(res.userMap)
        : await fetchCustomerProfile();

    final session = AuthSession(
      token: res.apiToken,
      userType: UserType.customer.value,
      user: user,
      permissions: const [],
    );
    await persistSession(session);
    return session;
  }

  Future<UserModel> fetchCustomerProfile() async {
    final res = await _authedClient.get<dynamic>('/customer/profile');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw ApiException(
          message: api.message.isEmpty ? 'Failed to load profile' : api.message);
    }
    return UserModel.fromJson(parseMap(api.data));
  }

  Future<void> persistSession(AuthSession session) async {
    await _storage.write(key: StorageKeys.token, value: session.token);
    await _storage.write(key: StorageKeys.userType, value: session.userType);
    await _storage.write(
        key: StorageKeys.userProfile, value: jsonEncode(session.user.toJson()));
    await _storage.write(
        key: StorageKeys.permissions, value: jsonEncode(session.permissions));
    await _storage.write(
        key: StorageKeys.roles, value: jsonEncode(session.roles));
    await _storage.write(
      key: StorageKeys.locations,
      value: jsonEncode(session.locations.map((e) => e.toJson()).toList()),
    );
    if (session.businessId != null) {
      await _storage.write(
          key: StorageKeys.businessId, value: session.businessId.toString());
    }
    if (session.selectedLocationId != null) {
      await _storage.write(
        key: StorageKeys.selectedLocationId,
        value: session.selectedLocationId.toString(),
      );
    } else {
      await _storage.delete(key: StorageKeys.selectedLocationId);
    }
  }

  Future<void> logout() async {
    await _storage.deleteAll();
  }
}
