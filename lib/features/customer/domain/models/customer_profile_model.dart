import '../../../../core/utils/parsers.dart';

class CustomerProfileModel {
  CustomerProfileModel({
    required this.id,
    required this.customerCode,
    required this.name,
    required this.khmerName,
    required this.phone,
    required this.alternatePhone,
    required this.loginPhone,
    required this.username,
    required this.email,
    required this.gender,
    required this.dob,
    required this.idCardNumber,
    required this.passportNumber,
    required this.address,
    required this.province,
    required this.district,
    required this.commune,
    required this.village,
    required this.workplace,
    required this.monthlyIncome,
    required this.customerType,
    required this.status,
    required this.blacklistStatus,
    required this.canLogin,
    required this.gpsAllowed,
    required this.lastLogin,
    required this.photo,
  });

  final int id;
  final String customerCode;
  final String name;
  final String khmerName;
  final String phone;
  final String alternatePhone;
  final String loginPhone;
  final String username;
  final String email;
  final String gender;
  final String dob;
  final String idCardNumber;
  final String passportNumber;
  final String address;
  final String province;
  final String district;
  final String commune;
  final String village;
  final String workplace;
  final double monthlyIncome;
  final String customerType;
  final String status;
  final String blacklistStatus;
  final bool canLogin;
  final bool gpsAllowed;
  final String lastLogin;
  final String photo;

  factory CustomerProfileModel.fromJson(Map<String, dynamic> json) {
    return CustomerProfileModel(
      id: parseInt(json['id']),
      customerCode: parseString(json['customer_code']),
      name: parseString(json['name']),
      khmerName: parseString(json['khmer_name']),
      phone: parseString(json['phone']),
      alternatePhone: parseString(json['alternate_phone']),
      loginPhone: parseString(json['login_phone']),
      username: parseString(json['username']),
      email: parseString(json['email']),
      gender: parseString(json['gender']),
      dob: parseString(json['dob'] ?? json['date_of_birth']),
      idCardNumber: parseString(json['id_card_number']),
      passportNumber: parseString(json['passport_number']),
      address: parseString(json['address']),
      province: parseString(json['province']),
      district: parseString(json['district']),
      commune: parseString(json['commune']),
      village: parseString(json['village']),
      workplace: parseString(json['workplace']),
      monthlyIncome: parseDouble(json['monthly_income']),
      customerType: parseString(json['customer_type']),
      status: parseString(json['status']),
      blacklistStatus: parseString(json['blacklist_status']),
      canLogin: parseBool(json['can_login']),
      gpsAllowed:
          parseBool(json['gps_tracking_allowed'] ?? json['allow_gps_tracking']),
      lastLogin: parseString(json['last_login'] ?? json['last_login_at']),
      photo: parseString(
          json['photo_url'] ?? json['customer_photo_url'] ?? json['photo']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customer_code': customerCode,
        'name': name,
        'khmer_name': khmerName,
        'phone': phone,
        'alternate_phone': alternatePhone,
        'login_phone': loginPhone,
        'username': username,
        'email': email,
        'gender': gender,
        'dob': dob,
        'id_card_number': idCardNumber,
        'passport_number': passportNumber,
        'address': address,
        'province': province,
        'district': district,
        'commune': commune,
        'village': village,
        'workplace': workplace,
        'monthly_income': monthlyIncome,
        'customer_type': customerType,
        'status': status,
        'blacklist_status': blacklistStatus,
        'can_login': canLogin,
        'gps_tracking_allowed': gpsAllowed,
        'last_login': lastLogin,
        'photo': photo,
      };
}
