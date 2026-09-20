import 'package:dio/dio.dart';

import 'api_exception.dart';
import '../utils/parsers.dart';

String extractApiMessage(Object error) {
  if (error is ApiException) {
    final details = error.details;
    final status = error.statusCode;

    // Validation: {errors:{field:[msg]}} or {errors:{field:msg}}
    if (status == 422 && details is Map<String, dynamic>) {
      final errors =
          parseMap(details['errors'] ?? details['error'] ?? details['data']);
      if (errors.isNotEmpty) {
        for (final entry in errors.entries) {
          final v = entry.value;
          if (v is List && v.isNotEmpty) return parseString(v.first);
          final s = parseString(v);
          if (s.isNotEmpty) return s;
        }
      }
      if (error.message.isNotEmpty) return error.message;
      return 'Validation error';
    }

    if (status == 401) {
      return error.message.isNotEmpty
          ? error.message
          : 'Incorrect username or password';
    }
    if (status == 403) {
      return error.message.isNotEmpty
          ? error.message
          : 'Your account is inactive or login is disabled';
    }
    if (status != null && status >= 500) {
      return 'Server error. Please try again.';
    }

    final msg = error.message.trim();
    if (msg.isNotEmpty) {
      // Normalize the DioClient messages to user-friendly ones.
      final lower = msg.toLowerCase();
      if (lower.contains('timeout')) {
        return 'Request timeout. Check that the backend server is running and your phone is on the same Wi-Fi.';
      }
      if (lower.contains('connection error') ||
          lower.contains('network error')) {
        return 'Cannot connect to server. Check the server URL, Wi-Fi, and that Laravel is running.';
      }
      return msg;
    }
    return 'Something went wrong';
  }

  if (error is DioException) {
    final type = error.type;
    if (type == DioExceptionType.connectionTimeout ||
        type == DioExceptionType.receiveTimeout ||
        type == DioExceptionType.sendTimeout) {
      return 'Request timeout. Please try again.';
    }
    if (type == DioExceptionType.connectionError) {
      final errorText = '${error.message} ${error.error}'.toLowerCase();
      if (errorText.contains('xmlhttprequest')) {
        return 'Browser blocked the request. Check server CORS for this web URL, or test on Android/iOS.';
      }
      return 'Cannot connect to server. Check the server URL, Wi-Fi, and that Laravel is running.';
    }
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final msg = parseString(data['message'] ?? data['error']);
      if (msg.isNotEmpty) return msg;
      final errors = parseMap(data['errors']);
      if (errors.isNotEmpty) {
        for (final entry in errors.entries) {
          final v = entry.value;
          if (v is List && v.isNotEmpty) return parseString(v.first);
          final s = parseString(v);
          if (s.isNotEmpty) return s;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 404) return 'API endpoint not found. Check the server URL.';
    if (status != null && status >= 500) {
      return 'Backend server error. Check Laravel logs.';
    }
    return 'Network error. Check the server URL and try again.';
  }

  final msg = error.toString();
  if (msg.toLowerCase().contains('xmlhttprequest')) {
    return 'Browser blocked the request. Check server CORS for this web URL, or test on Android/iOS.';
  }
  if (msg.trim().isEmpty) return 'Something went wrong';
  return msg;
}
