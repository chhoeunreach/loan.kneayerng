import '../../../../core/utils/parsers.dart';

class LocationPointModel {
  const LocationPointModel({
    required this.id,
    required this.latitude,
    required this.longitude,
    this.accuracy,
    required this.recordedAt,
  });

  final int id;
  final double latitude;
  final double longitude;
  final double? accuracy;
  final String recordedAt;

  factory LocationPointModel.fromJson(Map<String, dynamic> json) =>
      LocationPointModel(
        id: parseInt(json['id']),
        latitude: parseDouble(json['latitude']),
        longitude: parseDouble(json['longitude']),
        accuracy:
            json['accuracy'] == null ? null : parseDouble(json['accuracy']),
        recordedAt: parseString(json['recorded_at']),
      );
}

class LocationRequestModel {
  const LocationRequestModel({
    required this.id,
    required this.customerId,
    required this.requestedByStaffId,
    this.locationId,
    this.loanId,
    this.threadId,
    required this.mode,
    required this.durationMinutes,
    required this.reason,
    required this.status,
    required this.expiresAt,
    this.points = const [],
  });

  final int id;
  final int customerId;
  final int requestedByStaffId;
  final int? locationId;
  final int? loanId;
  final int? threadId;
  final String mode; // once | live
  final int durationMinutes;
  final String reason;
  final String status; // pending | approved | rejected | expired | stopped
  final String expiresAt;
  final List<LocationPointModel> points;

  bool get isPending => status == 'pending';
  bool get isLiveActive => status == 'approved' && mode == 'live';

  LocationPointModel? get latestPoint =>
      points.isEmpty ? null : points.first;

  factory LocationRequestModel.fromJson(Map<String, dynamic> json) =>
      LocationRequestModel(
        id: parseInt(json['id']),
        customerId: parseInt(json['customer_id']),
        requestedByStaffId: parseInt(json['requested_by_staff_id']),
        locationId:
            json['location_id'] == null ? null : parseInt(json['location_id']),
        loanId: json['loan_id'] == null ? null : parseInt(json['loan_id']),
        threadId:
            json['thread_id'] == null ? null : parseInt(json['thread_id']),
        mode: parseString(json['mode']).isEmpty
            ? 'once'
            : parseString(json['mode']),
        durationMinutes: parseInt(json['duration_minutes']) <= 0
            ? 15
            : parseInt(json['duration_minutes']),
        reason: parseString(json['reason']),
        status: parseString(json['status']),
        expiresAt: parseString(json['expires_at']),
        points: parseList(
          json['points'],
          (e) => LocationPointModel.fromJson(parseMap(e)),
        ),
      );
}
