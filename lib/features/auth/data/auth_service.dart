import 'package:dio/dio.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/parsers.dart';
import '../models/auth_response_model.dart';

class TelegramAuthInitResult {
  const TelegramAuthInitResult({
    required this.token,
    required this.botDeepLink,
  });

  final String token;
  final String botDeepLink;
}

class TelegramAuthPollResult {
  const TelegramAuthPollResult({
    required this.status,
    required this.apiToken,
    required this.userMap,
    required this.isNewCustomer,
  });

  final String status;
  final String apiToken;
  final Map<String, dynamic> userMap;
  final bool isNewCustomer;
}

class AuthService {
  AuthService(this._client);

  final DioClient _client;

  Future<TelegramAuthInitResult> initTelegramAuth() async {
    final res = await _client.post<dynamic>('/public/auth/telegram/init');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to start Telegram login'
          : api.message;
    }
    final data = parseMap(api.data);
    return TelegramAuthInitResult(
      token: parseString(data['token']),
      botDeepLink: parseString(data['bot_deep_link']),
    );
  }

  Future<TelegramAuthPollResult> pollTelegramAuth(String token) async {
    final res =
        await _client.get<dynamic>('/public/auth/telegram/$token/status');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    final data = parseMap(api.data);
    return TelegramAuthPollResult(
      status: parseString(data['status']),
      apiToken: parseString(data['token']),
      userMap: parseMap(data['user']),
      isNewCustomer: parseBool(data['is_new_customer']),
    );
  }

  Future<AuthResponseModel> staffLogin({
    required String username,
    required String password,
    String? deviceId,
    String? deviceName,
    String? platform,
    String? appVersion,
  }) async {
    final trimmed = username.trim();
    final isEmail = trimmed.contains('@');
    final res = await _client.post<dynamic>(
      '/login',
      data: {
        if (isEmail) 'email': trimmed else 'username': trimmed,
        'password': password,
        if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
        if (deviceName != null && deviceName.isNotEmpty)
          'device_name': deviceName,
        if (platform != null && platform.isNotEmpty) 'platform': platform,
        if (appVersion != null && appVersion.isNotEmpty)
          'app_version': appVersion,
      },
      options: Options(headers: {'Content-Type': 'application/json'}),
    );
    final json = parseMap(res.data);
    return AuthResponseModel.fromJson(json, userType: 'staff');
  }

  Future<AuthResponseModel> customerLogin({
    required String identifier,
    required String password,
    String? deviceId,
    String? deviceName,
    String? platform,
    String? appVersion,
  }) async {
    final trimmed = identifier.trim();
    final res = await _client.post<dynamic>(
      '/customer/login',
      data: {
        'login': trimmed,
        'identifier': trimmed,
        'phone': trimmed,
        'password': password,
        'device_name':
            (deviceName != null && deviceName.isNotEmpty) ? deviceName : 'flutter-app',
        if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
        if (platform != null && platform.isNotEmpty) 'platform': platform,
        if (appVersion != null && appVersion.isNotEmpty)
          'app_version': appVersion,
      },
      options: Options(headers: {'Content-Type': 'application/json'}),
    );
    final json = parseMap(res.data);
    return AuthResponseModel.fromJson(json, userType: 'customer');
  }

  Future<AuthResponseModel> pollDeviceLoginStatus({
    required int sessionId,
    required String approvalCode,
    required String userType,
  }) async {
    final res = await _client.get<dynamic>(
      '/device-login/status',
      queryParameters: {
        'session_id': sessionId,
        'approval_code': approvalCode,
      },
    );
    return AuthResponseModel.fromJson(parseMap(res.data), userType: userType);
  }

  Future<Map<String, dynamic>> pingDeviceSession({
    required bool isCustomer,
    String? deviceId,
    String? appVersion,
  }) async {
    final prefix = isCustomer ? '/customer' : '';
    final res = await _client.post<dynamic>(
      '$prefix/device-sessions/ping',
      data: {
        if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
        if (appVersion != null && appVersion.isNotEmpty)
          'app_version': appVersion,
      },
    );
    return parseMap(res.data);
  }

  Future<AuthResponseModel> customerRegister({
    required String name,
    required String phone,
    required String password,
    String? email,
  }) async {
    final res = await _client.post<dynamic>(
      '/customer/register',
      data: {
        'name': name.trim(),
        'phone': phone.trim(),
        'password': password,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        'device_name': 'flutter-app',
      },
      options: Options(headers: {'Content-Type': 'application/json'}),
    );
    final json = parseMap(res.data);
    return AuthResponseModel.fromJson(json, userType: 'customer');
  }
}
