import '../../../../core/network/api_response.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/utils/parsers.dart';
import '../../domain/models/loan_model.dart';

class LoanRepository {
  LoanRepository(this._client);
  final DioClient _client;

  Future<List<LoanModel>> getCustomerLoans() async {
    final res = await _client.get<dynamic>('/customer/loans');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty ? 'Failed to load loans' : apiRes.message;
    }
    return parseList(
        apiRes.data, (e) => LoanModel.fromJson(_normalizeLoanMap(e)));
  }

  Future<LoanModel> getLoanDetail(int id) async {
    final res = await _client.get<dynamic>('/customer/loans/$id');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty
          ? 'Failed to load loan detail'
          : apiRes.message;
    }
    return LoanModel.fromJson(_normalizeLoanMap(apiRes.data));
  }

  Map<String, dynamic> _normalizeLoanMap(dynamic json) {
    final map = Map<String, dynamic>.from(parseMap(json));
    final summary = parseMap(map['loan_summary']);
    if (summary.isNotEmpty) {
      map['loan_summary'] = _normalizeLoanMap(summary);
    }

    _normalizeUrlKeys(map, [
      'customer_photo_url',
      'customer_profile_url',
      'profile_photo_url',
      'photo_url',
    ]);

    final customer = parseMap(map['customer']);
    if (customer.isNotEmpty) {
      final customerMap = Map<String, dynamic>.from(customer);
      _normalizeUrlKeys(customerMap,
          ['photo_url', 'profile_photo_url', 'photo', 'image_url']);
      map['customer'] = customerMap;
    }

    final files =
        parseList(map['files'], (e) => Map<String, dynamic>.from(parseMap(e)));
    if (files.isNotEmpty) {
      map['files'] = files.map((file) {
        _normalizeUrlKeys(file, ['url', 'full_url', 'file_url', 'path_url']);
        return file;
      }).toList();
    }

    return map;
  }

  void _normalizeUrlKeys(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = parseString(map[key]);
      if (value.isNotEmpty) {
        map[key] = _client.resolvePublicUrl(value);
      }
    }
  }
}
