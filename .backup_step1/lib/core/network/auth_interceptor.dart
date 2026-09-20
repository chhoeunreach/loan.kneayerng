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
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _readToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401) {
      await _onUnauthorized();
    }
    handler.next(err);
  }
}

