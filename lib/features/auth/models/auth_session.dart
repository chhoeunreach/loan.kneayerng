import '../../../core/utils/parsers.dart';
import 'branch_location_model.dart';
import 'user_model.dart';

class AuthSession {
  AuthSession({
    required this.token,
    required this.userType,
    required this.user,
    this.permissions = const [],
    this.roles = const [],
    this.locations = const [],
    this.businessId,
    this.selectedLocationId,
  });

  final String token;
  final String userType; // 'staff' | 'customer'
  final UserModel user;
  final List<String> permissions;
  final List<String> roles;
  final List<BranchLocationModel> locations;
  final int? businessId;
  final int? selectedLocationId;

  bool get isStaff => userType == 'staff';
  bool get isCustomer => userType == 'customer';

  bool get isOwnerOrAdmin {
    if (!isStaff) return false;
    if (permissions.contains('loan.view_all_branches') ||
        permissions.contains('superadmin')) {
      return true;
    }
    return roles.any((role) {
      final lower = role.toLowerCase();
      return lower == 'admin' ||
          lower == 'superadmin' ||
          lower.startsWith('admin#');
    });
  }

  bool hasPermission(String permission) {
    if (!isStaff) return false;
    if (isOwnerOrAdmin) return true;
    // Backward compatibility if backend did not populate granular list yet.
    if (permissions.isEmpty) return true;
    return permissions.contains(permission);
  }

  bool hasAnyPermission(List<String> requiredPermissions) {
    if (requiredPermissions.isEmpty) return true;
    return requiredPermissions.any(hasPermission);
  }

  AuthSession copyWith({
    String? token,
    String? userType,
    UserModel? user,
    List<String>? permissions,
    List<String>? roles,
    List<BranchLocationModel>? locations,
    int? businessId,
    int? selectedLocationId,
    bool clearSelectedLocation = false,
  }) {
    return AuthSession(
      token: token ?? this.token,
      userType: userType ?? this.userType,
      user: user ?? this.user,
      permissions: permissions ?? this.permissions,
      roles: roles ?? this.roles,
      locations: locations ?? this.locations,
      businessId: businessId ?? this.businessId,
      selectedLocationId: clearSelectedLocation
          ? null
          : (selectedLocationId ?? this.selectedLocationId),
    );
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'user_type': userType,
        'user': user.toJson(),
        'permissions': permissions,
        'roles': roles,
        'locations': locations.map((e) => e.toJson()).toList(),
        'business_id': businessId,
        'selected_location_id': selectedLocationId,
      };

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        token: parseString(json['token']),
        userType: parseString(json['user_type']),
        user: UserModel.fromJson(parseMap(json['user'])),
        permissions: parseList(json['permissions'], (e) => parseString(e)),
        roles: parseList(json['roles'], (e) => parseString(e)),
        locations: parseList(
          json['locations'],
          (e) => BranchLocationModel.fromJson(parseMap(e)),
        ),
        businessId: json['business_id'] == null
            ? null
            : parseInt(json['business_id']),
        selectedLocationId: json['selected_location_id'] == null
            ? null
            : parseInt(json['selected_location_id']),
      );
}
