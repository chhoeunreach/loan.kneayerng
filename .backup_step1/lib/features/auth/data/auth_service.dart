import 'package:dio/dio.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';

class AuthService {
  AuthService(this._client);

  final DioClient _client;

  Future<ApiResponse<Map<String, dynamic>>> staffLogin({required String username, required String password}) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/login',
      data: {'username': username, 'email': username, 'password': password},
      options: Options(headers: {'Content-Type': 'application/json'}),
    );
    return ApiResponse.fromJson(res.data ?? const {});
  }

  Future<ApiResponse<Map<String, dynamic>>> customerLogin({required String identifier, required String password}) async {
    final res = await _client.post<Map<String, dynamic>>(
      '/customer/login',
      data: {'identifier': identifier, 'phone': identifier, 'password': password},
      options: Options(headers: {'Content-Type': 'application/json'}),
    );
    return ApiResponse.fromJson(res.data ?? const {});
  }
}

