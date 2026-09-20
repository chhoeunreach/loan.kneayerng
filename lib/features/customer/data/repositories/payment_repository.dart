import '../../../../core/network/api_response.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/utils/parsers.dart';
import '../../domain/models/loan_model.dart';

class PaymentRepository {
  PaymentRepository(this._client);
  final DioClient _client;

  Future<List<PaymentModel>> getCustomerPayments() async {
    final res = await _client.get<dynamic>('/customer/payments');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) throw apiRes.message.isEmpty ? 'Failed to load payments' : apiRes.message;
    return parseList(apiRes.data, (e) => PaymentModel.fromJson(parseMap(e)));
  }

  Future<List<PaymentScheduleModel>> getCustomerSchedules() async {
    final res = await _client.get<dynamic>('/customer/schedules');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) throw apiRes.message.isEmpty ? 'Failed to load schedules' : apiRes.message;
    return parseList(apiRes.data, (e) => PaymentScheduleModel.fromJson(parseMap(e)));
  }
}
