import '../../../../core/utils/parsers.dart';

class ChatLocationModel {
  const ChatLocationModel({
    required this.latitude,
    required this.longitude,
    required this.address,
  });

  final double latitude;
  final double longitude;
  final String address;

  factory ChatLocationModel.fromJson(dynamic json) {
    final map = parseMap(json);
    return ChatLocationModel(
      latitude: parseDouble(map['latitude']),
      longitude: parseDouble(map['longitude']),
      address: parseString(map['address']),
    );
  }
}

