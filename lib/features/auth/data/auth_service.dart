import 'package:dio/dio.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/utils/parsers.dart';
import '../models/auth_response_model.dart';

class AuthService {
  AuthService(this._client);

  final DioClient _client;

  Future<AuthResponseModel> staffLogin(
      {required String username, required String password}) async {
    final trimmed = username.trim();
    final isEmail = trimmed.contains('@');
    final res = await _client.post<dynamic>(
      '/login',
      data: {
        if (isEmail) 'email': trimmed else 'username': trimmed,
        'password': password,
      },
      options: Options(headers: {'Content-Type': 'application/json'}),
    );
    final json = parseMap(res.data);
    return AuthResponseModel.fromJson(json, userType: 'staff');
  }

  Future<AuthResponseModel> customerLogin(
      {required String identifier, required String password}) async {
    final trimmed = identifier.trim();
    final res = await _client.post<dynamic>(
      '/customer/login',
      data: {
        'login': trimmed,
        'identifier': trimmed,
        'phone': trimmed,
        'password': password,
        'device_name': 'flutter-app',
      },
      options: Options(headers: {'Content-Type': 'application/json'}),
    );
    final json = parseMap(res.data);
    return AuthResponseModel.fromJson(json, userType: 'customer');
  }
}
