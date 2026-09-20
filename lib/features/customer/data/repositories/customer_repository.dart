import '../../../../core/network/api_response.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/utils/parsers.dart';
import '../../domain/models/customer_dashboard_model.dart';
import '../../domain/models/customer_profile_model.dart';

class CustomerRepository {
  CustomerRepository(this._client);
  final DioClient _client;

  Future<CustomerProfileModel> getProfile() async {
    final res = await _client.get<dynamic>('/customer/profile');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty ? 'Failed to load profile' : apiRes.message;
    }
    return CustomerProfileModel.fromJson(_normalizeProfileMap(apiRes.data));
  }

  Future<CustomerDashboardModel> getDashboard() async {
    final res = await _client.get<dynamic>('/customer/dashboard');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty
          ? 'Failed to load dashboard'
          : apiRes.message;
    }
    return CustomerDashboardModel.fromJson(parseMap(apiRes.data));
  }

  Map<String, dynamic> _normalizeProfileMap(dynamic json) {
    final map = Map<String, dynamic>.from(parseMap(json));
    for (final key in ['photo_url', 'customer_photo_url', 'photo']) {
      final value = parseString(map[key]);
      if (value.isNotEmpty) {
        map[key] = _client.resolvePublicUrl(value);
      }
    }
    return map;
  }
}
