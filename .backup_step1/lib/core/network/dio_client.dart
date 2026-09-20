import 'dart:async';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'api_exception.dart';

class DioClient {
  DioClient({
    required AppConfig config,
    List<Interceptor> interceptors = const [],
  }) : _dio = Dio(
          BaseOptions(
            baseUrl: config.apiBaseUrl,
            connectTimeout: Duration(seconds: config.timeoutSeconds),
            receiveTimeout: Duration(seconds: config.timeoutSeconds),
            sendTimeout: Duration(seconds: config.timeoutSeconds),
            headers: {
              'Accept': 'application/json',
            },
          ),
        ) {
    _dio.interceptors.addAll(interceptors);
  }

  final Dio _dio;

  Future<Response<T>> get<T>(String path, {Map<String, dynamic>? queryParameters}) async {
    try {
      return await _dio.get<T>(path, queryParameters: queryParameters);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      return await _dio.post<T>(path, data: data, queryParameters: queryParameters, options: options);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  ApiException _mapDioError(DioException e) {
    final status = e.response?.statusCode;
    final message = () {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        return 'Request timeout';
      }
      if (e.type == DioExceptionType.connectionError) return 'Connection error';
      if (e.type == DioExceptionType.cancel) return 'Request cancelled';
      if (status == null) return 'Network error';
      if (status == 401) return 'Unauthorized';
      if (status == 403) return 'Permission denied';
      if (status >= 500) return 'Server error';
      final data = e.response?.data;
      if (data is Map<String, dynamic>) {
        final msg = data['message'];
        if (msg != null) return msg.toString();
      }
      return 'Request failed';
    }();
    return ApiException(message: message, statusCode: status, details: e.response?.data);
  }
}

