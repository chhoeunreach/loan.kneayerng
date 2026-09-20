import '../core/network/api_response.dart';
import '../core/network/dio_client.dart';
import '../core/utils/parsers.dart';
import '../models/customer_model.dart';
import '../models/staff_dashboard_model.dart';

class StaffRepository {
  StaffRepository(this._client);
  final DioClient _client;

  Future<StaffDashboardModel> getDashboard() async {
    final res = await _client.get<dynamic>('/mobile/dashboard');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load dashboard' : api.message;
    }
    return StaffDashboardModel.fromJson(parseMap(api.data));
  }

  Future<List<CustomerModel>> getCustomers() async {
    final res = await _client.get<dynamic>('/mobile/customers');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load customers' : api.message;
    }
    return parseList(api.data, (e) => CustomerModel.fromJson(parseMap(e)));
  }

  Future<CustomerModel> getCustomerDetail(int id) async {
    final res = await _client.get<dynamic>('/mobile/customers/$id');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load customer' : api.message;
    }
    return CustomerModel.fromJson(parseMap(api.data));
  }

  Future<CustomerModel> updateCustomer(
      int id, Map<String, dynamic> payload) async {
    final res =
        await _client.put<dynamic>('/mobile/customers/$id', data: payload);
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to update customer' : api.message;
    }
    return CustomerModel.fromJson(parseMap(api.data));
  }

  Future<CustomerModel> verifyCustomer(int id) async {
    final res = await _client.post<dynamic>('/mobile/customers/$id/verify');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to verify customer' : api.message;
    }
    return CustomerModel.fromJson(parseMap(api.data));
  }

  Future<List<CustomerModel>> getLateCustomers() async {
    final res = await _client.get<dynamic>('/mobile/late-customers');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load late customers' : api.message;
    }
    return parseList(api.data, (e) => CustomerModel.fromJson(parseMap(e)));
  }
}
