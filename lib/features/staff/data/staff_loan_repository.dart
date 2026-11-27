import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/cache/loan_photo_cache.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/parsers.dart';
import '../../customer/domain/models/loan_model.dart';

class StaffLoanRepository {
  StaffLoanRepository(this._client);

  final DioClient _client;
  final Map<int, Future<LoanModel>> _inFlightDetails = {};

  Future<List<LoanModel>> getLoans({
    String? search,
    String? status,
    bool collectionDue = false,
    int? locationId,
  }) async {
    final res = await _client.get<dynamic>(
      '/mobile/loans',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (status != null && status.trim().isNotEmpty && status != 'All')
          'status': status.trim(),
        if (collectionDue) 'collection_due': 1,
        if (locationId != null && locationId > 0) 'location_id': locationId,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load loans' : api.message;
    }
    final loans =
        parseList(api.data, (e) => LoanModel.fromJson(_normalizeLoanMap(e)));
    return loans.map(_hydrateAndCachePhoto).toList();
  }

  Future<LoanModel> getLoanDetail(int id) {
    final existing = _inFlightDetails[id];
    if (existing != null) return existing;

    final future = _fetchLoanDetail(id).whenComplete(() {
      _inFlightDetails.remove(id);
    });
    _inFlightDetails[id] = future;
    return future;
  }

  Future<LoanModel> _fetchLoanDetail(int id) async {
    final res = await _client.get<dynamic>('/mobile/loans/$id');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load loan detail' : api.message;
    }
    final loan = LoanModel.fromJson(_normalizeLoanMap(api.data));
    return _hydrateAndCachePhoto(loan);
  }

  LoanModel _hydrateAndCachePhoto(LoanModel loan) {
    final current = loan.customerPhotoUrl.trim();
    if (current.isNotEmpty) {
      LoanPhotoCache.store(
        loanId: loan.id,
        customerId: loan.customerId,
        url: current,
      );
      return loan;
    }
    final cached = LoanPhotoCache.lookup(
      loanId: loan.id,
      customerId: loan.customerId,
    );
    if (cached != null && cached.isNotEmpty) {
      return loan.copyWith(customerPhotoUrl: _client.resolvePublicUrl(cached));
    }
    return loan;
  }

  /// Resolves missing profile photos concurrently in chunks with deduplication.
  Future<Map<int, LoanModel>> fetchMissingPhotosBatch(
    List<LoanModel> loans, {
    int concurrency = 8,
  }) async {
    final missing = loans
        .where((loan) => loan.customerPhotoUrl.trim().isEmpty)
        .toList();
    if (missing.isEmpty) return const {};

    final resolved = <int, LoanModel>{};
    for (var i = 0; i < missing.length; i += concurrency) {
      final batch = missing.skip(i).take(concurrency).toList();
      final details = await Future.wait(batch.map((loan) async {
        try {
          return await getLoanDetail(loan.id);
        } catch (_) {
          return null;
        }
      }));
      for (final d in details) {
        if (d != null && d.customerPhotoUrl.trim().isNotEmpty) {
          resolved[d.id] = d;
        }
      }
    }
    return resolved;
  }

  Future<Uint8List> downloadLoanPrintPdf(int id) async {
    final res = await _client.get<List<int>>(
      '/mobile/loans/$id/print',
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = res.data;
    if (bytes == null || bytes.isEmpty) {
      throw 'Failed to download loan print PDF';
    }
    return Uint8List.fromList(bytes);
  }

  Future<LoanFormOptions> getFormOptions() async {
    final res = await _client.get<dynamic>('/mobile/loan-form-options');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load form options' : api.message;
    }
    return LoanFormOptions.fromJson(parseMap(api.data));
  }

  Future<List<LoanCustomerSearchResult>> searchCustomers(String query) async {
    if (query.trim().length < 2) {
      return const [];
    }
    final res = await _client.get<dynamic>(
      '/mobile/loan-customers/search',
      queryParameters: {'q': query.trim()},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to search customers' : api.message;
    }
    return parseList(
        api.data, (e) => LoanCustomerSearchResult.fromJson(parseMap(e)));
  }

  Future<List<AddressOption>> getAddressOptions(
    String level, {
    String? provinceCode,
    String? districtCode,
    String? communeCode,
    bool allowSync = true,
  }) async {
    final res = await _client.get<dynamic>(
      '/mobile/address/$level',
      queryParameters: {
        if (provinceCode != null) 'province_code': provinceCode,
        if (districtCode != null) 'district_code': districtCode,
        if (communeCode != null) 'commune_code': communeCode,
      },
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to load address options'
          : api.message;
    }
    final data = parseMap(api.data);
    if (allowSync && level == 'provinces' && parseBool(data['needs_sync'])) {
      await syncAddressOptions();
      return getAddressOptions(level, allowSync: false);
    }
    return parseList(data['items'], (e) => AddressOption.fromJson(parseMap(e)));
  }

  Future<void> syncAddressOptions() async {
    var page = 1;
    while (true) {
      final res = await _client.get<dynamic>(
        '/mobile/address-sync',
        queryParameters: {'page': page},
      );
      final api = ApiResponseModel.fromJson(parseMap(res.data));
      if (!api.success) {
        throw api.message.isEmpty
            ? 'Failed to sync address options'
            : api.message;
      }
      final sync = parseMap(parseMap(api.data)['sync']);
      final nextPage = parseInt(sync['next_page']);
      if (parseBool(sync['done']) || nextPage == 0) return;
      page = nextPage;
    }
  }

  Future<IdCardOcrResult> scanIdCard(String dataUri) async {
    final res = await _client.post<dynamic>(
      '/mobile/id-card/scan',
      data: {'id_card_image': dataUri},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to scan ID card' : api.message;
    }
    return IdCardOcrResult.fromJson(parseMap(api.data));
  }

  Future<ProductPhotoOcrResult> scanProductPhoto(String dataUri) async {
    final res = await _client.post<dynamic>(
      '/mobile/product-photo/scan',
      data: {'product_image': dataUri},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to scan product photo' : api.message;
    }
    return ProductPhotoOcrResult.fromJson(parseMap(api.data));
  }

  Future<List<LoanSchedulePreview>> previewSchedule(
      Map<String, dynamic> payload) async {
    final res = await _client.post<dynamic>('/mobile/loans/preview-schedule',
        data: payload);
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to preview schedule' : api.message;
    }
    return parseList(
        api.data, (e) => LoanSchedulePreview.fromJson(parseMap(e)));
  }

  Future<LoanModel> createLoan(Map<String, dynamic> payload) async {
    final res = await _client.post<dynamic>('/mobile/loans', data: payload);
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to create loan' : api.message;
    }
    final data = parseMap(api.data);
    return LoanModel.fromJson(_normalizeLoanMap(data['loan']));
  }

  Future<LoanModel> updateLoan(int id, Map<String, dynamic> payload) async {
    final res = await _client.put<dynamic>('/mobile/loans/$id', data: payload);
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to update loan' : api.message;
    }
    final data = parseMap(api.data);
    return LoanModel.fromJson(_normalizeLoanMap(data['loan']));
  }

  Future<void> deleteLoan(int id) async {
    final res = await _client.delete<dynamic>('/mobile/loans/$id');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to delete loan' : api.message;
    }
  }

  Future<void> receivePayment(Map<String, dynamic> payload) async {
    final res = await _client.post<dynamic>(
      '/mobile/payments',
      data: payload,
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to receive payment' : api.message;
    }
  }

  Future<void> createCollectionVisit(Map<String, dynamic> payload) async {
    final res = await _client.post<dynamic>(
      '/mobile/collection-visits',
      data: payload,
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to save collection visit'
          : api.message;
    }
  }

  Future<LoanPaymentRelatedData> getLoanPayments(int loanId) async {
    final res = await _client.get<dynamic>('/mobile/loans/$loanId/payments');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to load payments' : api.message;
    }
    return LoanPaymentRelatedData.fromJson(parseMap(api.data));
  }

  Future<PaymentModel> updatePayment(
      int paymentId, Map<String, dynamic> payload) async {
    final res = await _client.put<dynamic>('/mobile/payments/$paymentId',
        data: payload);
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to update payment' : api.message;
    }
    return PaymentModel.fromJson(parseMap(api.data));
  }

  Future<void> deletePayment(int paymentId) async {
    final res = await _client.delete<dynamic>('/mobile/payments/$paymentId');
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty ? 'Failed to delete payment' : api.message;
    }
  }

  Future<TelegramConnectResult> createTelegramConnectLink(int loanId) async {
    final res = await _client.post<dynamic>(
      '/mobile/loans/$loanId/telegram/connect-link',
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to create Telegram connect link'
          : api.message;
    }
    return TelegramConnectResult.fromJson(parseMap(api.data));
  }

  Future<void> sendTelegramMessage(int loanId, String message) async {
    final res = await _client.post<dynamic>(
      '/mobile/loans/$loanId/telegram/message',
      data: {'message': message},
    );
    final api = ApiResponseModel.fromJson(parseMap(res.data));
    if (!api.success) {
      throw api.message.isEmpty
          ? 'Failed to send Telegram message'
          : api.message;
    }
  }

  Map<String, dynamic> _normalizeLoanMap(dynamic json) {
    final map = Map<String, dynamic>.from(parseMap(json));
    final summary = parseMap(map['loan_summary']);
    if (summary.isNotEmpty) {
      map['loan_summary'] = _normalizeLoanMap(summary);
    }

    _normalizeUrlKeys(map, [
      'customer_photo_url',
      'customer_photo',
      'customer_profile_url',
      'profile_photo_url',
      'photo_url',
      'avatar_url',
      'product_photo_url',
      'image_url',
    ]);

    final customerProfile = parseMap(map['customer_profile']);
    if (customerProfile.isNotEmpty) {
      final profileMap = Map<String, dynamic>.from(customerProfile);
      _normalizeUrlKeys(profileMap, [
        'photo_url',
        'profile_photo_url',
        'customer_photo_url',
        'customer_photo',
        'avatar_url',
        'photo',
        'image_url',
      ]);
      map['customer_profile'] = profileMap;
    }

    final customer = parseMap(map['customer']);
    if (customer.isNotEmpty) {
      final customerMap = Map<String, dynamic>.from(customer);
      _normalizeUrlKeys(customerMap, [
        'photo_url',
        'profile_photo_url',
        'customer_photo_url',
        'customer_photo',
        'avatar_url',
        'photo',
        'image_url',
      ]);
      map['customer'] = customerMap;
    }

    final items =
        parseList(map['items'], (e) => Map<String, dynamic>.from(parseMap(e)));
    if (items.isNotEmpty) {
      map['items'] = items.map((item) {
        _normalizeUrlKeys(item, [
          'photo_url',
          'image_url',
          'product_image_url',
          'product_photo_url',
          'image',
        ]);
        return item;
      }).toList();
    }

    final files =
        parseList(map['files'], (e) => Map<String, dynamic>.from(parseMap(e)));
    if (files.isNotEmpty) {
      map['files'] = files.map((file) {
        _normalizeUrlKeys(
            file, ['url', 'full_url', 'file_url', 'path_url', 'path']);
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

class TelegramConnectResult {
  TelegramConnectResult({
    required this.connected,
    required this.link,
    required this.expiresAt,
    required this.telegramUsername,
  });

  final bool connected;
  final String link;
  final String expiresAt;
  final String telegramUsername;

  factory TelegramConnectResult.fromJson(Map<String, dynamic> json) =>
      TelegramConnectResult(
        connected: parseBool(json['connected']),
        link: parseString(json['link']),
        expiresAt: parseString(json['expires_at']),
        telegramUsername: parseString(json['telegram_username']),
      );
}

class LoanPaymentRelatedData {
  LoanPaymentRelatedData({
    required this.payments,
    required this.depositPayments,
    required this.collectionPayments,
  });

  final List<PaymentModel> payments;
  final List<PaymentModel> depositPayments;
  final List<PaymentModel> collectionPayments;

  factory LoanPaymentRelatedData.fromJson(Map<String, dynamic> json) {
    final payments =
        parseList(json['payments'], (e) => PaymentModel.fromJson(parseMap(e)));
    final depositPayments = parseList(
      json['deposit_payments'],
      (e) => PaymentModel.fromJson(parseMap(e)),
    );
    final collectionPayments = parseList(
      json['collection_payments'],
      (e) => PaymentModel.fromJson(parseMap(e)),
    );
    return LoanPaymentRelatedData(
      payments: payments,
      depositPayments: depositPayments.isNotEmpty
          ? depositPayments
          : payments.where((payment) => payment.isDeposit).toList(),
      collectionPayments: collectionPayments.isNotEmpty
          ? collectionPayments
          : payments.where((payment) => !payment.isDeposit).toList(),
    );
  }
}

class LoanFormOptions {
  LoanFormOptions({
    required this.defaults,
    required this.locations,
    required this.collectors,
  });

  final Map<String, dynamic> defaults;
  final List<LoanOption> locations;
  final List<LoanOption> collectors;

  factory LoanFormOptions.fromJson(Map<String, dynamic> json) =>
      LoanFormOptions(
        defaults: parseMap(json['defaults']),
        locations: parseList(json['locations'], (e) {
          final map = parseMap(e);
          return LoanOption(
              id: parseInt(map['id']), name: parseString(map['name']));
        }),
        collectors: parseList(json['collectors'], (e) {
          final map = parseMap(e);
          return LoanOption(
              id: parseInt(map['id']),
              name: parseString(map['name'] ?? map['username']));
        }),
      );
}

class LoanOption {
  LoanOption({required this.id, required this.name});

  final int id;
  final String name;
}

class AddressOption {
  AddressOption({
    required this.code,
    required this.name,
  });

  final String code;
  final String name;

  factory AddressOption.fromJson(Map<String, dynamic> json) {
    final code = parseString(json['code'] ??
        json['province_code'] ??
        json['district_code'] ??
        json['commune_code'] ??
        json['village_code']);
    final kh = parseString(json['name_kh'] ??
        json['kh'] ??
        json['khmer_name'] ??
        json['province_kh'] ??
        json['district_kh'] ??
        json['commune_kh'] ??
        json['village_kh']);
    final en = parseString(json['name_en'] ??
        json['en'] ??
        json['name'] ??
        json['label'] ??
        json['province_en'] ??
        json['district_en'] ??
        json['commune_en'] ??
        json['village_en']);
    final label = parseString(json['label']);
    return AddressOption(
      code: code,
      name: label.isNotEmpty ? label : (kh.isNotEmpty ? kh : en),
    );
  }
}

class IdCardOcrResult {
  IdCardOcrResult({
    required this.rawText,
    required this.fields,
  });

  final String rawText;
  final IdCardOcrFields fields;

  factory IdCardOcrResult.fromJson(Map<String, dynamic> json) =>
      IdCardOcrResult(
        rawText: parseString(json['raw_text']),
        fields: IdCardOcrFields.fromJson(parseMap(json['fields'])),
      );
}

class IdCardOcrFields {
  IdCardOcrFields({
    required this.idCardNumber,
    required this.khmerName,
    required this.englishName,
    required this.address,
  });

  final String idCardNumber;
  final String khmerName;
  final String englishName;
  final String address;

  Map<String, dynamic> toJson() => {
        if (idCardNumber.isNotEmpty) 'id_card_number': idCardNumber,
        if (khmerName.isNotEmpty) 'khmer_name': khmerName,
        if (englishName.isNotEmpty) 'english_name': englishName,
        if (address.isNotEmpty) 'address': address,
      };

  factory IdCardOcrFields.fromJson(Map<String, dynamic> json) =>
      IdCardOcrFields(
        idCardNumber: parseString(json['id_card_number']),
        khmerName: parseString(json['khmer_name']),
        englishName: parseString(json['english_name']),
        address: parseString(json['address']),
      );
}

class ProductPhotoOcrResult {
  ProductPhotoOcrResult({
    required this.rawText,
    required this.fields,
  });

  final String rawText;
  final ProductPhotoOcrFields fields;

  factory ProductPhotoOcrResult.fromJson(Map<String, dynamic> json) =>
      ProductPhotoOcrResult(
        rawText: parseString(json['raw_text']),
        fields: ProductPhotoOcrFields.fromJson(parseMap(json['fields'])),
      );
}

class ProductPhotoOcrFields {
  ProductPhotoOcrFields({
    required this.productName,
    required this.imei,
    required this.serialNumber,
    required this.color,
    required this.storage,
  });

  final String productName;
  final String imei;
  final String serialNumber;
  final String color;
  final String storage;

  bool get hasAny =>
      productName.isNotEmpty ||
      imei.isNotEmpty ||
      serialNumber.isNotEmpty ||
      color.isNotEmpty ||
      storage.isNotEmpty;

  factory ProductPhotoOcrFields.fromJson(Map<String, dynamic> json) =>
      ProductPhotoOcrFields(
        productName: parseString(json['product_name']),
        imei: parseString(json['imei']),
        serialNumber: parseString(json['serial_number']),
        color: parseString(json['color']),
        storage: parseString(json['storage']),
      );
}

class LoanCustomerSearchResult {
  LoanCustomerSearchResult({
    required this.id,
    required this.name,
    required this.phone,
    required this.address,
    required this.idCardNumber,
  });

  final int id;
  final String name;
  final String phone;
  final String address;
  final String idCardNumber;

  factory LoanCustomerSearchResult.fromJson(Map<String, dynamic> json) =>
      LoanCustomerSearchResult(
        id: parseInt(json['id']),
        name: parseString(json['khmer_name']).isNotEmpty
            ? parseString(json['khmer_name'])
            : parseString(json['name']),
        phone: parseString(json['phone']),
        address: parseString(json['address']),
        idCardNumber: parseString(json['id_card_number']),
      );
}

class LoanSchedulePreview {
  LoanSchedulePreview({
    required this.scheduleNo,
    required this.dueDate,
    required this.principal,
    required this.interest,
    required this.total,
    required this.balance,
  });

  final int scheduleNo;
  final String dueDate;
  final double principal;
  final double interest;
  final double total;
  final double balance;

  factory LoanSchedulePreview.fromJson(Map<String, dynamic> json) =>
      LoanSchedulePreview(
        scheduleNo: parseInt(json['schedule_no']),
        dueDate: parseString(json['due_date']),
        principal: parseDouble(json['principal']),
        interest: parseDouble(json['interest']),
        total: parseDouble(json['total']),
        balance: parseDouble(json['balance']),
      );
}
