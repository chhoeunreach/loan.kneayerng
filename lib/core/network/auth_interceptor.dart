import 'dart:async';

import 'package:dio/dio.dart';

typedef OnUnauthorized = FutureOr<void> Function();
typedef TokenReader = FutureOr<String?> Function();

class AuthInterceptor extends QueuedInterceptorsWrapper {
  AuthInterceptor({
    required TokenReader readToken,
    TokenReader? readUserType,
    TokenReader? readDeviceId,
    String appVersion = '1.0.0',
    String platform = 'android',
    required OnUnauthorized onUnauthorized,
  })  : _readToken = readToken,
        _readUserType = readUserType,
        _readDeviceId = readDeviceId,
        _appVersion = appVersion,
        _platform = platform,
        _onUnauthorized = onUnauthorized;

  final TokenReader _readToken;
  final TokenReader? _readUserType;
  final TokenReader? _readDeviceId;
  final String _appVersion;
  final String _platform;
  final OnUnauthorized _onUnauthorized;

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    options.headers['X-App-Version'] = _appVersion;
    options.headers['X-Platform'] = _platform;
    final deviceId = await _readDeviceId?.call();
    if (deviceId != null && deviceId.isNotEmpty) {
      options.headers['X-Device-Id'] = deviceId;
    }
    final token = await _readToken();
    if (token != null && token.isNotEmpty) {
      if (token.startsWith('Bearer ')) {
        options.headers['Authorization'] = token;
      } else {
        options.headers['Authorization'] = 'Bearer $token';
      }
      final userType = await _readUserType?.call();
      if (userType != null && userType.isNotEmpty) {
        options.headers['X-Social-Actor'] = userType;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final authHeader = err.requestOptions.headers['Authorization'];
    final requestWasAuthenticated =
        authHeader is String && authHeader.trim().isNotEmpty;

    if (err.response?.statusCode == 401 && requestWasAuthenticated) {
      await _onUnauthorized();
    }
    handler.next(err);
  }
}
