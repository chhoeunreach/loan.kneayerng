class StorageKeys {
  static const token = 'auth_token';
  static const userType = 'auth_user_type';
  static const userProfile = 'auth_user_profile_json';
  static const permissions = 'auth_permissions_json';
}

enum UserType {
  staff,
  customer;

  static UserType? tryParse(String? value) {
    switch (value) {
      case 'staff':
        return UserType.staff;
      case 'customer':
        return UserType.customer;
      default:
        return null;
    }
  }

  String get value => switch (this) { UserType.staff => 'staff', UserType.customer => 'customer' };
}

