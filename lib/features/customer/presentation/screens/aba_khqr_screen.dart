import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../data/repositories/payment_repository.dart';
import '../../domain/models/payment_submission_model.dart';

class AbaKhqrScreen extends StatefulWidget {
  const AbaKhqrScreen({
    super.key,
    this.loanId = 0,
    this.scheduleId,
    this.amount = 0,
    this.currency = 'USD',
    this.openProofSheetInitially = false,
  });

  final int loanId;
  final int? scheduleId;
  final double amount;
  final String currency;
  final bool openProofSheetInitially;

  @override
  State<AbaKhqrScreen> createState() => _AbaKhqrScreenState();
}

class _AbaKhqrScreenState extends State<AbaKhqrScreen> {
  final _picker = ImagePicker();
  PaymentSubmissionModel? _submission;
  bool _loading = false;
  String? _error;
  Timer? _statusTimer;
  Timer? _countdownTimer;
  Duration _remaining = const Duration(minutes: 15);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.loanId > 0 && widget.amount > 0) {
        await _generateKhqr();
      }
      if (widget.openProofSheetInitially && mounted) {
        await _openProofUploadSheet();
      }
    });
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _generateKhqr() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await context.read<PaymentRepository>().generateKhqr(
            loanId: widget.loanId,
            scheduleId: widget.scheduleId,
            amount: widget.amount,
            currency: widget.currency,
          );
      if (!mounted) return;
      setState(() => _submission = result);
      _startTimers(result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startTimers(PaymentSubmissionModel sub) {
    _statusTimer?.cancel();
    _countdownTimer?.cancel();

    final expiry = DateTime.tryParse(sub.expiresAt);
    if (expiry != null) {
      final diff = expiry.difference(DateTime.now());
      _remaining = diff.isNegative ? Duration.zero : diff;
    } else {
      _remaining = const Duration(minutes: 15);
    }

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining.inSeconds <= 1) {
        setState(() => _remaining = Duration.zero);
        _countdownTimer?.cancel();
        return;
      }
      setState(() => _remaining -= const Duration(seconds: 1));
    });

    _statusTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (!mounted || _submission == null) return;
      try {
        final latest = await context
            .read<PaymentRepository>()
            .getKhqrStatus(_submission!.referenceNo);
        if (!mounted) return;
        setState(() => _submission = latest);
        if (latest.isPaid) {
          _statusTimer?.cancel();
          _countdownTimer?.cancel();
          AppSnackBar.showSuccess(context, 'Payment received successfully!');
        }
      } catch (_) {}
    });
  }

  Future<void> _openAbaMobile() async {
    final uri = Uri.parse('abamobilebank://');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      AppSnackBar.showError(
        context,
        'ABA Mobile app could not be opened. Please scan or upload slip.',
      );
    }
  }

  Future<void> _openProofUploadSheet() async {
    final loanIdController = TextEditingController(
      text: widget.loanId > 0 ? widget.loanId.toString() : '',
    );
    final amountController = TextEditingController(
      text: widget.amount > 0 ? widget.amount.toStringAsFixed(2) : '',
    );
    final bankController = TextEditingController(text: 'ABA Bank');
    final refController = TextEditingController();
    final noteController = TextEditingController();
    File? selectedFile;
    bool submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Upload Payment Proof',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (widget.loanId <= 0)
                  TextField(
                    controller: loanIdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Loan ID',
                      border: OutlineInputBorder(),
                    ),
                  ),
                if (widget.loanId <= 0) const SizedBox(height: 10),
                TextField(
                  controller: amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Amount (${widget.currency})',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bankController,
                  decoration: const InputDecoration(
                    labelText: 'Bank Name (ABA / ACLEDA / Wing)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: refController,
                  decoration: const InputDecoration(
                    labelText: 'Transfer Reference (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await _picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 85,
                    );
                    if (picked != null) {
                      setSheetState(() => selectedFile = File(picked.path));
                    }
                  },
                  icon: const Icon(Icons.image_outlined),
                  label: Text(
                    selectedFile == null
                        ? 'Choose Transfer Slip Image'
                        : 'Selected: ${selectedFile!.path.split('/').last}',
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          final loanId =
                              int.tryParse(loanIdController.text.trim()) ??
                                  widget.loanId;
                          final amount =
                              double.tryParse(amountController.text.trim()) ??
                                  0;
                          if (loanId <= 0 || amount <= 0 || selectedFile == null) {
                            AppSnackBar.showError(
                              context,
                              'Please enter loan, amount, and choose a slip image.',
                            );
                            return;
                          }
                          setSheetState(() => submitting = true);
                          try {
                            final submitted = await context
                                .read<PaymentRepository>()
                                .submitPaymentProof(
                                  loanId: loanId,
                                  scheduleId: widget.scheduleId,
                                  amount: amount,
                                  currency: widget.currency,
                                  proofFile: selectedFile!,
                                  bankName: bankController.text,
                                  transactionRef: refController.text,
                                  note: noteController.text,
                                );
                            if (!mounted) return;
                            setState(() => _submission = submitted);
                            if (ctx.mounted) Navigator.pop(ctx);
                            AppSnackBar.showSuccess(
                              context,
                              'Payment proof uploaded for staff approval.',
                            );
                          } catch (e) {
                            if (mounted) {
                              AppSnackBar.showError(
                                  context, extractApiMessage(e));
                            }
                          } finally {
                            if (ctx.mounted) {
                              setSheetState(() => submitting = false);
                            }
                          }
                        },
                  child: Text(submitting ? 'Uploading...' : 'Submit Proof'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final sub = _submission;
    final displayAmount = sub?.amount ?? widget.amount;
    final displayCurrency = sub?.currency ?? widget.currency;

    return Scaffold(
      appBar: AppBar(
        title: const Text('KHQR & Payment'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Text(
              'Scan to Pay',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              displayAmount > 0
                  ? 'Total Amount: ${AppFormatters.formatMoney(displayAmount, displayCurrency)}'
                  : 'Select a loan installment or upload transfer proof',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 24),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              )
            else if (_error != null)
              Column(
                children: [
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: widget.loanId > 0 ? _generateKhqr : null,
                    child: const Text('Retry KHQR'),
                  ),
                ],
              )
            else if (sub != null && sub.isPaid)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.check_circle,
                        color: Colors.green, size: 64),
                    const SizedBox(height: 12),
                    const Text(
                      'Payment Confirmed',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text('Reference: ${sub.referenceNo}'),
                  ],
                ),
              )
            else if (sub != null && sub.qrString.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(13),
                      blurRadius: 10,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: QrImageView(
                  data: sub.qrString,
                  version: QrVersions.auto,
                  size: 240.0,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Ref: ${sub.referenceNo}'),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: sub.referenceNo));
                      AppSnackBar.showSuccess(context, 'Reference copied');
                    },
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.timer_outlined, color: Colors.red),
                  const SizedBox(width: 8),
                  Text(
                    _remaining == Duration.zero
                        ? 'QR Expired'
                        : 'Valid for ${_formatDuration(_remaining)}',
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ] else if (sub != null && sub.paymentMethod == 'proof')
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.hourglass_top,
                        color: Colors.orange, size: 48),
                    const SizedBox(height: 10),
                    const Text(
                      'Proof Submitted — Pending Approval',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text('Reference: ${sub.referenceNo}'),
                  ],
                ),
              ),
            const SizedBox(height: 32),
            AppButton(
              text: 'Open ABA Mobile',
              onPressed: _openAbaMobile,
            ),
            const SizedBox(height: 14),
            AppButton(
              text: 'Upload Payment Proof',
              isOutlined: true,
              onPressed: _openProofUploadSheet,
            ),
          ],
        ),
      ),
    );
  }
}
