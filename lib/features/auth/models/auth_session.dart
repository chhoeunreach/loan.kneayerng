import 'user_model.dart';
import '../../../core/utils/parsers.dart';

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
        token: parseString(json['token']),
        userType: parseString(json['user_type']),
        user: UserModel.fromJson(parseMap(json['user'])),
        permissions: parseList(json['permissions'], (e) => parseString(e)),
      );
}
