import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/parsers.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../features/customer/domain/models/loan_model.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../data/staff_loan_repository.dart';

class StaffLoanCreateScreen extends StatefulWidget {
  const StaffLoanCreateScreen({super.key, this.loanId});

  final int? loanId;

  @override
  State<StaffLoanCreateScreen> createState() => _StaffLoanCreateScreenState();
}

class _StaffLoanCreateScreenState extends State<StaffLoanCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _customerKhmerNameController = TextEditingController();
  final _customerEnglishNameController = TextEditingController();
  final _customerPhoneController = TextEditingController();
  final _alternatePhoneController = TextEditingController();
  final _customerAddressController = TextEditingController();
  final _idCardController = TextEditingController();
  final _customerGroupController = TextEditingController(text: 'រំលស់');
  final _productNameController = TextEditingController();
  final _imeiController = TextEditingController();
  final _serialNumberController = TextEditingController();
  final _productColorController = TextEditingController();
  final _productStorageController = TextEditingController();
  final _productSkuController = TextEditingController();
  final _productQtyController = TextEditingController(text: '1');
  final _principalController = TextEditingController();
  final _downPaymentController = TextEditingController(text: '0');
  final _paymentReferenceController = TextEditingController();
  final _interestRateController = TextEditingController(text: '4');
  final _durationController = TextEditingController(text: '12');
  final _loanDateController = TextEditingController();
  final _firstDueDateController = TextEditingController();
  final _penaltyAmountController = TextEditingController(text: '0');
  final _noteController = TextEditingController();
  final _documentNoteController = TextEditingController();
  final _documentLinkController = TextEditingController();

  LoanFormOptions? _options;
  List<LoanSchedulePreview> _schedule = const [];
  List<PaymentScheduleModel> _editSchedules = const [];
  LoanPaymentRelatedData? _paymentData;
  List<AddressOption> _provinces = const [];
  List<AddressOption> _districts = const [];
  List<AddressOption> _communes = const [];
  List<AddressOption> _villages = const [];
  final List<_DocumentAttachment> _documents = [];
  final List<String> _documentLinks = [];
  final List<LoanFileModel> _existingFiles = [];
  final List<_DepositPaymentLine> _depositPayments = [];
  final Set<int> _removedExistingFileIds = {};
  _DocumentAttachment? _profilePhoto;
  _DocumentAttachment? _idCardPhoto;
  _DocumentAttachment? _productPhoto;
  LoanFileModel? _profilePhotoFile;
  LoanFileModel? _idCardPhotoFile;
  String? _profilePhotoUrl;
  String? _idCardPhotoUrl;
  String _idCardOcrRawText = '';
  String _productOcrRawText = '';
  IdCardOcrFields? _idCardOcrFields;
  String? _idCardOcrStatus;
  String? _productOcrStatus;
  int? _locationId;
  int? _collectorId;
  int _step = 0;
  AddressOption? _province;
  AddressOption? _district;
  AddressOption? _commune;
  AddressOption? _village;
  String _currency = 'USD';
  String _interestType = 'flat';
  String _frequency = 'monthly';
  String _penaltyType = 'fixed';
  String _action = 'create_approve';
  bool _loading = true;
  bool _previewing = false;
  bool _saving = false;
  bool _scanningIdCard = false;
  bool _scanningProductPhoto = false;
  bool _loadingPayments = false;
  bool _depositEnabled = true;
  bool _showAlternatePhone = false;
  String? _error;
  String? _paymentError;
  bool get _isEdit => (widget.loanId ?? 0) > 0;

  static const _steps = ['Invoice', 'Customer', 'Products', 'Review'];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _loanDateController.text = _dateOnly(now);
    _firstDueDateController.text =
        _dateOnly(DateTime(now.year, now.month + 1, now.day));
    _depositPayments.add(
      _DepositPaymentLine(
        amountController: _downPaymentController,
        referenceController: _paymentReferenceController,
        dateText: _loanDateController.text,
        ownsAmountAndReferenceControllers: false,
      ),
    );
    for (final c in [
      _principalController,
      _productQtyController,
      _downPaymentController,
    ]) {
      c.addListener(_refreshMoneyTotals);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOptions());
  }

  @override
  void dispose() {
    for (final c in [
      _customerKhmerNameController,
      _customerEnglishNameController,
      _customerPhoneController,
      _alternatePhoneController,
      _customerAddressController,
      _idCardController,
      _customerGroupController,
      _productNameController,
      _imeiController,
      _serialNumberController,
      _productColorController,
      _productStorageController,
      _productSkuController,
      _productQtyController,
      _principalController,
      _downPaymentController,
      _paymentReferenceController,
      _interestRateController,
      _durationController,
      _loanDateController,
      _firstDueDateController,
      _penaltyAmountController,
      _noteController,
      _documentNoteController,
      _documentLinkController,
    ]) {
      c.dispose();
    }
    for (final line in _depositPayments) {
      line.dispose();
    }
    super.dispose();
  }

  void _refreshMoneyTotals() {
    if (mounted) setState(() {});
  }

  double get _depositTotal {
    if (!_depositEnabled) return 0;
    return _depositPayments.fold<double>(
      0,
      (total, line) => total + parseDouble(line.amountController.text),
    );
  }

  void _addDepositPaymentLine() {
    final line = _DepositPaymentLine(dateText: _loanDateController.text);
    line.amountController.addListener(_refreshMoneyTotals);
    setState(() => _depositPayments.add(line));
  }

  void _removeDepositPaymentLine(int index) {
    if (_depositPayments.length == 1) return;
    final line = _depositPayments.removeAt(index);
    line.amountController.removeListener(_refreshMoneyTotals);
    line.dispose();
    setState(() {});
  }

  Future<void> _loadOptions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final options =
          await context.read<StaffLoanRepository>().getFormOptions();
      if (!mounted) return;
      final defaults = options.defaults;
      setState(() {
        _options = options;
        final defaultLocationId = parseInt(defaults['business_location_id']);
        final hasDefaultLocation = options.locations
            .any((location) => location.id == defaultLocationId);
        _locationId = hasDefaultLocation
            ? defaultLocationId
            : (options.locations.isNotEmpty
                ? options.locations.first.id
                : null);
        _collectorId = parseInt(defaults['assigned_collector_id']);
        if (_collectorId == 0) _collectorId = null;
        _currency = parseString(defaults['currency']).isEmpty
            ? 'USD'
            : parseString(defaults['currency']);
        _interestType = parseString(defaults['interest_type']).isEmpty
            ? 'flat'
            : parseString(defaults['interest_type']);
        _frequency = parseString(defaults['payment_frequency']).isEmpty
            ? 'monthly'
            : parseString(defaults['payment_frequency']);
        _durationController.text =
            parseString(defaults['duration_months']).isEmpty
                ? '12'
                : parseString(defaults['duration_months']);
        _interestRateController.text =
            parseString(defaults['interest_rate']).isEmpty ||
                    parseDouble(defaults['interest_rate']) <= 0
                ? '4'
                : parseString(defaults['interest_rate']);
      });
      if (_isEdit) {
        await _loadLoanForEdit(widget.loanId!);
      }
      _loadProvinces();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadLoanForEdit(int loanId) async {
    final loan =
        await context.read<StaffLoanRepository>().getLoanDetail(loanId);
    final item = loan.items.isNotEmpty ? loan.items.first : null;
    LoanFileModel? fileByCategory(String category) {
      for (final file in loan.files) {
        if (file.category == category) {
          return file;
        }
      }
      return null;
    }

    final profileFile = fileByCategory('customer_photo');
    final idCardFile = fileByCategory('id_front');

    setState(() {
      _existingFiles
        ..clear()
        ..addAll(loan.files);
      _removedExistingFileIds.clear();
      _customerKhmerNameController.text = loan.customerKhmerName;
      _customerEnglishNameController.text = loan.customerName;
      _customerPhoneController.text = loan.customerPhone;
      _customerAddressController.text = loan.customerAddress;
      _idCardController.text = loan.customerIdCardNumber;
      _profilePhotoFile = profileFile;
      _idCardPhotoFile = idCardFile;
      _profilePhotoUrl = profileFile?.url;
      _idCardPhotoUrl = idCardFile?.url;
      _loanDateController.text = loan.loanDate;
      _principalController.text = _numberText(loan.principalAmount);
      _downPaymentController.text = _numberText(loan.downPayment);
      if (_depositPayments.isNotEmpty) {
        _depositPayments.first.paidDateController.text =
            loan.loanDate.isEmpty ? _loanDateController.text : loan.loanDate;
      }
      _interestRateController.text =
          loan.interestRate <= 0 ? '4' : _numberText(loan.interestRate);
      _interestType = loan.interestType;
      _durationController.text =
          loan.durationMonths <= 0 ? '12' : loan.durationMonths.toString();
      _frequency = loan.paymentFrequency;
      if (loan.firstDueDate.isNotEmpty) {
        _firstDueDateController.text = loan.firstDueDate;
      }
      _currency = loan.currency;
      _penaltyType = loan.penaltyType.isEmpty ? 'fixed' : loan.penaltyType;
      _penaltyAmountController.text = _numberText(loan.penaltyAmount);
      _noteController.text = loan.note;
      if (loan.businessLocationId > 0) _locationId = loan.businessLocationId;
      if (loan.assignedCollectorId > 0) {
        _collectorId = loan.assignedCollectorId;
      }
      if (item != null) {
        _productNameController.text = item.productName;
        _imeiController.text = item.imei;
        _serialNumberController.text = item.serialNumber;
        _productColorController.text = item.color;
        _productStorageController.text = item.storage;
        _productSkuController.text = item.sku;
        _productQtyController.text = item.qty.toString();
        if (item.unitPrice > 0) {
          _principalController.text = _numberText(item.unitPrice);
        }
      }
      _paymentData = LoanPaymentRelatedData(
        payments: loan.payments,
        depositPayments:
            loan.payments.where((payment) => payment.isDeposit).toList(),
        collectionPayments:
            loan.payments.where((payment) => !payment.isDeposit).toList(),
      );
      _editSchedules = loan.schedules;
    });
    await _loadRelatedPayments(showError: false);
  }

  Future<void> _loadRelatedPayments({bool showError = true}) async {
    if (!_isEdit) return;
    setState(() {
      _loadingPayments = true;
      _paymentError = null;
    });
    try {
      final data = await context
          .read<StaffLoanRepository>()
          .getLoanPayments(widget.loanId!);
      if (!mounted) return;
      setState(() => _paymentData = data);
    } catch (e) {
      if (!mounted) return;
      final message = extractApiMessage(e);
      setState(() => _paymentError = message);
      if (showError) AppSnackBar.showError(context, message);
    } finally {
      if (mounted) setState(() => _loadingPayments = false);
    }
  }

  Future<void> _editRelatedPayment(PaymentModel payment) async {
    final result = await showDialog<_PaymentEditResult>(
      context: context,
      builder: (context) => _PaymentEditDialog(
        payment: payment,
        schedules: _editSchedules,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await context.read<StaffLoanRepository>().updatePayment(
        payment.id,
        {
          'amount': result.amount,
          'paid_date': result.paidDate,
          'method': result.method,
          'reference_number': result.referenceNumber,
          'schedule_id': result.scheduleId <= 0 ? null : result.scheduleId,
          'status': result.status,
          'note': result.note,
        },
      );
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Payment updated');
      await _loadRelatedPayments(showError: false);
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _deleteRelatedPayment(PaymentModel payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete payment?'),
        content: Text(
          'Delete ${payment.receiptNumber.isEmpty ? 'payment #${payment.id}' : payment.receiptNumber}? This will update loan totals.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<StaffLoanRepository>().deletePayment(payment.id);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Payment deleted');
      await _loadRelatedPayments(showError: false);
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  String _numberText(num value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }

  Future<void> _loadProvinces() async {
    try {
      final items = await context
          .read<StaffLoanRepository>()
          .getAddressOptions('provinces');
      if (!mounted) return;
      setState(() => _provinces = items);
    } catch (_) {
      // Address sync may not be ready; leave selects empty.
    }
  }

  Future<void> _selectProvince(AddressOption? value) async {
    setState(() {
      _province = value;
      _district = null;
      _commune = null;
      _village = null;
      _districts = const [];
      _communes = const [];
      _villages = const [];
    });
    if (value == null) return;
    final items = await context
        .read<StaffLoanRepository>()
        .getAddressOptions('districts', provinceCode: value.code);
    if (!mounted) return;
    setState(() => _districts = items);
  }

  Future<void> _selectDistrict(AddressOption? value) async {
    setState(() {
      _district = value;
      _commune = null;
      _village = null;
      _communes = const [];
      _villages = const [];
    });
    if (value == null) return;
    final items = await context
        .read<StaffLoanRepository>()
        .getAddressOptions('communes', districtCode: value.code);
    if (!mounted) return;
    setState(() => _communes = items);
  }

  Future<void> _selectCommune(AddressOption? value) async {
    setState(() {
      _commune = value;
      _village = null;
      _villages = const [];
    });
    if (value == null) return;
    final items = await context
        .read<StaffLoanRepository>()
        .getAddressOptions('villages', communeCode: value.code);
    if (!mounted) return;
    setState(() => _villages = items);
  }

  bool _validateCurrentStep() {
    final message = switch (_step) {
      0 => _loanDateController.text.trim().isEmpty ||
              _firstDueDateController.text.trim().isEmpty
          ? 'Invoice dates are required'
          : null,
      1 => _customerDisplayName().isEmpty
          ? 'Khmer name or English name is required'
          : null,
      2 => _productNameController.text.trim().isEmpty
          ? 'Product name is required'
          : (parseDouble(_principalController.text) <= 0
              ? 'Principal is required'
              : null),
      _ => null,
    };
    if (message != null) {
      AppSnackBar.showError(context, message);
      return false;
    }
    return true;
  }

  void _nextStep() {
    if (!_validateCurrentStep()) return;
    setState(() => _step = (_step + 1).clamp(0, _steps.length - 1));
    if (_step == 3 && _schedule.isEmpty) {
      _previewSchedule(showErrors: false);
    }
  }

  void _previousStep() {
    setState(() => _step = (_step - 1).clamp(0, _steps.length - 1));
  }

  bool _isDocumentFile(LoanFileModel file) {
    final category = file.category.toLowerCase();
    return category == 'document' ||
        category == 'document_note' ||
        category == 'document_link' ||
        category.contains('document');
  }

  List<LoanFileModel> get _existingDocumentFiles =>
      _existingFiles.where(_isDocumentFile).toList();

  Future<void> _openExistingFile(LoanFileModel file) async {
    final url = file.url.trim();
    if (url.isEmpty) {
      AppSnackBar.showError(context, 'File URL is missing');
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null) {
      AppSnackBar.showError(context, 'Invalid file URL');
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      AppSnackBar.showError(context, 'Unable to open file');
    }
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final initial = DateTime.tryParse(controller.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      controller.text = _dateOnly(picked);
    }
  }

  Future<void> _pickProfilePhoto(ImageSource source) async {
    final picked =
        await ImagePicker().pickImage(source: source, imageQuality: 95);
    if (picked == null) return;
    final attachment = await _preparePhotoAttachment(
      picked,
      label: 'Profile Photo',
      aspectRatio: 1,
      quality: 76,
    );
    if (attachment == null) return;
    if (!mounted) return;
    setState(() {
      if (_profilePhotoFile != null && _profilePhotoFile!.id > 0) {
        _removedExistingFileIds.add(_profilePhotoFile!.id);
      }
      _profilePhoto = attachment;
      _profilePhotoUrl = null;
      _profilePhotoFile = null;
    });
  }

  Future<void> _pickIdCardPhoto(ImageSource source) async {
    final picked =
        await ImagePicker().pickImage(source: source, imageQuality: 95);
    if (picked == null) return;
    final attachment = await _preparePhotoAttachment(
      picked,
      label: 'ID Card Photo',
      aspectRatio: 16 / 10,
      quality: 82,
    );
    if (attachment == null) return;
    if (!mounted) return;
    setState(() {
      if (_idCardPhotoFile != null && _idCardPhotoFile!.id > 0) {
        _removedExistingFileIds.add(_idCardPhotoFile!.id);
      }
      _idCardPhoto = attachment;
      _idCardPhotoUrl = null;
      _idCardPhotoFile = null;
      _idCardOcrStatus = 'Extracting ID card text...';
      _idCardOcrRawText = '';
      _idCardOcrFields = null;
    });
    await _scanIdCard(attachment);
  }

  Future<void> _chooseProfilePhoto() async {
    final source = await _showUploadSourceSheet(
      title: 'Profile Photo',
      includeFile: false,
    );
    if (source == null) return;
    await _pickProfilePhoto(source);
  }

  Future<void> _chooseIdCardPhoto() async {
    final source = await _showUploadSourceSheet(
      title: 'ID Card Photo',
      includeFile: false,
    );
    if (source == null) return;
    await _pickIdCardPhoto(source);
  }

  Future<void> _chooseProductPhoto() async {
    final source = await _showUploadSourceSheet(
      title: 'Product Photo',
      includeFile: false,
    );
    if (source == null) return;
    final picked =
        await ImagePicker().pickImage(source: source, imageQuality: 95);
    if (picked == null) return;
    final attachment = await _preparePhotoAttachment(
      picked,
      label: 'Product Photo',
      aspectRatio: null,
      quality: 80,
    );
    if (attachment == null || !mounted) return;
    setState(() {
      _productPhoto = attachment;
      _productOcrRawText = '';
      _productOcrStatus = 'Extracting product text...';
    });
    await _scanProductPhoto(attachment);
  }

  Future<ImageSource?> _showUploadSourceSheet({
    required String title,
    bool includeFile = false,
  }) {
    return showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(includeFile ? 'Upload Image' : 'Upload Photo'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  Future<_DocumentAttachment?> _preparePhotoAttachment(
    XFile picked, {
    required String label,
    required double? aspectRatio,
    required int quality,
  }) async {
    final originalBytes = await picked.readAsBytes();
    if (!mounted) return null;
    final croppedBytes = await showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ImageCropDialog(
        image: originalBytes,
        title: 'Crop $label',
        aspectRatio: aspectRatio,
      ),
    );
    if (croppedBytes == null) return null;
    final compressed = await FlutterImageCompress.compressWithList(
      croppedBytes,
      quality: quality,
      minWidth: label == 'ID Card Photo' ? 1400 : 900,
      minHeight: label == 'ID Card Photo' ? 880 : 900,
      format: CompressFormat.jpeg,
    );
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/loan_${label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await file.writeAsBytes(compressed, flush: true);
    return _DocumentAttachment.fromBytes(
      compressed,
      path: file.path,
      label: label,
      mimeType: 'image/jpeg',
    );
  }

  Future<void> _scanIdCard(_DocumentAttachment attachment) async {
    setState(() => _scanningIdCard = true);
    try {
      final result = await context
          .read<StaffLoanRepository>()
          .scanIdCard(attachment.dataUri);
      if (!mounted) return;
      final fields = result.fields;
      setState(() {
        _idCardOcrRawText = result.rawText;
        _idCardOcrFields = fields;
        if (fields.idCardNumber.isNotEmpty &&
            _idCardController.text.trim().isEmpty) {
          _idCardController.text = fields.idCardNumber;
        }
        if (fields.khmerName.isNotEmpty &&
            _customerKhmerNameController.text.trim().isEmpty) {
          _customerKhmerNameController.text = fields.khmerName;
        }
        if (fields.englishName.isNotEmpty &&
            _customerEnglishNameController.text.trim().isEmpty) {
          _customerEnglishNameController.text = fields.englishName;
        }
        if (fields.address.isNotEmpty &&
            _customerAddressController.text.trim().isEmpty) {
          _customerAddressController.text = fields.address;
        }
        _idCardOcrStatus = fields.toJson().isNotEmpty
            ? 'ID card text filled automatically.'
            : 'OCR finished, but no matching fields were found.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _idCardOcrStatus = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _scanningIdCard = false);
    }
  }

  Future<void> _scanProductPhoto(_DocumentAttachment attachment) async {
    setState(() => _scanningProductPhoto = true);
    try {
      final result = await context
          .read<StaffLoanRepository>()
          .scanProductPhoto(attachment.dataUri);
      if (!mounted) return;
      final fields = result.fields;
      setState(() {
        _productOcrRawText = result.rawText;
        if (fields.productName.isNotEmpty) {
          _productNameController.text = fields.productName;
        }
        if (fields.imei.isNotEmpty) {
          _imeiController.text = fields.imei;
        }
        if (fields.serialNumber.isNotEmpty) {
          _serialNumberController.text = fields.serialNumber;
        }
        if (fields.color.isNotEmpty) {
          _productColorController.text = fields.color;
        }
        if (fields.storage.isNotEmpty) {
          _productStorageController.text = fields.storage;
        }
        _productOcrStatus = fields.hasAny
            ? 'Product details filled automatically.'
            : 'OCR finished, but no product fields were found.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _productOcrStatus = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _scanningProductPhoto = false);
    }
  }

  Future<void> _addDocumentFile() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Add Document',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Upload Images'),
              subtitle: const Text('Select multiple photos'),
              onTap: () => Navigator.of(context).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('Upload Files'),
              subtitle: const Text('Select multiple files'),
              onTap: () => Navigator.of(context).pop('file'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    if (source == 'camera') {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 95,
      );
      if (picked == null) return;
      final attachment = await _prepareDocumentImageAttachment(
        picked,
        label: picked.name,
        quality: 78,
      );
      if (!mounted) return;
      setState(() => _documents.add(attachment));
      return;
    }
    if (source == 'gallery') {
      final picked = await ImagePicker().pickMultiImage(
        imageQuality: 95,
      );
      if (picked.isEmpty) return;
      final attachments = <_DocumentAttachment>[];
      for (final image in picked) {
        final attachment = await _prepareDocumentImageAttachment(
          image,
          label: image.name,
          quality: 78,
        );
        attachments.add(attachment);
      }
      if (attachments.isEmpty || !mounted) return;
      setState(() => _documents.addAll(attachments));
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const [
        'jpg',
        'jpeg',
        'png',
        'webp',
        'pdf',
        'txt',
        'csv'
      ],
    );
    final files = result?.files.where((file) => file.path != null).toList() ??
        const <PlatformFile>[];
    if (files.isEmpty) return;
    final attachments = <_DocumentAttachment>[];
    for (final file in files) {
      attachments.add(await _prepareFileAttachment(file));
    }
    if (!mounted) return;
    setState(() => _documents.addAll(attachments));
  }

  Future<_DocumentAttachment> _prepareDocumentImageAttachment(
    XFile picked, {
    required String label,
    required int quality,
  }) async {
    final originalBytes = await picked.readAsBytes();
    return _compressedImageAttachment(
      originalBytes,
      label: label,
      quality: quality,
      minWidth: 900,
      minHeight: 900,
    );
  }

  Future<_DocumentAttachment> _prepareFileAttachment(PlatformFile file) async {
    final path = file.path!;
    if (!_isCompressibleImagePath(path)) {
      return _DocumentAttachment.fromPath(path, label: file.name);
    }

    final originalBytes = await File(path).readAsBytes();
    final baseName = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return _compressedImageAttachment(
      originalBytes,
      label: '$baseName.jpg',
      quality: 78,
      minWidth: 900,
      minHeight: 900,
    );
  }

  Future<_DocumentAttachment> _compressedImageAttachment(
    Uint8List originalBytes, {
    required String label,
    required int quality,
    required int minWidth,
    required int minHeight,
  }) async {
    final compressed = await FlutterImageCompress.compressWithList(
      originalBytes,
      quality: quality,
      minWidth: minWidth,
      minHeight: minHeight,
      format: CompressFormat.jpeg,
    );
    final dir = await getTemporaryDirectory();
    final displayName = label.trim().isNotEmpty ? label.trim() : 'photo.jpg';
    final baseName = displayName.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final safeName = baseName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final outputName = safeName.isEmpty ? 'document_photo' : safeName;
    final outputFile = File(
      '${dir.path}/loan_${outputName}_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await outputFile.writeAsBytes(compressed, flush: true);
    return _DocumentAttachment.fromBytes(
      compressed,
      path: outputFile.path,
      label: displayName.toLowerCase().endsWith('.jpg')
          ? displayName
          : '$baseName.jpg',
      mimeType: 'image/jpeg',
    );
  }

  bool _isCompressibleImagePath(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  void _addDocumentLink() {
    final link = _documentLinkController.text.trim();
    if (link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      AppSnackBar.showError(context, 'Paste a valid document link');
      return;
    }
    setState(() {
      _documentLinks.add(link);
      _documentLinkController.clear();
    });
  }

  Map<String, dynamic> _payload() {
    final principal = parseDouble(_principalController.text);
    final downPayment = _depositTotal;
    final customerName = _customerDisplayName();
    final depositPaymentRows = _depositEnabled
        ? _depositPayments
            .map((line) => {
                  'amount': parseDouble(line.amountController.text),
                  'paid_date': line.paidDateController.text.trim().isEmpty
                      ? _loanDateController.text.trim()
                      : line.paidDateController.text.trim(),
                  'method': line.method,
                  'reference_number': line.referenceController.text.trim(),
                  'currency': _currency,
                  'exchange_rate': 1,
                  'status': 'completed',
                })
            .where((line) => parseDouble(line['amount']) > 0)
            .toList()
        : const <Map<String, dynamic>>[];
    return {
      'customer_name': customerName,
      'customer_khmer_name': _customerKhmerNameController.text.trim(),
      'customer_english_name': _customerEnglishNameController.text.trim(),
      'customer_phone': _customerPhoneController.text.trim(),
      'alternate_phone': _alternatePhoneController.text.trim(),
      'customer_address': _resolvedCustomerAddress(),
      if (_province != null) 'province_code': _province!.code,
      if (_province != null) 'province_name': _province!.name,
      if (_district != null) 'district_code': _district!.code,
      if (_district != null) 'district_name': _district!.name,
      if (_commune != null) 'commune_code': _commune!.code,
      if (_commune != null) 'commune_name': _commune!.name,
      if (_village != null) 'village_code': _village!.code,
      if (_village != null) 'village_name': _village!.name,
      'customer_group_name': _customerGroupController.text.trim(),
      'id_card_number': _idCardController.text.trim(),
      'loan_date': _loanDateController.text.trim(),
      'principal_amount': principal,
      'down_payment': downPayment,
      'interest_rate': parseDouble(_interestRateController.text),
      'interest_type': _interestType,
      'duration_months': parseInt(_durationController.text),
      'payment_frequency': _frequency,
      'first_due_date': _firstDueDateController.text.trim(),
      'currency': _currency,
      'exchange_rate': 1,
      if (_penaltyType != 'none') 'penalty_type': _penaltyType,
      if (_penaltyType != 'none')
        'penalty_amount': parseDouble(_penaltyAmountController.text),
      if (_locationId != null) 'business_location_id': _locationId,
      if (_collectorId != null) 'assigned_collector_id': _collectorId,
      'note': _noteController.text.trim(),
      'action_type': _action,
      'items': [
        {
          'product_name': _productNameController.text.trim(),
          'imei': _imeiController.text.trim(),
          'serial_number': _serialNumberController.text.trim(),
          'color': _productColorController.text.trim(),
          'storage': _productStorageController.text.trim(),
          'sku': _productSkuController.text.trim(),
          'qty': parseInt(_productQtyController.text) <= 0
              ? 1
              : parseInt(_productQtyController.text),
          'unit_price': principal,
          if (_productPhoto != null) 'product_photo': _productPhoto!.dataUri,
          if (_productOcrRawText.trim().isNotEmpty)
            'product_ocr_raw_text': _productOcrRawText.trim(),
        }
      ],
      if (depositPaymentRows.isNotEmpty) 'payments': depositPaymentRows,
      if (_profilePhoto != null)
        'customer_profile_image': _profilePhoto!.dataUri,
      if (_idCardPhoto != null) 'id_card_image': _idCardPhoto!.dataUri,
      if (_idCardOcrRawText.isNotEmpty)
        'id_card_ocr_raw_text': _idCardOcrRawText,
      if (_idCardOcrFields != null && _idCardOcrFields!.toJson().isNotEmpty)
        'id_card_ocr_fields': _idCardOcrFields!.toJson(),
      if (_documents.isNotEmpty)
        'documents': _documents.map((e) => e.dataUri).toList(),
      if (_documentNoteController.text.trim().isNotEmpty)
        'document_text': _documentNoteController.text.trim(),
      if (_documentLinks.isNotEmpty) 'document_links': _documentLinks,
      if (_removedExistingFileIds.isNotEmpty)
        'remove_file_ids': _removedExistingFileIds.toList(),
    };
  }

  Future<void> _previewSchedule({bool showErrors = true}) async {
    if (!_validateForPreview()) {
      if (showErrors) {
        AppSnackBar.showError(
            context, 'Complete product and invoice fields first');
      }
      return;
    }
    setState(() => _previewing = true);
    try {
      final schedule =
          await context.read<StaffLoanRepository>().previewSchedule(_payload());
      if (!mounted) return;
      setState(() => _schedule = schedule);
    } catch (e) {
      if (mounted && showErrors) {
        AppSnackBar.showError(context, extractApiMessage(e));
      }
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  bool _validateForPreview() {
    return _customerDisplayName().isNotEmpty &&
        _productNameController.text.trim().isNotEmpty &&
        parseDouble(_principalController.text) > 0 &&
        parseInt(_durationController.text) > 0 &&
        _loanDateController.text.trim().isNotEmpty &&
        _firstDueDateController.text.trim().isNotEmpty;
  }

  String _customerDisplayName() {
    final khmerName = _customerKhmerNameController.text.trim();
    if (khmerName.isNotEmpty) return khmerName;
    return _customerEnglishNameController.text.trim();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() ||
        !_validateForPreview() ||
        _saving) {
      AppSnackBar.showError(context, 'Please complete required fields');
      return;
    }
    setState(() => _saving = true);
    try {
      final repository = context.read<StaffLoanRepository>();
      final loan = _isEdit
          ? await repository.updateLoan(widget.loanId!, _payload())
          : await repository.createLoan(_payload());
      if (!mounted) return;
      AppSnackBar.showSuccess(
        context,
        'Loan ${loan.loanNumber} ${_isEdit ? 'updated' : 'created'}',
      );
      context.pop(true);
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = _options;
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Loan' : 'Create Loan')),
      body: Builder(
        builder: (_) {
          if (_loading) return const Center(child: CircularProgressIndicator());
          if (_error != null) {
            return ErrorStateWidget(message: _error!, onRetry: _loadOptions);
          }
          return Form(
            key: _formKey,
            child: Column(
              children: [
                _StepHeader(
                    steps: _steps,
                    currentStep: _step,
                    onTap: (index) => setState(() => _step = index)),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    children: [
                      if (_step == 0) _buildInvoiceStep(options),
                      if (_step == 1) _buildCustomerStep(),
                      if (_step == 2) _buildProductsStep(),
                      if (_step == 3) _buildReviewStep(options),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                _BottomActions(
                  step: _step,
                  lastStep: _steps.length - 1,
                  saving: _saving,
                  submitText: _isEdit ? 'Update Loan' : 'Create Loan',
                  onBack: _step == 0 ? null : _previousStep,
                  onNext: _nextStep,
                  onSubmit: _submit,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildInvoiceStep(LoanFormOptions? options) {
    return _Section(
      title: 'Invoice Details',
      children: [
        Row(
          children: [
            const Expanded(child: _AutoLoanNumberField()),
            const SizedBox(width: 12),
            Expanded(
              child: _DateField(
                label: 'Date',
                controller: _loanDateController,
                onTap: () => _pickDate(_loanDateController),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (options != null && options.locations.isNotEmpty)
          _DropdownField<int>(
            label: 'Location',
            value: _locationId ?? options.locations.first.id,
            items: options.locations.map((e) => e.id).toList(),
            itemLabel: (id) =>
                options.locations.firstWhere((e) => e.id == id).name,
            onChanged: (v) => setState(() => _locationId = v),
          ),
        if (options != null && options.locations.isNotEmpty)
          const SizedBox(height: 12),
        if (options != null && options.collectors.isNotEmpty)
          _DropdownField<int>(
            label: 'Collector',
            value: _collectorId ?? options.collectors.first.id,
            items: options.collectors.map((e) => e.id).toList(),
            itemLabel: (id) =>
                options.collectors.firstWhere((e) => e.id == id).name,
            onChanged: (v) => setState(() => _collectorId = v),
          ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Note',
          hint: 'Optional',
          controller: _noteController,
          maxLines: 3,
          prefixIcon: const Icon(Icons.note_outlined),
        ),
      ],
    );
  }

  Widget _buildCustomerStep() {
    return Column(
      children: [
        _Section(
          title: 'Customer',
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _PhotoPickerPanel(
                    title: 'Profile',
                    icon: Icons.account_circle_outlined,
                    attachment: _profilePhoto,
                    previewUrl: _profilePhotoUrl,
                    onPick: _chooseProfilePhoto,
                    onRemove: _profilePhoto == null && _profilePhotoUrl == null
                        ? null
                        : () => setState(() {
                              if (_profilePhoto == null &&
                                  _profilePhotoFile != null &&
                                  _profilePhotoFile!.id > 0) {
                                _removedExistingFileIds
                                    .add(_profilePhotoFile!.id);
                              }
                              _profilePhoto = null;
                              _profilePhotoUrl = null;
                              _profilePhotoFile = null;
                            }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PhotoPickerPanel(
                    title: 'ID Card',
                    icon: Icons.badge_outlined,
                    attachment: _idCardPhoto,
                    previewUrl: _idCardPhotoUrl,
                    statusText: _idCardOcrStatus,
                    isBusy: _scanningIdCard,
                    onPick: _chooseIdCardPhoto,
                    onRemove: _idCardPhoto == null && _idCardPhotoUrl == null
                        ? null
                        : () => setState(() {
                              if (_idCardPhoto == null &&
                                  _idCardPhotoFile != null &&
                                  _idCardPhotoFile!.id > 0) {
                                _removedExistingFileIds
                                    .add(_idCardPhotoFile!.id);
                              }
                              _idCardPhoto = null;
                              _idCardPhotoUrl = null;
                              _idCardPhotoFile = null;
                              _idCardOcrStatus = null;
                              _idCardOcrRawText = '';
                              _idCardOcrFields = null;
                            }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _twoColumn(
              AppTextField(
                label: 'Name in Khmer (Primary)',
                hint: 'Khmer name',
                controller: _customerKhmerNameController,
                prefixIcon: const Icon(Icons.translate_outlined),
              ),
              AppTextField(
                label: 'English name',
                hint: 'English name',
                controller: _customerEnglishNameController,
                prefixIcon: const Icon(Icons.abc_outlined),
                validator: (_) => _customerDisplayName().isEmpty
                    ? 'Khmer or English name is required'
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            _twoColumn(
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Phone',
                      hint: 'Phone',
                      controller: _customerPhoneController,
                      keyboardType: TextInputType.phone,
                      prefixIcon: const Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => setState(() {
                        _showAlternatePhone = true;
                        if (_alternatePhoneController.text.trim().isEmpty) {
                          _alternatePhoneController.clear();
                        }
                      }),
                      child: const Icon(Icons.add, size: 20),
                    ),
                  ),
                ],
              ),
              AppTextField(
                label: 'ID card #',
                hint: 'ID Card',
                controller: _idCardController,
                prefixIcon: const Icon(Icons.badge_outlined),
              ),
            ),
            if (_showAlternatePhone) ...[
              const SizedBox(height: 12),
              AppTextField(
                label: 'Alternate phone',
                hint: 'Phone',
                controller: _alternatePhoneController,
                keyboardType: TextInputType.phone,
                prefixIcon: const Icon(Icons.phone_android_outlined),
                suffixIcon: IconButton(
                  tooltip: 'Remove',
                  onPressed: () => setState(() {
                    _alternatePhoneController.clear();
                    _showAlternatePhone = false;
                  }),
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _twoColumn(
              _AddressDropdown(
                label: 'Province',
                value: _province,
                items: _provinces,
                onChanged: _selectProvince,
              ),
              _AddressDropdown(
                label: 'District',
                value: _district,
                items: _districts,
                onChanged: _selectDistrict,
              ),
            ),
            const SizedBox(height: 12),
            _twoColumn(
              _AddressDropdown(
                label: 'Commune',
                value: _commune,
                items: _communes,
                onChanged: _selectCommune,
              ),
              _AddressDropdown(
                label: 'Village',
                value: _village,
                items: _villages,
                onChanged: (value) => setState(() => _village = value),
              ),
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'Group',
              controller: _customerGroupController,
              prefixIcon: const Icon(Icons.group_outlined),
            ),
          ],
        ),
        _Section(title: 'Documents', children: _documentFields()),
      ],
    );
  }

  Widget _twoColumn(Widget left, Widget right) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 430) {
          return Column(
            children: [
              left,
              const SizedBox(height: 12),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ],
        );
      },
    );
  }

  String _resolvedCustomerAddress() {
    final standard = [
      _village?.name,
      _commune?.name,
      _district?.name,
      _province?.name,
    ].where((e) => e != null && e.trim().isNotEmpty).join(', ');
    return standard.isNotEmpty
        ? standard
        : _customerAddressController.text.trim();
  }

  Widget _sameLineFields(List<Widget> children) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          Expanded(child: children[i]),
          if (i != children.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _productTextField({
    required String label,
    required TextEditingController controller,
    String? hint,
    TextInputType? keyboardType,
    Widget? prefixIcon,
    ValueChanged<String>? onChanged,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      validator: validator,
      style: const TextStyle(fontSize: 12.5),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        labelStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF667085),
        ),
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFFB8BDC7)),
        prefixIcon: prefixIcon == null
            ? null
            : IconTheme(
                data: const IconThemeData(size: 16),
                child: prefixIcon,
              ),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 34, minHeight: 34),
      ),
    );
  }

  Widget _buildProductsStep() {
    final unitPrice = parseDouble(_principalController.text);
    final qty = parseInt(_productQtyController.text) <= 0
        ? 1
        : parseInt(_productQtyController.text);
    final productTotal = unitPrice * qty;
    final deposit = _depositTotal;
    final principalAfterDeposit =
        (productTotal - deposit).clamp(0, double.infinity).toDouble();
    return Column(
      children: [
        _Section(
          title: 'Products',
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _productTextField(
                    label: 'Product',
                    hint: 'Product name',
                    controller: _productNameController,
                    prefixIcon: const Icon(Icons.inventory_2_outlined),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Product name is required'
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                _ProductImagePicker(
                  attachment: _productPhoto,
                  onPick: _chooseProductPhoto,
                  onRemove: _productPhoto == null
                      ? null
                      : () => setState(() {
                            _productPhoto = null;
                            _productOcrRawText = '';
                            _productOcrStatus = null;
                          }),
                ),
                const SizedBox(width: 6),
                IconButton.outlined(
                  tooltip: 'Clear product',
                  onPressed: () => setState(() {
                    _productPhoto = null;
                    _productOcrRawText = '';
                    _productOcrStatus = null;
                    _productNameController.clear();
                    _imeiController.clear();
                    _serialNumberController.clear();
                    _productColorController.clear();
                    _productStorageController.clear();
                    _productSkuController.clear();
                    _productQtyController.text = '1';
                    _principalController.text = '0';
                  }),
                  color: Colors.red,
                  icon: const Icon(Icons.delete),
                ),
              ],
            ),
            if (_productOcrStatus != null) ...[
              const SizedBox(height: 8),
              _OcrStatusLine(
                text: _productOcrStatus!,
                isBusy: _scanningProductPhoto,
              ),
            ],
            const SizedBox(height: 8),
            _sameLineFields([
              _productTextField(
                label: 'IMEI',
                hint: 'IMEI',
                controller: _imeiController,
                prefixIcon: const Icon(Icons.qr_code_2_outlined),
              ),
              _productTextField(
                label: 'Serial number',
                hint: 'Serial number',
                controller: _serialNumberController,
                prefixIcon: const Icon(Icons.tag_outlined),
              ),
            ]),
            const SizedBox(height: 8),
            _sameLineFields([
              _productTextField(
                label: 'Color',
                hint: 'Color',
                controller: _productColorController,
                prefixIcon: const Icon(Icons.palette_outlined),
              ),
              _productTextField(
                label: 'Storage',
                hint: '128GB',
                controller: _productStorageController,
                prefixIcon: const Icon(Icons.sd_storage_outlined),
              ),
            ]),
            const SizedBox(height: 8),
            _sameLineFields([
              _productTextField(
                label: 'SKU',
                hint: 'SKU',
                controller: _productSkuController,
                prefixIcon: const Icon(Icons.inventory_outlined),
              ),
              _productTextField(
                label: 'Qty',
                controller: _productQtyController,
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(Icons.numbers),
                onChanged: (_) => setState(() {}),
              ),
              _productTextField(
                label: 'Unit price',
                controller: _principalController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                prefixIcon: const Icon(Icons.attach_money),
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    parseDouble(v) <= 0 ? 'Unit price is required' : null,
              ),
            ]),
            const SizedBox(height: 8),
            _TotalBox(
              label: 'Total',
              value: AppFormatters.formatMoney(productTotal, _currency),
              compact: true,
              fullWidth: true,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => AppSnackBar.showError(
                  context,
                  'Multiple products will be added next.',
                ),
                icon: const Icon(Icons.add_circle),
                label: const Text('Add Product'),
              ),
            ),
          ],
        ),
        _Section(
          title: 'Customer Deposit',
          compact: true,
          children: [
            SwitchListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              value: _depositEnabled,
              onChanged: (value) => setState(() {
                _depositEnabled = value;
                if (!value) {
                  for (final line in _depositPayments) {
                    line.amountController.text = '0';
                  }
                }
              }),
              title: const Text(
                'Customer deposit payment',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('ប្រាក់កក់', style: TextStyle(fontSize: 11)),
            ),
            if (_depositEnabled) ...[
              const SizedBox(height: 6),
              for (var i = 0; i < _depositPayments.length; i++) ...[
                _DepositPaymentLineEditor(
                  title: 'Payment ${i + 1}',
                  line: _depositPayments[i],
                  canRemove: _depositPayments.length > 1,
                  onChanged: () => setState(() {}),
                  onPickDate: () =>
                      _pickDate(_depositPayments[i].paidDateController),
                  onRemove: () => _removeDepositPaymentLine(i),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: _TotalBox(
                      label: 'Deposit total',
                      value:
                          AppFormatters.formatMoney(_depositTotal, _currency),
                      compact: true,
                      fullWidth: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _addDepositPaymentLine,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Pay'),
                  ),
                ],
              ),
            ],
          ],
        ),
        if (_isEdit) _buildRelatedPaymentsSection(),
        _TotalBox(
          label: 'Principal after deposit',
          value: AppFormatters.formatMoney(principalAfterDeposit, _currency),
          fullWidth: true,
          compact: true,
        ),
        const SizedBox(height: 8),
        _Section(
          title: 'Loan Conditions',
          children: [
            _twoColumn(
              AppTextField(
                label: 'Interest %',
                controller: _interestRateController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                prefixIcon: const Icon(Icons.percent),
              ),
              _DropdownField<String>(
                label: 'Interest type *',
                value: _interestType,
                items: const ['flat', 'reducing_balance'],
                itemLabel: (v) => v == 'flat' ? 'Flat' : 'Reducing balance',
                onChanged: (v) => setState(() => _interestType = v),
              ),
            ),
            const SizedBox(height: 12),
            _twoColumn(
              AppTextField(
                label: 'Duration (M) *',
                controller: _durationController,
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(Icons.calendar_month_outlined),
                validator: (v) => parseInt(v) <= 0 ? 'Required' : null,
              ),
              _DropdownField<String>(
                label: 'Frequency *',
                value: _frequency,
                items: const ['monthly', 'weekly', 'daily'],
                itemLabel: (v) => switch (v) {
                  'weekly' => 'Weekly',
                  'daily' => 'Daily',
                  _ => 'Monthly',
                },
                onChanged: (v) => setState(() => _frequency = v),
              ),
            ),
            const SizedBox(height: 12),
            _twoColumn(
              _DateField(
                label: 'First due *',
                controller: _firstDueDateController,
                onTap: () => _pickDate(_firstDueDateController),
              ),
              _DropdownField<String>(
                label: 'Penalty',
                value: _penaltyType,
                items: const ['none', 'fixed', 'percentage'],
                itemLabel: (v) => switch (v) {
                  'fixed' => 'Fixed',
                  'percentage' => 'Percent',
                  _ => 'None',
                },
                onChanged: (v) => setState(() => _penaltyType = v),
              ),
            ),
            if (_penaltyType != 'none') ...[
              const SizedBox(height: 12),
              AppTextField(
                label: 'Penalty amount',
                controller: _penaltyAmountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                prefixIcon: const Icon(Icons.money_off_outlined),
              ),
            ],
            const SizedBox(height: 12),
            _DropdownField<String>(
              label: 'Currency',
              value: _currency,
              items: const ['USD', 'KHR'],
              itemLabel: (v) => v,
              onChanged: (v) => setState(() => _currency = v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRelatedPaymentsSection() {
    final data = _paymentData;
    return _Section(
      title: 'Related Data',
      compact: true,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Customer deposit and collection payments',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Pull update',
              onPressed: _loadingPayments ? null : _loadRelatedPayments,
              icon: _loadingPayments
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_paymentError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _paymentError!,
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          ),
        _PaymentGroup(
          title: 'Customer Deposit Payment',
          emptyText: 'No deposit payment records',
          payments: data?.depositPayments ?? const [],
          currency: _currency,
          onEdit: _editRelatedPayment,
          onDelete: _deleteRelatedPayment,
        ),
        const SizedBox(height: 10),
        _PaymentGroup(
          title: 'Payment Collection',
          emptyText: 'No collection payment records',
          payments: data?.collectionPayments ?? const [],
          currency: _currency,
          onEdit: _editRelatedPayment,
          onDelete: _deleteRelatedPayment,
        ),
      ],
    );
  }

  Widget _buildReviewStep(LoanFormOptions? options) {
    final price = parseDouble(_principalController.text);
    final downPayment = _depositTotal;
    final financed = (price - downPayment).clamp(0, double.infinity);
    return Column(
      children: [
        _Section(
          title: 'Review',
          children: [
            _DropdownField<String>(
              label: 'Save as',
              value: _action,
              items: const ['draft', 'create', 'create_approve'],
              itemLabel: (v) => switch (v) {
                'draft' => 'Draft',
                'create' => 'Pending',
                _ => 'Approve / Active',
              },
              onChanged: (v) => setState(() => _action = v),
            ),
            const SizedBox(height: 12),
            _ReviewRow('Customer',
                _customerDisplayName().isEmpty ? '-' : _customerDisplayName()),
            _ReviewRow(
                'Phone',
                _customerPhoneController.text.trim().isEmpty
                    ? '-'
                    : _customerPhoneController.text.trim()),
            _ReviewRow(
                'Product',
                _productNameController.text.trim().isEmpty
                    ? '-'
                    : _productNameController.text.trim()),
            _ReviewRow('Price', AppFormatters.formatMoney(price, _currency)),
            _ReviewRow('Down payment',
                AppFormatters.formatMoney(downPayment, _currency)),
            _ReviewRow('Financed',
                AppFormatters.formatMoney(financed.toDouble(), _currency)),
            _ReviewRow('Duration',
                '${parseInt(_durationController.text)} ${_frequency == 'monthly' ? 'months' : _frequency}'),
            _ReviewRow(
              'Documents',
              '${_reviewFileCount()} files, ${_documentLinks.length} links',
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: AppButton(
                text: 'Preview Schedule',
                isOutlined: true,
                isLoading: _previewing,
                onPressed: () => _previewSchedule(),
              ),
            ),
          ],
        ),
        if (_schedule.isNotEmpty) ...[
          const SizedBox(height: 12),
          _SchedulePreviewList(schedule: _schedule, currency: _currency),
        ],
      ],
    );
  }

  List<Widget> _documentFields() {
    return [
      if (_existingDocumentFiles.isNotEmpty) ...[
        const Text(
          'Existing files',
          style: TextStyle(
            color: Color(0xFF667085),
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        ..._existingDocumentFiles.map(
          (file) => _ExistingLoanFileTile(
            file: file,
            markedForRemoval: _removedExistingFileIds.contains(file.id),
            onOpen: () => _openExistingFile(file),
            onToggleRemove: file.id <= 0
                ? null
                : () => setState(() {
                      if (_removedExistingFileIds.contains(file.id)) {
                        _removedExistingFileIds.remove(file.id);
                      } else {
                        _removedExistingFileIds.add(file.id);
                      }
                    }),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: _AddFileTile(onTap: _addDocumentFile),
      ),
      if (_documents.isNotEmpty) ...[
        const SizedBox(height: 8),
        ..._documents.asMap().entries.map(
              (entry) => ListTile(
                dense: true,
                leading: const Icon(Icons.description_outlined),
                title: Text(entry.value.name),
                subtitle: Text(entry.value.sizeLabel),
                trailing: IconButton(
                  tooltip: 'Remove',
                  onPressed: () =>
                      setState(() => _documents.removeAt(entry.key)),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
      ],
      const SizedBox(height: 12),
      AppTextField(
        label: 'Document note',
        hint: 'Write document note or extra information to send with Telegram',
        controller: _documentNoteController,
        maxLines: 3,
        prefixIcon: const Icon(Icons.notes_outlined),
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: AppTextField(
              label: 'Document link',
              hint: _documentLinks.isEmpty
                  ? 'Paste document link'
                  : 'Paste another document link',
              controller: _documentLinkController,
              keyboardType: TextInputType.url,
              prefixIcon: const Icon(Icons.link),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Add more link',
            onPressed: _addDocumentLink,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      if (_documentLinks.isNotEmpty) ...[
        const SizedBox(height: 8),
        ..._documentLinks.asMap().entries.map(
              (entry) => ListTile(
                dense: true,
                leading: const Icon(Icons.link),
                title: Text(entry.value,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  tooltip: 'Remove',
                  onPressed: () =>
                      setState(() => _documentLinks.removeAt(entry.key)),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
      ],
      const SizedBox(height: 8),
      const Row(
        children: [
          Icon(Icons.content_paste_outlined, size: 16, color: Colors.blueGrey),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'Paste images with Ctrl+V · Photos compressed, files kept as-is',
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
          ),
        ],
      ),
    ];
  }

  int _reviewFileCount() {
    final existingKept = _existingFiles
        .where((file) => !_removedExistingFileIds.contains(file.id))
        .length;
    return existingKept +
        (_profilePhoto == null ? 0 : 1) +
        (_idCardPhoto == null ? 0 : 1) +
        _documents.length;
  }

  String _dateOnly(DateTime value) => value.toIso8601String().split('T').first;
}

class _DepositPaymentLine {
  _DepositPaymentLine({
    TextEditingController? amountController,
    TextEditingController? referenceController,
    String dateText = '',
    String method = 'cash',
    this.ownsAmountAndReferenceControllers = true,
  })  : amountController = amountController ?? TextEditingController(),
        paidDateController = TextEditingController(text: dateText),
        referenceController = referenceController ?? TextEditingController(),
        method = method.isEmpty ? 'cash' : method;

  final TextEditingController amountController;
  final TextEditingController paidDateController;
  final TextEditingController referenceController;
  final bool ownsAmountAndReferenceControllers;
  String method;

  void dispose() {
    if (ownsAmountAndReferenceControllers) {
      amountController.dispose();
      referenceController.dispose();
    }
    paidDateController.dispose();
  }
}

class _DepositPaymentLineEditor extends StatelessWidget {
  const _DepositPaymentLineEditor({
    required this.title,
    required this.line,
    required this.canRemove,
    required this.onChanged,
    required this.onPickDate,
    required this.onRemove,
  });

  final String title;
  final _DepositPaymentLine line;
  final bool canRemove;
  final VoidCallback onChanged;
  final VoidCallback onPickDate;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove payment',
                visualDensity: VisualDensity.compact,
                onPressed: canRemove ? onRemove : null,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Amount',
                  controller: line.amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  prefixIcon: const Icon(Icons.payments_outlined),
                  onChanged: (_) => onChanged(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppTextField(
                  label: 'Ref #',
                  hint: 'Ref #',
                  controller: line.referenceController,
                  prefixIcon: const Icon(Icons.receipt_outlined),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _DateField(
                  label: 'Date',
                  controller: line.paidDateController,
                  onTap: onPickDate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DropdownField<String>(
                  label: 'Method',
                  value: line.method,
                  items: const ['cash', 'bank_transfer', 'aba', 'other'],
                  itemLabel: (v) => switch (v) {
                    'bank_transfer' => 'Bank transfer',
                    'aba' => 'ABA',
                    'other' => 'Other',
                    _ => 'Cash',
                  },
                  onChanged: (v) {
                    line.method = v;
                    onChanged();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader(
      {required this.steps, required this.currentStep, required this.onTap});

  final List<String> steps;
  final int currentStep;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 1,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                labelStyle: const TextStyle(fontSize: 12.5),
                selected: i == currentStep,
                label: Text('${i + 1}. ${steps[i]}'),
                onSelected: (_) => onTap(i),
              ),
              if (i != steps.length - 1) const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _BottomActions extends StatelessWidget {
  const _BottomActions({
    required this.step,
    required this.lastStep,
    required this.saving,
    required this.onBack,
    required this.onNext,
    required this.onSubmit,
    required this.submitText,
  });

  final int step;
  final int lastStep;
  final bool saving;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSubmit;
  final String submitText;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 10),
        child: Row(
          children: [
            if (onBack != null) ...[
              Expanded(
                child: AppButton(
                  text: 'Back',
                  isOutlined: true,
                  onPressed: onBack,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              flex: 2,
              child: AppButton(
                text: step == lastStep ? submitText : 'Next',
                isLoading: saving,
                onPressed: step == lastStep ? onSubmit : onNext,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              child: Text(label, style: const TextStyle(color: Colors.grey))),
          Expanded(
            flex: 2,
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _AutoLoanNumberField extends StatelessWidget {
  const _AutoLoanNumberField();

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      enabled: false,
      style: const TextStyle(fontSize: 14),
      decoration: const InputDecoration(
        labelText: 'Loan #',
        hintText: 'Auto',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        prefixIcon: Icon(Icons.receipt_long_outlined),
        prefixIconConstraints: BoxConstraints(minWidth: 40, minHeight: 40),
      ),
    );
  }
}

class _ProductImagePicker extends StatelessWidget {
  const _ProductImagePicker({
    required this.attachment,
    required this.onPick,
    required this.onRemove,
  });

  final _DocumentAttachment? attachment;
  final VoidCallback onPick;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF5F7FA),
              border: Border.all(color: Colors.blueGrey.shade100),
              borderRadius: BorderRadius.circular(10),
            ),
            child: attachment == null
                ? const Icon(Icons.image_outlined,
                    color: Colors.blueGrey, size: 20)
                : ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(attachment!.path),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.image_outlined),
                    ),
                  ),
          ),
          if (onRemove != null)
            Positioned(
              right: 0,
              top: 0,
              child: InkWell(
                onTap: onRemove,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(2.5),
                  child: const Icon(Icons.close, color: Colors.white, size: 10),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OcrStatusLine extends StatelessWidget {
  const _OcrStatusLine({
    required this.text,
    this.isBusy = false,
  });

  final String text;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final isError = text.toLowerCase().contains('failed') ||
        text.toLowerCase().contains('not configured') ||
        text.toLowerCase().contains('not installed') ||
        text.toLowerCase().contains('unable');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FC),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          if (isBusy) ...[
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 7),
          ],
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isError ? Colors.red : Colors.blueGrey,
                fontSize: 10.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentGroup extends StatelessWidget {
  const _PaymentGroup({
    required this.title,
    required this.emptyText,
    required this.payments,
    required this.currency,
    required this.onEdit,
    required this.onDelete,
  });

  final String title;
  final String emptyText;
  final List<PaymentModel> payments;
  final String currency;
  final ValueChanged<PaymentModel> onEdit;
  final ValueChanged<PaymentModel> onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          if (payments.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Text(
                emptyText,
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
              ),
            )
          else
            for (final payment in payments)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 10, right: 2),
                title: Text(
                  payment.receiptNumber.isEmpty
                      ? 'Payment #${payment.id}'
                      : payment.receiptNumber,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  [
                    AppFormatters.formatDate(payment.paymentDate),
                    payment.method,
                    if (payment.referenceNumber.isNotEmpty)
                      payment.referenceNumber,
                  ].where((e) => e.trim().isNotEmpty).join(' • '),
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        AppFormatters.formatMoney(payment.amount, currency),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F7B39),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined, size: 19),
                      onPressed: () => onEdit(payment),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline, size: 19),
                      color: Colors.red,
                      onPressed: () => onDelete(payment),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _PaymentEditResult {
  const _PaymentEditResult({
    required this.amount,
    required this.paidDate,
    required this.method,
    required this.referenceNumber,
    required this.scheduleId,
    required this.status,
    required this.note,
  });

  final double amount;
  final String paidDate;
  final String method;
  final String referenceNumber;
  final int scheduleId;
  final String status;
  final String note;
}

class _PaymentEditDialog extends StatefulWidget {
  const _PaymentEditDialog({
    required this.payment,
    required this.schedules,
  });

  final PaymentModel payment;
  final List<PaymentScheduleModel> schedules;

  @override
  State<_PaymentEditDialog> createState() => _PaymentEditDialogState();
}

class _PaymentEditDialogState extends State<_PaymentEditDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _dateController;
  late final TextEditingController _referenceController;
  late final TextEditingController _noteController;
  late String _method;
  late String _status;
  late int _scheduleId;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.payment.amount.toStringAsFixed(2),
    );
    _dateController = TextEditingController(
      text: widget.payment.paymentDate.split(' ').first,
    );
    _referenceController =
        TextEditingController(text: widget.payment.referenceNumber);
    _noteController = TextEditingController(text: widget.payment.note);
    const methods = ['cash', 'bank_transfer', 'aba', 'other'];
    _method = methods.contains(widget.payment.method)
        ? widget.payment.method
        : (widget.payment.method.isEmpty ? 'cash' : 'other');
    const statuses = ['confirmed', 'completed', 'pending', 'cancelled'];
    _status = statuses.contains(widget.payment.status)
        ? widget.payment.status
        : 'confirmed';
    _scheduleId = widget.schedules.any((s) => s.id == widget.payment.scheduleId)
        ? widget.payment.scheduleId
        : 0;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _dateController.dispose();
    _referenceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final current = DateTime.tryParse(_dateController.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    _dateController.text = picked.toIso8601String().split('T').first;
  }

  void _submit() {
    final amount = parseDouble(_amountController.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Amount is required')),
      );
      return;
    }
    Navigator.of(context).pop(
      _PaymentEditResult(
        amount: amount,
        paidDate: _dateController.text.trim(),
        method: _method,
        referenceNumber: _referenceController.text.trim(),
        scheduleId: _scheduleId,
        status: _status,
        note: _noteController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Payment'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _dateController,
                readOnly: true,
                onTap: _pickDate,
                decoration: const InputDecoration(
                  labelText: 'Paid Date',
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: const InputDecoration(labelText: 'Method'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Cash')),
                  DropdownMenuItem(value: 'bank_transfer', child: Text('Bank')),
                  DropdownMenuItem(value: 'aba', child: Text('ABA')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (value) => setState(() => _method = value ?? 'cash'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: _scheduleId <= 0 ? 0 : _scheduleId,
                decoration: const InputDecoration(labelText: 'Schedule'),
                items: [
                  const DropdownMenuItem(value: 0, child: Text('No schedule')),
                  for (final schedule in widget.schedules)
                    DropdownMenuItem(
                      value: schedule.id,
                      child: Text(
                        [
                          schedule.scheduleNo.isEmpty
                              ? 'Schedule ${schedule.id}'
                              : schedule.scheduleNo,
                          AppFormatters.formatDate(schedule.dueDate),
                        ].where((e) => e.isNotEmpty).join(' • '),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _scheduleId = value ?? 0),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _referenceController,
                decoration: const InputDecoration(labelText: 'Reference #'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(
                      value: 'confirmed', child: Text('Confirmed')),
                  DropdownMenuItem(
                      value: 'completed', child: Text('Completed')),
                  DropdownMenuItem(value: 'pending', child: Text('Pending')),
                  DropdownMenuItem(
                      value: 'cancelled', child: Text('Cancelled')),
                ],
                onChanged: (value) =>
                    setState(() => _status = value ?? 'confirmed'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _noteController,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Update'),
        ),
      ],
    );
  }
}

class _TotalBox extends StatelessWidget {
  const _TotalBox({
    required this.label,
    required this.value,
    this.fullWidth = false,
    this.compact = false,
  });

  final String label;
  final String value;
  final bool fullWidth;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 16,
        vertical: compact ? 6 : 16,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment:
            fullWidth ? CrossAxisAlignment.center : CrossAxisAlignment.end,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: Colors.blueGrey,
              fontWeight: FontWeight.w800,
              fontSize: compact ? 10 : 12,
            ),
          ),
          SizedBox(height: compact ? 2 : 8),
          Text(
            value,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w900,
              fontSize: compact ? 15.5 : 24,
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageCropDialog extends StatefulWidget {
  const _ImageCropDialog({
    required this.image,
    required this.title,
    required this.aspectRatio,
  });

  final Uint8List image;
  final String title;
  final double? aspectRatio;

  @override
  State<_ImageCropDialog> createState() => _ImageCropDialogState();
}

class _ImageCropDialogState extends State<_ImageCropDialog> {
  final _controller = CropController();
  bool _cropping = false;

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          leading: IconButton(
            tooltip: 'Cancel',
            onPressed: _cropping ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
          actions: [
            TextButton.icon(
              onPressed: _cropping
                  ? null
                  : () {
                      setState(() => _cropping = true);
                      _controller.crop();
                    },
              icon: _cropping
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: const Text('Use Photo'),
            ),
          ],
        ),
        body: Crop(
          image: widget.image,
          controller: _controller,
          aspectRatio: widget.aspectRatio,
          interactive: true,
          radius: 8,
          maskColor: Colors.black.withValues(alpha: 0.55),
          onCropped: (result) {
            switch (result) {
              case CropSuccess(:final croppedImage):
                Navigator.of(context).pop(croppedImage);
              case CropFailure():
                setState(() => _cropping = false);
                AppSnackBar.showError(context, 'Unable to crop image');
            }
          },
        ),
      ),
    );
  }
}

class _PhotoPickerPanel extends StatelessWidget {
  const _PhotoPickerPanel({
    required this.title,
    required this.icon,
    required this.attachment,
    required this.onPick,
    required this.onRemove,
    this.previewUrl,
    this.statusText,
    this.isBusy = false,
  });

  final String title;
  final IconData icon;
  final _DocumentAttachment? attachment;
  final VoidCallback onPick;
  final VoidCallback? onRemove;
  final String? previewUrl;
  final String? statusText;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasNetworkPreview = (previewUrl ?? '').isNotEmpty;
    final selected = attachment != null || hasNetworkPreview;
    final borderColor =
        selected ? colorScheme.primary : Colors.blueGrey.shade100;

    return Container(
      constraints: BoxConstraints(minHeight: statusText == null ? 92 : 122),
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor, width: selected ? 1.4 : 1),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.045),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 22,
            child: Row(
              children: [
                Icon(icon, size: 15, color: Colors.blueGrey),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF667085),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onRemove != null)
                  InkResponse(
                    onTap: onRemove,
                    radius: 14,
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child:
                          Icon(Icons.close, size: 16, color: Colors.blueGrey),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          InkWell(
            onTap: onPick,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: selected
                    ? colorScheme.primaryContainer.withValues(alpha: 0.34)
                    : const Color(0xFFF5F7FA),
                border: Border.all(color: Colors.blueGrey.shade100),
                borderRadius: BorderRadius.circular(10),
              ),
              child: selected
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: attachment != null
                              ? Image.file(
                                  File(attachment!.path),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.image_outlined),
                                )
                              : Image.network(
                                  previewUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.image_outlined),
                                ),
                        ),
                        Positioned(
                          right: 5,
                          bottom: 5,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                'Change',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 19,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Upload',
                          style: TextStyle(
                            color: Color(0xFF667085),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          if (statusText != null) ...[
            const SizedBox(height: 5),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F9FC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  if (isBusy) ...[
                    const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      statusText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: statusText!.toLowerCase().contains('failed') ||
                                statusText!
                                    .toLowerCase()
                                    .contains('not installed') ||
                                statusText!.toLowerCase().contains('unable')
                            ? Colors.red
                            : Colors.blueGrey,
                        fontSize: 9.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AddressDropdown extends StatelessWidget {
  const _AddressDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final AddressOption? value;
  final List<AddressOption> items;
  final ValueChanged<AddressOption?> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: items.isEmpty
          ? null
          : () async {
              final selected = await showModalBottomSheet<AddressOption>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => _AddressSearchSheet(
                  title: label,
                  items: items,
                  selected: value,
                ),
              );
              if (selected != null) onChanged(selected);
            },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(
            fontSize: 12.5,
            color: Color(0xFF667085),
            fontWeight: FontWeight.w600,
          ),
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          prefixIcon: const Icon(Icons.place_outlined),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 40, minHeight: 40),
          suffixIcon: Icon(
            size: 18,
            Icons.search,
            color: items.isEmpty ? Colors.grey : Colors.blueGrey,
          ),
        ),
        child: Text(
          value?.name ?? (items.isEmpty ? 'No options' : '-- Select --'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            color: value == null ? Colors.grey.shade700 : null,
          ),
        ),
      ),
    );
  }
}

class _AddressSearchSheet extends StatefulWidget {
  const _AddressSearchSheet({
    required this.title,
    required this.items,
    required this.selected,
  });

  final String title;
  final List<AddressOption> items;
  final AddressOption? selected;

  @override
  State<_AddressSearchSheet> createState() => _AddressSearchSheetState();
}

class _AddressSearchSheetState extends State<_AddressSearchSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final query = _search.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.items
        : widget.items
            .where((item) => item.name.toLowerCase().contains(query))
            .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select ${widget.title}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                autofocus: true,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'Search',
                  hintStyle: TextStyle(fontSize: 14),
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  prefixIcon: Icon(Icons.search),
                  prefixIconConstraints:
                      BoxConstraints(minWidth: 40, minHeight: 40),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('No matching address'))
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final selected = widget.selected?.code == item.code;
                          return ListTile(
                            title: Text(item.name),
                            trailing: selected
                                ? Icon(Icons.check,
                                    color:
                                        Theme.of(context).colorScheme.primary)
                                : null,
                            onTap: () => Navigator.of(context).pop(item),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExistingLoanFileTile extends StatelessWidget {
  const _ExistingLoanFileTile({
    required this.file,
    required this.markedForRemoval,
    required this.onOpen,
    required this.onToggleRemove,
  });

  final LoanFileModel file;
  final bool markedForRemoval;
  final VoidCallback onOpen;
  final VoidCallback? onToggleRemove;

  @override
  Widget build(BuildContext context) {
    final title = file.originalName.trim().isEmpty
        ? _labelForCategory(file.category)
        : file.originalName.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: markedForRemoval ? Colors.red.shade50 : const Color(0xFFF7F9FC),
        border: Border.all(
          color:
              markedForRemoval ? Colors.red.shade200 : Colors.blueGrey.shade100,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListTile(
        dense: true,
        leading: Icon(
          file.isImage ? Icons.image_outlined : Icons.attach_file,
          color: markedForRemoval ? Colors.red.shade700 : Colors.blueGrey,
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            decoration: markedForRemoval ? TextDecoration.lineThrough : null,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          markedForRemoval
              ? 'Will be removed when you save'
              : _labelForCategory(file.category),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: markedForRemoval ? null : onOpen,
        trailing: TextButton(
          onPressed: onToggleRemove,
          child: Text(markedForRemoval ? 'Undo' : 'Remove'),
        ),
      ),
    );
  }

  static String _labelForCategory(String category) {
    final value = category.trim();
    if (value.isEmpty) return 'Document';
    return value
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) => safeTitleCase(part))
        .join(' ');
  }
}

class _AddFileTile extends StatelessWidget {
  const _AddFileTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final borderColor = Colors.blueGrey.shade200;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 132,
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.blueGrey.shade50,
          border: Border.all(color: borderColor, width: 1.2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: colorScheme.primaryContainer,
              child: Icon(Icons.add, color: colorScheme.primary, size: 18),
            ),
            const SizedBox(width: 8),
            const Text(
              'Add File',
              style: TextStyle(
                color: Colors.blueGrey,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentAttachment {
  const _DocumentAttachment({
    required this.name,
    required this.path,
    required this.dataUri,
    required this.bytes,
  });

  final String name;
  final String path;
  final String dataUri;
  final int bytes;

  String get sizeLabel {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  static Future<_DocumentAttachment> fromPath(String path,
      {required String label}) async {
    final file = File(path);
    final bytes = await file.readAsBytes();
    final name = label.trim().isNotEmpty
        ? label.trim()
        : path.split(Platform.pathSeparator).last;
    final mimeType = _mimeTypeForPath(path);
    return _DocumentAttachment(
      name: name,
      path: path,
      dataUri: 'data:$mimeType;base64,${base64Encode(bytes)}',
      bytes: bytes.length,
    );
  }

  factory _DocumentAttachment.fromBytes(
    List<int> bytes, {
    required String path,
    required String label,
    required String mimeType,
  }) {
    final name = label.trim().isNotEmpty
        ? label.trim()
        : path.split(Platform.pathSeparator).last;
    return _DocumentAttachment(
      name: name,
      path: path,
      dataUri: 'data:$mimeType;base64,${base64Encode(bytes)}',
      bytes: bytes.length,
    );
  }

  static String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.txt')) return 'text/plain';
    if (lower.endsWith('.csv')) return 'text/csv';
    return 'image/jpeg';
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.children,
    this.compact = false,
  });

  final String title;
  final List<Widget> children;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.only(bottom: compact ? 8 : 10),
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.blueGrey.shade50),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 9 : 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _sectionIcon(title),
                  color: Colors.blueGrey,
                  size: compact ? 16 : 18,
                ),
                SizedBox(width: compact ? 6 : 7),
                Text(
                  title,
                  style: TextStyle(
                    color: const Color(0xFF7A8699),
                    fontSize: compact ? 12.5 : 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 7 : 12),
            ...children,
          ],
        ),
      ),
    );
  }

  IconData _sectionIcon(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('customer')) return Icons.person_add_alt_1_outlined;
    if (lower.contains('document')) return Icons.attach_file;
    if (lower.contains('invoice')) return Icons.receipt_long_outlined;
    if (lower.contains('product')) return Icons.inventory_2_outlined;
    if (lower.contains('term')) return Icons.percent;
    if (lower.contains('review')) return Icons.fact_check_outlined;
    return Icons.circle_outlined;
  }
}

class _DateField extends StatelessWidget {
  const _DateField(
      {required this.label, required this.controller, required this.onTap});

  final String label;
  final TextEditingController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      onTap: onTap,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontSize: 12.5,
          color: Color(0xFF667085),
          fontWeight: FontWeight.w600,
        ),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        prefixIcon: const Icon(Icons.event_outlined),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 40, minHeight: 40),
      ),
      validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
    );
  }
}

class _DropdownField<T> extends StatelessWidget {
  const _DropdownField({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T value) itemLabel;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      style: const TextStyle(fontSize: 14, color: Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontSize: 12.5,
          color: Color(0xFF667085),
          fontWeight: FontWeight.w600,
        ),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      items: items
          .map((e) => DropdownMenuItem<T>(value: e, child: Text(itemLabel(e))))
          .toList(),
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}

class _SchedulePreviewList extends StatelessWidget {
  const _SchedulePreviewList({required this.schedule, required this.currency});

  final List<LoanSchedulePreview> schedule;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final total = schedule.fold<double>(0, (sum, row) => sum + row.total);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Schedule total: ${AppFormatters.formatMoney(total, currency)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ...schedule.take(12).map(
                  (row) => ListTile(
                    dense: true,
                    title: Text(
                        '#${row.scheduleNo}  ${AppFormatters.formatDate(row.dueDate)}'),
                    subtitle: Text(
                      'Principal ${AppFormatters.formatMoney(row.principal, currency)} + Interest ${AppFormatters.formatMoney(row.interest, currency)}',
                    ),
                    trailing:
                        Text(AppFormatters.formatMoney(row.total, currency)),
                  ),
                ),
            if (schedule.length > 12)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text('+${schedule.length - 12} more payments',
                    style: const TextStyle(color: Colors.grey)),
              ),
          ],
        ),
      ),
    );
  }
}
