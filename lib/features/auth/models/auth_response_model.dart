import '../../../core/utils/parsers.dart';
import 'branch_location_model.dart';
import 'user_model.dart';

class PendingDeviceApprovalException implements Exception {
  PendingDeviceApprovalException({
    required this.userType,
    required this.sessionId,
    required this.approvalCode,
    required this.message,
  });

  final String userType;
  final int sessionId;
  final String approvalCode;
  final String message;

  @override
  String toString() => message;
}

class AuthResponseModel {
  AuthResponseModel({
    required this.success,
    required this.message,
    required this.data,
    required this.token,
    required this.userType,
    required this.profile,
    required this.permissions,
    this.roles = const [],
    this.locations = const [],
    this.businessId,
    this.requiresApproval = false,
    this.sessionId,
    this.approvalCode = '',
    this.approvalStatus = '',
    this.deviceId = '',
  });

  final bool success;
  final String message;
  final Map<String, dynamic> data;
  final String token;
  final String userType; // staff|customer
  final UserModel? profile;
  final List<String> permissions;
  final List<String> roles;
  final List<BranchLocationModel> locations;
  final int? businessId;
  final bool requiresApproval;
  final int? sessionId;
  final String approvalCode;
  final String approvalStatus;
  final String deviceId;

  factory AuthResponseModel.fromJson(
    Map<String, dynamic> json, {
    required String userType,
  }) {
    final success = parseBool(json['success']);
    final message = parseString(json['message']);
    final data = parseMap(json['data']);

    final token =
        parseString(data['token'] ?? data['access_token'] ?? json['token']);

    final profileMap = userType == 'customer'
        ? parseMap(data['customer'])
        : parseMap(data['user']);
    final fallbackUser = parseMap(data['user']);
    final resolved = profileMap.isNotEmpty ? profileMap : fallbackUser;
    final profile = resolved.isEmpty ? null : UserModel.fromJson(resolved);

    final permissions =
        parseList(data['permissions'], (e) => parseString(e));
    final roles = parseList(data['roles'], (e) => parseString(e));
    final locations = parseList(
      data['locations'],
      (e) => BranchLocationModel.fromJson(parseMap(e)),
    );
    final rawBizId = data['business_id'] ?? resolved['business_id'];
    final businessId = rawBizId == null ? null : parseInt(rawBizId);
    final rawSessionId = data['session_id'];
    final sessionId = rawSessionId == null ? null : parseInt(rawSessionId);

    return AuthResponseModel(
      success: success,
      message: message,
      data: data,
      token: token,
      userType: userType,
      profile: profile,
      permissions: permissions,
      roles: roles,
      locations: locations,
      businessId: businessId != null && businessId > 0 ? businessId : null,
      requiresApproval: parseBool(data['requires_approval']),
      sessionId: sessionId != null && sessionId > 0 ? sessionId : null,
      approvalCode: parseString(data['approval_code']),
      approvalStatus: parseString(data['approval_status']),
      deviceId: parseString(data['device_id']),
    );
  }
}
