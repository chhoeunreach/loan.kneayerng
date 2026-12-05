class StorageKeys {
  static const token = 'auth_token';
  static const userType = 'auth_user_type';
  static const userProfile = 'auth_user_profile_json';
  static const permissions = 'auth_permissions_json';
  static const roles = 'auth_roles_json';
  static const locations = 'auth_locations_json';
  static const businessId = 'auth_business_id';
  static const selectedLocationId = 'auth_selected_location_id';
  static const customBaseUrl = 'settings_custom_base_url';
  static const appLocale = 'settings_app_locale';
  static const deviceId = 'device_unique_id';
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

