import '../../../../core/utils/parsers.dart';

class PaymentSubmissionModel {
  const PaymentSubmissionModel({
    required this.id,
    required this.loanId,
    required this.scheduleId,
    required this.customerId,
    required this.locationId,
    required this.referenceNo,
    required this.paymentMethod,
    required this.amount,
    required this.currency,
    required this.qrString,
    required this.proofFileUrl,
    required this.bankName,
    required this.transactionRef,
    required this.note,
    required this.status,
    required this.expiresAt,
    required this.reviewNote,
    required this.createdAt,
  });

  final int id;
  final int loanId;
  final int? scheduleId;
  final int customerId;
  final int? locationId;
  final String referenceNo;
  final String paymentMethod;
  final double amount;
  final String currency;
  final String qrString;
  final String proofFileUrl;
  final String bankName;
  final String transactionRef;
  final String note;
  final String status;
  final String expiresAt;
  final String reviewNote;
  final String createdAt;

  bool get isPaid => status == 'paid' || status == 'approved';

  factory PaymentSubmissionModel.fromJson(Map<String, dynamic> json) =>
      PaymentSubmissionModel(
        id: parseInt(json['id']),
        loanId: parseInt(json['loan_id']),
        scheduleId:
            json['schedule_id'] == null ? null : parseInt(json['schedule_id']),
        customerId: parseInt(json['customer_id']),
        locationId:
            json['location_id'] == null ? null : parseInt(json['location_id']),
        referenceNo: parseString(json['reference_no']),
        paymentMethod: parseString(json['payment_method']),
        amount: parseDouble(json['amount']),
        currency: parseString(json['currency']).isEmpty
            ? 'USD'
            : parseString(json['currency']),
        qrString: parseString(json['qr_string']),
        proofFileUrl: parseString(json['proof_file_url']),
        bankName: parseString(json['bank_name']),
        transactionRef: parseString(json['transaction_ref']),
        note: parseString(json['note']),
        status: parseString(json['status']),
        expiresAt: parseString(json['expires_at']),
        reviewNote: parseString(json['review_note']),
        createdAt: parseString(json['created_at']),
      );
}
