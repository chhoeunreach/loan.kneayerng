import '../core/utils/parsers.dart';

class CustomerModel {
  CustomerModel({
    required this.id,
    required this.customerCode,
    required this.name,
    required this.khmerName,
    required this.phone,
    required this.status,
    required this.lateAmount,
    this.idCardNumber = '',
    this.address = '',
    this.verified = false,
  });

  final int id;
  final String customerCode;
  final String name;
  final String khmerName;
  final String phone;
  final String status;
  final double lateAmount;
  final String idCardNumber;
  final String address;
  final bool verified;

  factory CustomerModel.fromJson(Map<String, dynamic> json) {
    final customer = parseMap(json['customer']);
    final khmerName =
        (json['khmer_name'] ?? customer['khmer_name'] ?? '').toString().trim();
    final englishName = (json['english_name'] ?? customer['english_name'] ?? '')
        .toString()
        .trim();
    final name = (json['name'] ??
            json['full_name'] ??
            json['customer_name'] ??
            customer['name'] ??
            customer['full_name'] ??
            customer['customer_name'] ??
            '')
        .toString()
        .trim();
    final customerCode =
        (json['customer_code'] ?? customer['customer_code'] ?? '')
            .toString()
            .trim();
    return CustomerModel(
      id: parseInt(json['id'] ?? json['customer_id'] ?? customer['id']),
      customerCode: customerCode,
      name: name.isNotEmpty
          ? name
          : (khmerName.isNotEmpty
              ? khmerName
              : (englishName.isNotEmpty ? englishName : customerCode)),
      khmerName: khmerName,
      phone: (json['phone'] ??
              json['customer_phone'] ??
              json['mobile'] ??
              json['contact_no'] ??
              json['contact_number'] ??
              customer['phone'] ??
              customer['mobile'] ??
              customer['contact_no'] ??
              customer['contact_number'] ??
              '')
          .toString(),
      status: (json['status'] ?? json['customer_status'] ?? '').toString(),
      lateAmount: parseDouble(json['late_amount'] ??
          json['overdue_amount'] ??
          json['balance_due'] ??
          json['due_amount']),
      idCardNumber: (json['id_card_number'] ??
              json['customer_id_card_number'] ??
              customer['id_card_number'] ??
              '')
          .toString(),
      address: [
        json['address'] ?? customer['address'],
        json['village'] ?? customer['village'],
        json['commune'] ?? customer['commune'],
        json['district'] ?? customer['district'],
        json['province'] ?? customer['province'],
      ]
          .where((part) => part != null && part.toString().trim().isNotEmpty)
          .join(', '),
      verified: parseBool(json['verified'] ??
          json['is_verified'] ??
          json['information_verified'] ??
          customer['verified'] ??
          customer['is_verified']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customer_code': customerCode,
        'name': name,
        'khmer_name': khmerName,
        'phone': phone,
        'status': status,
        'late_amount': lateAmount,
        'id_card_number': idCardNumber,
        'address': address,
        'verified': verified,
      };
}
