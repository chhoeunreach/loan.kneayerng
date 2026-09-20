import 'user_model.dart';

class AuthSession {
  AuthSession({
    required this.token,
    required this.userType,
    required this.user,
    this.permissions = const [],
  });

  final String token;
  final String userType; // 'staff' | 'customer'
  final UserModel user;
  final List<String> permissions;

  Map<String, dynamic> toJson() => {
        'token': token,
        'user_type': userType,
        'user': user.toJson(),
        'permissions': permissions,
      };

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        token: (json['token'] ?? '').toString(),
        userType: (json['user_type'] ?? '').toString(),
        user: UserModel.fromJson((json['user'] as Map?)?.cast<String, dynamic>() ?? const {}),
        permissions: (json['permissions'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
}

