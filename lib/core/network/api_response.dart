import '../utils/parsers.dart';

class ApiResponse<T> {
  ApiResponse({
    required this.success,
    required this.message,
    required this.data,
  });

  final bool success;
  final String message;
  final T? data;

  factory ApiResponse.fromJson(
    Map<String, dynamic> json, {
    T Function(Object? json)? dataParser,
  }) {
    return ApiResponse<T>(
      success: parseBool(json['success']),
      message: parseString(json['message']),
      data: dataParser == null ? json['data'] as T? : dataParser(json['data']),
    );
  }
}

class ApiResponseModel<T> {
  final bool success;
  final String message;
  final dynamic data;

  ApiResponseModel({
    required this.success,
    required this.message,
    this.data,
  });

  factory ApiResponseModel.fromJson(Map<String, dynamic> json) {
    return ApiResponseModel(
      success: parseBool(json['success']),
      message: parseString(json['message']),
      data: json['data'],
    );
  }
}
