import 'dart:io';

import 'package:dio/dio.dart';

import '../../../../core/network/api_response.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/utils/parsers.dart';
import '../../domain/models/loan_model.dart';
import '../../domain/models/payment_submission_model.dart';

class PaymentRepository {
  PaymentRepository(this._client);
  final DioClient _client;

  Future<List<PaymentModel>> getCustomerPayments() async {
    final res = await _client.get<dynamic>('/customer/payments');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty ? 'Failed to load payments' : apiRes.message;
    }
    return parseList(apiRes.data, (e) => PaymentModel.fromJson(parseMap(e)));
  }

  Future<List<PaymentScheduleModel>> getCustomerSchedules() async {
    final res = await _client.get<dynamic>('/customer/schedules');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty ? 'Failed to load schedules' : apiRes.message;
    }
    return parseList(
        apiRes.data, (e) => PaymentScheduleModel.fromJson(parseMap(e)));
  }

  Future<PaymentSubmissionModel> generateKhqr({
    required int loanId,
    int? scheduleId,
    required double amount,
    String currency = 'USD',
  }) async {
    final res = await _client.post<dynamic>(
      '/customer/payments/khqr',
      data: {
        'loan_id': loanId,
        if (scheduleId != null) 'schedule_id': scheduleId,
        'amount': amount,
        'currency': currency,
      },
    );
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty
          ? 'Failed to generate KHQR'
          : apiRes.message;
    }
    return PaymentSubmissionModel.fromJson(parseMap(apiRes.data));
  }

  Future<PaymentSubmissionModel> getKhqrStatus(String referenceNo) async {
    final res =
        await _client.get<dynamic>('/customer/payments/$referenceNo/status');
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty
          ? 'Failed to check KHQR status'
          : apiRes.message;
    }
    return PaymentSubmissionModel.fromJson(parseMap(apiRes.data));
  }

  Future<PaymentSubmissionModel> submitPaymentProof({
    required int loanId,
    int? scheduleId,
    required double amount,
    required File proofFile,
    String currency = 'USD',
    String? bankName,
    String? transactionRef,
    String? note,
  }) async {
    final formData = FormData.fromMap({
      'loan_id': loanId,
      if (scheduleId != null) 'schedule_id': scheduleId,
      'amount': amount,
      'currency': currency,
      if (bankName != null && bankName.trim().isNotEmpty)
        'bank_name': bankName.trim(),
      if (transactionRef != null && transactionRef.trim().isNotEmpty)
        'transaction_ref': transactionRef.trim(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'file': await MultipartFile.fromFile(proofFile.path),
    });

    final res = await _client.post<dynamic>(
      '/customer/payments/proof',
      data: formData,
    );
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty
          ? 'Failed to upload payment proof'
          : apiRes.message;
    }
    return PaymentSubmissionModel.fromJson(parseMap(apiRes.data));
  }

  Future<List<PaymentSubmissionModel>> getStaffPaymentProofs({
    String? status,
    int? locationId,
  }) async {
    final res = await _client.get<dynamic>(
      '/payments/proofs',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (locationId != null && locationId > 0) 'location_id': locationId,
      },
    );
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty
          ? 'Failed to load payment proofs'
          : apiRes.message;
    }
    return parseList(
      apiRes.data,
      (e) => PaymentSubmissionModel.fromJson(
        _normalizeSubmission(parseMap(e)),
      ),
    );
  }

  Future<PaymentSubmissionModel> reviewPaymentProof({
    required int submissionId,
    required String decision, // 'approve' | 'reject'
    String? reviewNote,
  }) async {
    final res = await _client.post<dynamic>(
      '/payments/proofs/$submissionId/review',
      data: {
        'decision': decision,
        if (reviewNote != null && reviewNote.trim().isNotEmpty)
          'review_note': reviewNote.trim(),
      },
    );
    final apiRes = ApiResponseModel.fromJson(parseMap(res.data));
    if (!apiRes.success) {
      throw apiRes.message.isEmpty
          ? 'Failed to review payment proof'
          : apiRes.message;
    }
    return PaymentSubmissionModel.fromJson(
      _normalizeSubmission(parseMap(apiRes.data)),
    );
  }

  Map<String, dynamic> _normalizeSubmission(Map<String, dynamic> map) {
    final url = parseString(map['proof_file_url']);
    if (url.isNotEmpty) {
      map['proof_file_url'] = _client.resolvePublicUrl(url);
    }
    return map;
  }
}
