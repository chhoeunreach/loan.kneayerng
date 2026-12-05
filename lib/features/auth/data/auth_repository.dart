import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/storage_keys.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/services/device_identity_service.dart';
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
    DeviceIdentityService? deviceIdentity,
    AppConfig? appConfig,
  })  : _service = service,
        _authedClient = authedClient,
        _storage = storage,
        _deviceIdentity = deviceIdentity,
        _appConfig = appConfig;

  final AuthService _service;
  final DioClient _authedClient;
  final SecureStorageService _storage;
  final DeviceIdentityService? _deviceIdentity;
  final AppConfig? _appConfig;

  Future<Map<String, String?>> _deviceMeta() async {
    final deviceId = await _deviceIdentity?.getDeviceId();
    return {
      'deviceId': deviceId,
      'deviceName': _deviceIdentity?.deviceDisplayName(),
      'platform': _deviceIdentity?.platformName(),
      'appVersion': _appConfig?.appVersion,
    };
  }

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
    final meta = await _deviceMeta();
    final AuthResponseModel response = await _service.staffLogin(
      username: username,
      password: password,
      deviceId: meta['deviceId'],
      deviceName: meta['deviceName'],
      platform: meta['platform'],
      appVersion: meta['appVersion'],
    );
    return _completeAuthResponse(response, expectedUserType: UserType.staff.value);
  }

  Future<AuthSession> _completeAuthResponse(
    AuthResponseModel response, {
    required String expectedUserType,
  }) async {
    if (!response.success) {
      throw ApiException(
        message: response.message.isEmpty
            ? 'Incorrect username or password'
            : response.message,
        statusCode: 401,
      );
    }

    if (response.requiresApproval &&
        response.sessionId != null &&
        response.approvalCode.isNotEmpty) {
      throw PendingDeviceApprovalException(
        userType: expectedUserType,
        sessionId: response.sessionId!,
        approvalCode: response.approvalCode,
        message: response.message.isNotEmpty
            ? response.message
            : 'Waiting for administrator approval.',
      );
    }

    final token = response.token;
    if (token.isEmpty) {
      throw ApiException(
          message: 'Login response missing token', statusCode: 500);
    }

    await _storage.write(key: StorageKeys.token, value: token);
    await _storage.write(key: StorageKeys.userType, value: expectedUserType);

    if (expectedUserType == UserType.customer.value) {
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

    final user = response.profile;
    if (user == null) {
      throw ApiException(
          message: 'Login response missing user profile', statusCode: 500);
    }

    var session = AuthSession(
      token: token,
      userType: UserType.staff.value,
      user: user,
      permissions: response.permissions,
      roles: response.roles,
      locations: response.locations,
      businessId: response.businessId,
      selectedLocationId:
          response.locations.length == 1 ? response.locations.first.id : null,
    );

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

  Future<AuthSession?> pollPendingLogin({
    required int sessionId,
    required String approvalCode,
    required String userType,
  }) async {
    final res = await _service.pollDeviceLoginStatus(
      sessionId: sessionId,
      approvalCode: approvalCode,
      userType: userType,
    );
    final status = res.approvalStatus.toLowerCase();
    if (status == 'pending' || !res.success && status.isEmpty) {
      return null;
    }
    if (status == 'rejected' || status == 'terminated') {
      throw ApiException(
        message: res.message.isNotEmpty
            ? res.message
            : 'Your device login request was rejected or terminated.',
        statusCode: 403,
      );
    }
    if (status == 'approved' && res.token.isNotEmpty) {
      return _completeAuthResponse(res, expectedUserType: userType);
    }
    return null;
  }

  Future<bool> verifyDeviceSession({required bool isCustomer}) async {
    try {
      final meta = await _deviceMeta();
      final data = await _service.pingDeviceSession(
        isCustomer: isCustomer,
        deviceId: meta['deviceId'],
        appVersion: meta['appVersion'],
      );
      final payload = parseMap(data['data']);
      if (payload.containsKey('active') && payload['active'] == false) {
        return false;
      }
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401) return false;
      return true;
    } catch (_) {
      return true;
    }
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
    final meta = await _deviceMeta();
    final AuthResponseModel response = await _service.customerLogin(
      identifier: identifier,
      password: password,
      deviceId: meta['deviceId'],
      deviceName: meta['deviceName'],
      platform: meta['platform'],
      appVersion: meta['appVersion'],
    );
    return _completeAuthResponse(response, expectedUserType: UserType.customer.value);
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
