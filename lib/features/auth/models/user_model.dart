import '../../../core/utils/parsers.dart';

class UserModel {
  UserModel({
    required this.id,
    required this.name,
    this.email,
    this.phone,
  });

  final int id;
  final String name;
  final String? email;
  final String? phone;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final name = parseString(json['name']).trim();
    final firstName = parseString(json['first_name']).trim();
    final lastName = parseString(json['last_name']).trim();
    final surname = parseString(json['surname']).trim();
    final fullName = [surname, firstName, lastName]
        .where((part) => part.isNotEmpty)
        .join(' ')
        .trim();
    final username = parseString(json['username']).trim();

    final phone = parseString(
      json['phone'] ??
          json['contact_no'] ??
          json['contact_number'] ??
          json['mobile'],
    ).trim();

    return UserModel(
      id: parseInt(json['id']),
      name: name.isNotEmpty
          ? name
          : fullName.isNotEmpty
              ? fullName
              : username,
      email: json['email'] == null ? null : parseString(json['email']),
      phone: phone.isEmpty ? null : phone,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
      };
}
