import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/parsers.dart';
import '../domain/models/location_request_model.dart';

class LocationRequestRepository {
  LocationRequestRepository(this._client);

  final DioClient _client;

  // Staff endpoints
  Future<LocationRequestModel> createStaffRequest({
    required int customerId,
    int? locationId,
    int? loanId,
    int? threadId,
    String mode = 'live',
    int durationMinutes = 15,
    String? reason,
  }) async {
    final res = await _client.post<dynamic>(
      '/location-requests',
      data: {
        'customer_id': customerId,
        if (locationId != null && locationId > 0) 'location_id': locationId,
        if (loanId != null && loanId > 0) 'loan_id': loanId,
        if (threadId != null && threadId > 0) 'thread_id': threadId,
        'mode': mode,
        'duration_minutes': durationMinutes,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to create location request'
          : api.message;
    }
    return LocationRequestModel.fromJson(parseMap(api.data));
  }

  Future<LocationRequestModel> getStaffRequestDetail(int requestId) async {
    final res = await _client.get<dynamic>('/location-requests/$requestId');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to load location request'
          : api.message;
    }
    return LocationRequestModel.fromJson(parseMap(api.data));
  }

  Future<List<LocationRequestModel>> getCustomerLocationHistory(
      int customerId) async {
    final res = await _client
        .get<dynamic>('/customers/$customerId/location-requests');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to load location history'
          : api.message;
    }
    return parseList(
      api.data,
      (e) => LocationRequestModel.fromJson(parseMap(e)),
    );
  }

  Future<LocationRequestModel> stopAsStaff(int requestId) async {
    final res =
        await _client.post<dynamic>('/location-requests/$requestId/stop');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to stop tracking' : api.message;
    }
    return LocationRequestModel.fromJson(parseMap(api.data));
  }

  // Customer endpoints
  Future<List<LocationRequestModel>> getCustomerPendingRequests() async {
    final res =
        await _client.get<dynamic>('/customer/location-requests/pending');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to load location requests'
          : api.message;
    }
    return parseList(
      api.data,
      (e) => LocationRequestModel.fromJson(parseMap(e)),
    );
  }

  Future<LocationRequestModel> respondAsCustomer({
    required int requestId,
    required String decision, // 'approve' | 'reject'
    double? latitude,
    double? longitude,
    double? accuracy,
  }) async {
    final res = await _client.post<dynamic>(
      '/customer/location-requests/$requestId/respond',
      data: {
        'decision': decision,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (accuracy != null) 'accuracy': accuracy,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to respond to location request'
          : api.message;
    }
    return LocationRequestModel.fromJson(parseMap(api.data));
  }

  Future<void> pingLocation({
    required int requestId,
    required double latitude,
    required double longitude,
    double? accuracy,
  }) async {
    await _client.post<dynamic>(
      '/customer/location-requests/$requestId/ping',
      data: {
        'latitude': latitude,
        'longitude': longitude,
        if (accuracy != null) 'accuracy': accuracy,
      },
    );
  }

  Future<LocationRequestModel> stopAsCustomer(int requestId) async {
    final res = await _client
        .post<dynamic>('/customer/location-requests/$requestId/stop');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to stop location sharing'
          : api.message;
    }
    return LocationRequestModel.fromJson(parseMap(api.data));
  }
}
