import '../../../../core/utils/parsers.dart';

class LoanModel {
  LoanModel({
    required this.id,
    required this.loanNumber,
    required this.status,
    required this.loanDate,
    required this.principalAmount,
    required this.totalPayable,
    required this.paidAmount,
    required this.balanceAmount,
    required this.overdueAmount,
    required this.currency,
    required this.nextDueDate,
    this.customerId = 0,
    this.customerName = '',
    this.customerPhone = '',
    this.interestRate = 0,
    this.interestType = 'flat',
    this.durationMonths = 12,
    this.paymentFrequency = 'monthly',
    this.firstDueDate = '',
    this.downPayment = 0,
    this.penaltyType = 'fixed',
    this.penaltyAmount = 0,
    this.note = '',
    this.businessLocationId = 0,
    this.assignedCollectorId = 0,
    this.scheduleTotal = 0,
    this.schedulePaidTotal = 0,
    this.scheduleUnpaidTotal = 0,
    this.payoffAmount = 0,
    this.customerKhmerName = '',
    this.customerIdCardNumber = '',
    this.customerAddress = '',
    this.customerPhotoUrl = '',
    this.files = const [],
    this.items = const [],
    this.schedules = const [],
    this.payments = const [],
    this.printAssets = const LoanPrintAssetsModel(),
    this.sourceInvoiceNo = '',
    this.locationName = '',
    this.createdByName = '',
    this.coBorrowerName = '',
    this.coBorrowerPhone = '',
  });

  final int id;
  final String loanNumber;
  final String status;
  final String loanDate;
  final double principalAmount;
  final double totalPayable;
  final double paidAmount;
  final double balanceAmount;
  final double overdueAmount;
  final String currency;
  final String nextDueDate;
  final int customerId;
  final String customerName;
  final String customerPhone;
  final double interestRate;
  final String interestType;
  final int durationMonths;
  final String paymentFrequency;
  final String firstDueDate;
  final double downPayment;
  final String penaltyType;
  final double penaltyAmount;
  final String note;
  final int businessLocationId;
  final int assignedCollectorId;
  final int scheduleTotal;
  final int schedulePaidTotal;
  final int scheduleUnpaidTotal;
  final double payoffAmount;
  final String customerKhmerName;
  final String customerIdCardNumber;
  final String customerAddress;
  final String customerPhotoUrl;
  final List<LoanFileModel> files;
  final List<LoanItemModel> items;
  final List<PaymentScheduleModel> schedules;
  final List<PaymentModel> payments;
  final LoanPrintAssetsModel printAssets;
  final String sourceInvoiceNo;
  final String locationName;
  final String createdByName;
  final String coBorrowerName;
  final String coBorrowerPhone;

  LoanModel copyWith({String? customerPhotoUrl}) => LoanModel(
        id: id,
        loanNumber: loanNumber,
        status: status,
        loanDate: loanDate,
        principalAmount: principalAmount,
        totalPayable: totalPayable,
        paidAmount: paidAmount,
        balanceAmount: balanceAmount,
        overdueAmount: overdueAmount,
        currency: currency,
        nextDueDate: nextDueDate,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        interestRate: interestRate,
        interestType: interestType,
        durationMonths: durationMonths,
        paymentFrequency: paymentFrequency,
        firstDueDate: firstDueDate,
        downPayment: downPayment,
        penaltyType: penaltyType,
        penaltyAmount: penaltyAmount,
        note: note,
        businessLocationId: businessLocationId,
        assignedCollectorId: assignedCollectorId,
        scheduleTotal: scheduleTotal,
        schedulePaidTotal: schedulePaidTotal,
        scheduleUnpaidTotal: scheduleUnpaidTotal,
        payoffAmount: payoffAmount,
        customerKhmerName: customerKhmerName,
        customerIdCardNumber: customerIdCardNumber,
        customerAddress: customerAddress,
        customerPhotoUrl: customerPhotoUrl ?? this.customerPhotoUrl,
        files: files,
        items: items,
        schedules: schedules,
        payments: payments,
        printAssets: printAssets,
        sourceInvoiceNo: sourceInvoiceNo,
        locationName: locationName,
        createdByName: createdByName,
        coBorrowerName: coBorrowerName,
        coBorrowerPhone: coBorrowerPhone,
      );

  factory LoanModel.fromJson(Map<String, dynamic> json) {
    final summary = parseMap(json['loan_summary']);
    final source = <String, dynamic>{...summary};
    for (final entry in json.entries) {
      final val = entry.value;
      if (val == null) continue;
      if (val is String && val.trim().isEmpty) continue;
      if (val is List && val.isEmpty && source[entry.key] is List) continue;
      if (val is Map && val.isEmpty && source[entry.key] is Map) continue;
      source[entry.key] = val;
    }
    final currency = parseString(source['currency']);
    final productName = parseString(source['product_name']);
    final imeiOrSerial = parseString(source['imei_or_serial']);
    final items =
        parseList(source['items'], (e) => LoanItemModel.fromJson(parseMap(e)));
    final customer = parseMap(source['customer']);
    final customerProfile = parseMap(source['customer_profile']);
    final customerName = parseString(source['customer_name'] ??
            customer['name'] ??
            customer['english_name'] ??
            customer['full_name'])
        .trim();
    final customerPhone = parseString(source['customer_phone'] ??
            customer['phone'] ??
            customer['mobile'] ??
            customer['contact_no'] ??
            customer['contact_number'])
        .trim();
    final files =
        parseList(source['files'], (e) => LoanFileModel.fromJson(parseMap(e)));
    String fileUrlFor(String category) {
      final target = category.trim().toLowerCase();
      for (final file in files) {
        if (file.category.trim().toLowerCase() == target &&
            file.url.trim().isNotEmpty) {
          return file.url.trim();
        }
      }
      return '';
    }

    return LoanModel(
      id: parseInt(source['id']),
      loanNumber: parseString(source['loan_number']),
      status: parseString(source['status'] ??
          source['loan_status'] ??
          source['loan_status_label']),
      loanDate: parseString(source['loan_date'] ?? source['created_at']),
      principalAmount:
          parseDouble(source['principal_amount'] ?? source['product_price']),
      totalPayable:
          parseDouble(source['total_payable'] ?? source['total_loan_amount']),
      paidAmount:
          parseDouble(source['paid_amount'] ?? source['total_paid_amount']),
      balanceAmount:
          parseDouble(source['balance_amount'] ?? source['remaining_balance']),
      overdueAmount:
          parseDouble(source['overdue_amount'] ?? source['late_amount']),
      currency: currency.isEmpty ? 'USD' : currency,
      nextDueDate: parseString(source['next_due_date']),
      customerId: parseInt(source['customer_id'] ?? customer['id']),
      customerName: customerName,
      customerPhone: customerPhone,
      interestRate: parseDouble(source['interest_rate']),
      interestType: parseString(source['interest_type']).isEmpty
          ? 'flat'
          : parseString(source['interest_type']),
      durationMonths: parseInt(source['duration_months']) <= 0
          ? parseInt(source['installment_count'])
          : parseInt(source['duration_months']),
      paymentFrequency: parseString(source['payment_frequency']).isEmpty
          ? 'monthly'
          : parseString(source['payment_frequency']),
      firstDueDate: parseString(source['first_due_date']),
      downPayment: parseDouble(source['down_payment']),
      penaltyType: parseString(source['penalty_type']).isEmpty
          ? 'fixed'
          : parseString(source['penalty_type']),
      penaltyAmount: parseDouble(source['penalty_amount']),
      note: parseString(source['note']),
      businessLocationId: parseInt(source['business_location_id']),
      assignedCollectorId: parseInt(source['assigned_collector_id']),
      scheduleTotal: parseInt(source['schedule_total']),
      schedulePaidTotal: parseInt(source['schedule_paid_total']),
      scheduleUnpaidTotal: parseInt(source['schedule_unpaid_total']),
      payoffAmount: parseDouble(source['payoff_amount']),
      customerKhmerName:
          parseString(source['customer_khmer_name'] ?? customer['khmer_name']),
      customerIdCardNumber: parseString(
          source['customer_id_card_number'] ?? customer['id_card_number']),
      customerAddress: [
        parseString(customer['address']),
        parseString(customer['village']),
        parseString(customer['commune']),
        parseString(customer['district']),
        parseString(customer['province']),
      ].where((e) => e.isNotEmpty).join(', '),
      customerPhotoUrl: _firstNonEmpty([
        fileUrlFor('customer_photo'),
        fileUrlFor('profile_photo'),
        parseString(source['customer_photo_url']),
        parseString(source['customer_photo']),
        parseString(source['customer_profile_url']),
        parseString(source['profile_photo_url']),
        parseString(source['photo_url']),
        parseString(source['avatar_url']),
        parseString(customerProfile['customer_photo_url']),
        parseString(customerProfile['photo_url']),
        parseString(customerProfile['avatar_url']),
        parseString(customerProfile['photo']),
        parseString(customer['photo_url']),
        parseString(customer['profile_photo_url']),
        parseString(customer['customer_photo_url']),
        parseString(customer['customer_photo']),
        parseString(customer['avatar_url']),
        parseString(customer['photo']),
        parseString(customer['image_url']),
      ]),
      files: files,
      items: items.isNotEmpty || productName.isEmpty
          ? items
          : [
              LoanItemModel(
                productName: productName,
                sku: '',
                imei: imeiOrSerial,
                serialNumber: imeiOrSerial,
                unitPrice: parseDouble(source['product_price']),
              ),
            ],
      schedules: parseList(source['schedules'],
          (e) => PaymentScheduleModel.fromJson(parseMap(e))),
      payments: parseList(
          source['payments'], (e) => PaymentModel.fromJson(parseMap(e))),
      printAssets: LoanPrintAssetsModel.fromJson(
        parseMap(source['print_assets']),
      ),
      sourceInvoiceNo: parseString(source['source_invoice_no']),
      locationName: parseString(source['location_name']),
      createdByName: parseString(source['created_by_name']),
      coBorrowerName: parseString(customer['co_borrower'] ??
          customer['spouse_name'] ??
          customer['family_contact_name']),
      coBorrowerPhone: parseString(customer['co_borrower_phone'] ??
          customer['spouse_phone'] ??
          customer['family_contact_phone']),
    );
  }
}

class LoanPrintAssetsModel {
  const LoanPrintAssetsModel({
    this.businessName = 'KNEAYERNG LOAN',
    this.telegramNumber = '0717221349',
    this.transferNumber = '070923681',
    this.logoDataUri = '',
    this.paymentQrDataUri = '',
    this.telegramQrDataUri = '',
  });

  final String businessName;
  final String telegramNumber;
  final String transferNumber;
  final String logoDataUri;
  final String paymentQrDataUri;
  final String telegramQrDataUri;

  factory LoanPrintAssetsModel.fromJson(Map<String, dynamic> json) {
    return LoanPrintAssetsModel(
      businessName: parseString(json['business_name']).isEmpty
          ? 'KNEAYERNG LOAN'
          : parseString(json['business_name']),
      telegramNumber: parseString(json['telegram_number']).isEmpty
          ? '0717221349'
          : parseString(json['telegram_number']),
      transferNumber: parseString(json['transfer_number']).isEmpty
          ? '070923681'
          : parseString(json['transfer_number']),
      logoDataUri: parseString(json['logo_data_uri']),
      paymentQrDataUri: parseString(json['payment_qr_data_uri']),
      telegramQrDataUri: parseString(json['telegram_qr_data_uri']),
    );
  }
}

class LoanFileModel {
  LoanFileModel({
    required this.id,
    required this.category,
    required this.originalName,
    required this.mimeType,
    required this.url,
  });

  final int id;
  final String category;
  final String originalName;
  final String mimeType;
  final String url;

  bool get isImage {
    final lowerMime = mimeType.trim().toLowerCase();
    if (lowerMime.startsWith('image/')) return true;
    final lowerUrl = url.trim().toLowerCase();
    if (lowerUrl.startsWith('data:image/')) return true;
    final check =
        '${lowerUrl.split('?').first} ${originalName.trim().toLowerCase()}';
    return check.endsWith('.jpg') ||
        check.endsWith('.jpeg') ||
        check.endsWith('.png') ||
        check.endsWith('.webp') ||
        check.endsWith('.gif') ||
        check.endsWith('.bmp') ||
        check.endsWith('.heic') ||
        check.contains('.jpg ') ||
        check.contains('.jpeg ') ||
        check.contains('.png ') ||
        check.contains('.webp ') ||
        check.contains('.gif ');
  }

  factory LoanFileModel.fromJson(Map<String, dynamic> json) {
    return LoanFileModel(
      id: parseInt(json['id']),
      category: parseString(json['category'] ?? json['type']),
      originalName: parseString(
          json['original_name'] ?? json['name'] ?? json['file_name']),
      mimeType: parseString(json['mime_type'] ?? json['mime'] ?? json['type']),
      url: parseString(json['url'] ??
          json['full_url'] ??
          json['file_url'] ??
          json['path_url'] ??
          json['path']),
    );
  }
}

class LoanItemModel {
  LoanItemModel({
    required this.productName,
    required this.sku,
    required this.imei,
    required this.serialNumber,
    required this.unitPrice,
    this.color = '',
    this.storage = '',
    this.qty = 1,
    this.lineTotal = 0,
    this.photoUrl = '',
  });

  final String productName;
  final String sku;
  final String imei;
  final String serialNumber;
  final double unitPrice;
  final String color;
  final String storage;
  final int qty;
  final double lineTotal;
  final String photoUrl;

  factory LoanItemModel.fromJson(Map<String, dynamic> json) {
    return LoanItemModel(
      productName:
          parseString(json['product_name_snapshot'] ?? json['product_name']),
      sku: parseString(json['sku_snapshot'] ?? json['sku']),
      imei: parseString(json['imei_snapshot'] ?? json['imei']),
      serialNumber:
          parseString(json['serial_number_snapshot'] ?? json['serial_number']),
      unitPrice: parseDouble(
          json['unit_price'] ?? json['unit_price_inc_tax'] ?? json['price']),
      lineTotal: parseDouble(
          json['line_total'] ?? json['subtotal'] ?? json['total_price']),
      color: parseString(json['color_snapshot'] ?? json['color']),
      storage: parseString(json['storage_snapshot'] ?? json['storage']),
      qty: parseInt(json['qty']) <= 0 ? 1 : parseInt(json['qty']),
      photoUrl: _firstNonEmpty([
        parseString(json['photo_url']),
        parseString(json['image_url']),
        parseString(json['product_image_url']),
        parseString(json['product_photo_url']),
        parseString(json['image']),
      ]),
    );
  }
}

String _firstNonEmpty(List<String> candidates) {
  for (final item in candidates) {
    final trimmed = item.trim();
    final lower = trimmed.toLowerCase();
    if (trimmed.isEmpty ||
        lower == 'null' ||
        lower == 'none' ||
        lower == 'undefined' ||
        lower == 'n/a') {
      continue;
    }
    return trimmed;
  }
  return '';
}

class PaymentScheduleModel {
  PaymentScheduleModel({
    required this.id,
    required this.scheduleNo,
    required this.dueDate,
    required this.amount,
    required this.paidAmount,
    required this.balance,
    required this.status,
    this.principalAmount = 0,
    this.interestAmount = 0,
  });

  final int id;
  final String scheduleNo;
  final String dueDate;
  final double amount;
  final double paidAmount;
  final double balance;
  final String status;
  final double principalAmount;
  final double interestAmount;

  factory PaymentScheduleModel.fromJson(Map<String, dynamic> json) {
    return PaymentScheduleModel(
      id: parseInt(json['id']),
      scheduleNo: parseString(json['schedule_no'] ?? json['installment_no']),
      dueDate: parseString(json['due_date']),
      amount: parseDouble(
          json['amount'] ?? json['amount_due'] ?? json['schedule_amount']),
      paidAmount: parseDouble(json['paid_amount'] ?? json['amount_paid']),
      balance: parseDouble(
          json['balance'] ?? json['amount_balance'] ?? json['balance_amount']),
      status: parseString(json['status']),
      principalAmount: parseDouble(json['principal_amount'] ??
          json['principal_due'] ??
          json['installment_value']),
      interestAmount: parseDouble(json['interest_amount'] ??
          json['interest_due'] ??
          json['benefit_value']),
    );
  }
}

class PaymentModel {
  PaymentModel({
    required this.id,
    required this.receiptNumber,
    required this.paymentDate,
    required this.amount,
    required this.method,
    required this.referenceNumber,
    this.loanId = 0,
    this.scheduleId = 0,
    this.paymentType = 'monthly',
    this.status = '',
    this.note = '',
  });

  final int id;
  final String receiptNumber;
  final String paymentDate;
  final double amount;
  final String method;
  final String referenceNumber;
  final int loanId;
  final int scheduleId;
  final String paymentType;
  final String status;
  final String note;

  bool get isDeposit {
    final type = paymentType.toLowerCase().replaceAll('_', '');
    return type == 'loan' ||
        type == 'initial' ||
        type == 'downpayment' ||
        type == 'deposit';
  }

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    return PaymentModel(
      id: parseInt(json['id']),
      loanId: parseInt(json['loan_id']),
      scheduleId: parseInt(json['schedule_id']),
      paymentType: parseString(json['payment_type']).isEmpty
          ? 'monthly'
          : parseString(json['payment_type']),
      receiptNumber: parseString(json['receipt_number'] ??
          json['receipt_no'] ??
          json['payment_no'] ??
          json['reference_no'] ??
          json['payment_ref_no']),
      paymentDate: parseString(
          json['paid_date'] ?? json['payment_date'] ?? json['paid_at']),
      amount: parseDouble(json['amount'] ??
          json['total_paid_base'] ??
          json['paid_amount'] ??
          json['_print_amount']),
      method: parseString(json['payment_method_snapshot'] ??
          json['payment_method'] ??
          json['method'] ??
          json['channel']),
      referenceNumber:
          parseString(json['reference_number'] ?? json['reference_no']),
      status: parseString(json['status']),
      note: parseString(json['note']),
    );
  }
}
