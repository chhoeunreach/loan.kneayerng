import 'dart:async';

import 'package:dio/dio.dart';

typedef OnUnauthorized = FutureOr<void> Function();
typedef TokenReader = FutureOr<String?> Function();

class AuthInterceptor extends QueuedInterceptorsWrapper {
  AuthInterceptor({
    required TokenReader readToken,
    required OnUnauthorized onUnauthorized,
  })  : _readToken = readToken,
        _onUnauthorized = onUnauthorized;

  final TokenReader _readToken;
  final OnUnauthorized _onUnauthorized;

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _readToken();
    if (token != null && token.isNotEmpty) {
      if (token.startsWith('Bearer ')) {
        options.headers['Authorization'] = token;
      } else {
        options.headers['Authorization'] = 'Bearer $token';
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
