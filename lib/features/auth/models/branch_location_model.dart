import '../../../core/utils/parsers.dart';

class BranchLocationModel {
  const BranchLocationModel({
    required this.id,
    required this.name,
    this.code = '',
  });

  final int id;
  final String name;
  final String code;

  factory BranchLocationModel.fromJson(Map<String, dynamic> json) =>
      BranchLocationModel(
        id: parseInt(json['id']),
        name: parseString(json['name']).trim(),
        code: parseString(json['code'] ?? json['location_id']).trim(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
      };
}
