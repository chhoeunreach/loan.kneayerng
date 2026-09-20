import '../../../core/utils/parsers.dart';
import 'user_model.dart';

class AuthResponseModel {
  AuthResponseModel({
    required this.success,
    required this.message,
    required this.data,
    required this.token,
    required this.userType,
    required this.profile,
    required this.permissions,
  });

  final bool success;
  final String message;
  final Map<String, dynamic> data;
  final String token;
  final String userType; // staff|customer
  final UserModel? profile;
  final List<String> permissions;

  factory AuthResponseModel.fromJson(
    Map<String, dynamic> json, {
    required String userType,
  }) {
    final success = parseBool(json['success']);
    final message = parseString(json['message']);
    final data = parseMap(json['data']);

    final token = parseString(data['token'] ?? data['access_token'] ?? json['token']);

    // Backend variants:
    // - Staff: data.user
    // - Customer: data.customer (or sometimes data.user)
    final profileMap = userType == 'customer' ? parseMap(data['customer']) : parseMap(data['user']);
    final fallbackUser = parseMap(data['user']);
    final resolved = profileMap.isNotEmpty ? profileMap : fallbackUser;
    final profile = resolved.isEmpty ? null : UserModel.fromJson(resolved);

    final permissions = parseList(data['permissions'], (e) => parseString(e));

    return AuthResponseModel(
      success: success,
      message: message,
      data: data,
      token: token,
      userType: userType,
      profile: profile,
      permissions: permissions,
    );
  }
}
