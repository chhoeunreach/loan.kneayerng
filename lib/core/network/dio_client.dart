import 'dart:async';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'api_exception.dart';

class DioClient {
  DioClient({
    required AppConfig config,
    List<Interceptor> interceptors = const [],
  })  : _config = config,
        _dio = Dio(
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
  final AppConfig _config;

  String get baseUrl => _config.baseUrl;

  String resolvePublicUrl(String url) {
    var value = url.trim().replaceAll('\\', '/');
    if (value.isEmpty) return '';

    if (value.startsWith('data:') || value.startsWith('blob:')) {
      return value;
    }

    final parsed = Uri.tryParse(value);
    if (parsed != null && parsed.hasScheme) {
      final host = parsed.host.toLowerCase();
      if (host == 'localhost' ||
          host == '127.0.0.1' ||
          host == '0.0.0.0' ||
          host == 'pos.kneayerng.com') {
        final publicBase = _config.baseUrl.endsWith('/')
            ? Uri.parse(_config.baseUrl)
            : Uri.parse('${_config.baseUrl}/');
        final path = parsed.path.startsWith('/')
            ? parsed.path.substring(1)
            : parsed.path;
        return publicBase
            .resolve('$path${parsed.hasQuery ? '?${parsed.query}' : ''}')
            .toString();
      }
      return value;
    }

    final publicBase = _config.baseUrl.endsWith('/')
        ? Uri.parse(_config.baseUrl)
        : Uri.parse('${_config.baseUrl}/');
    final cleanRelative = value.startsWith('/') ? value.substring(1) : value;
    return publicBase.resolve(cleanRelative).toString();
  }

  Future<Response<dynamic>> download(
    String urlPath,
    String savePath, {
    ProgressCallback? onReceiveProgress,
    CancelToken? cancelToken,
  }) async {
    try {
      final resolvedUrl = resolvePublicUrl(urlPath);
      final response = await _dio.download(
        resolvedUrl,
        savePath,
        onReceiveProgress: onReceiveProgress,
        cancelToken: cancelToken,
      );
      if (kDebugMode) {
        debugPrint('DIO DOWNLOAD $resolvedUrl -> $savePath');
      }
      return response;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await _dio.get<T>(
        path,
        queryParameters: queryParameters,
        options: options,
      );
      if (kDebugMode) {
        debugPrint('DIO GET $path -> ${response.data}');
      }
      return response;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      final response = await _dio.post<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        onSendProgress: onSendProgress,
      );
      if (kDebugMode) {
        debugPrint('DIO POST $path -> ${response.data}');
      }
      return response;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Response<T>> put<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await _dio.put<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      if (kDebugMode) {
        debugPrint('DIO PUT $path -> ${response.data}');
      }
      return response;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Response<T>> delete<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await _dio.delete<T>(path,
          data: data, queryParameters: queryParameters, options: options);
      if (kDebugMode) {
        debugPrint('DIO DELETE $path -> ${response.data}');
      }
      return response;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  ApiException _mapDioError(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    developer.log(
      'DioError: status=$status, data=$data, type=${e.type}',
      name: 'DioClient',
      error: e,
    );

    String? serverMessage;
    if (data is Map<String, dynamic>) {
      serverMessage = (data['message'] ?? data['error'])?.toString();
    }

    final message = () {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        return 'Request timeout';
      }
      if (e.type == DioExceptionType.connectionError) {
        final errorText = '${e.message} ${e.error}'.toLowerCase();
        if (kIsWeb && errorText.contains('xmlhttprequest')) {
          return 'Browser blocked the request. Check server CORS for this web URL, or test on Android/iOS.';
        }
        return 'Connection error';
      }
      if (e.type == DioExceptionType.cancel) return 'Request cancelled';

      if (serverMessage != null && serverMessage.isNotEmpty) {
        return serverMessage;
      }

      if (status == null) return 'Network error';
      if (status == 401) return 'Unauthorized';
      if (status == 403) return 'Permission denied';
      if (status == 404) return 'Endpoint not found';
      if (status >= 500) return 'Server error';

      return 'Request failed';
    }();
    return ApiException(
        message: message, statusCode: status, details: e.response?.data);
  }
}
