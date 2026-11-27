import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../../customer/data/repositories/payment_repository.dart';
import '../../../customer/domain/models/payment_submission_model.dart';

class StaffPaymentProofsScreen extends StatefulWidget {
  const StaffPaymentProofsScreen({super.key});

  @override
  State<StaffPaymentProofsScreen> createState() =>
      _StaffPaymentProofsScreenState();
}

class _StaffPaymentProofsScreenState extends State<StaffPaymentProofsScreen> {
  String _statusFilter = 'pending';
  bool _loading = false;
  String? _error;
  List<PaymentSubmissionModel> _items = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final locationId = context.read<AuthProvider>().activeLocationId;
      final items = await context
          .read<PaymentRepository>()
          .getStaffPaymentProofs(status: _statusFilter, locationId: locationId);
      if (!mounted) return;
      setState(() => _items = items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _review(PaymentSubmissionModel item, String decision) async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          decision == 'approve' ? 'Approve Payment' : 'Reject Payment',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ref: ${item.referenceNo}\nAmount: ${AppFormatters.formatMoney(item.amount, item.currency)}',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(
                labelText: 'Review note (optional)',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor:
                  decision == 'approve' ? Colors.green : Colors.red,
            ),
            child: Text(decision == 'approve' ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await context.read<PaymentRepository>().reviewPaymentProof(
            submissionId: item.id,
            decision: decision,
            reviewNote: noteController.text,
          );
      if (!mounted) return;
      AppSnackBar.showSuccess(
        context,
        decision == 'approve'
            ? 'Payment approved & posted'
            : 'Payment proof rejected',
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canApprove =
        context.watch<AuthProvider>().hasPermission('loan.payment.approve_proof');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment Proofs'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: ['pending', 'approved', 'rejected', 'paid']
                  .map(
                    (status) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(status.toUpperCase()),
                        selected: _statusFilter == status,
                        onSelected: (_) {
                          setState(() => _statusFilter = status);
                          _load();
                        },
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: _loading && _items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _items.isEmpty
                    ? ErrorStateWidget(message: _error!, onRetry: _load)
                    : _items.isEmpty
                        ? const EmptyStateWidget(
                            message: 'No payment submissions in this filter')
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: _items.length,
                              itemBuilder: (_, index) {
                                final item = _items[index];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              item.referenceNo,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            StatusBadge(
                                              text: item.status.toUpperCase(),
                                              color: item.isPaid
                                                  ? Colors.green
                                                  : item.status == 'rejected'
                                                      ? Colors.red
                                                      : Colors.orange,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Amount: ${AppFormatters.formatMoney(item.amount, item.currency)}',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          'Loan #${item.loanId} • Method: ${item.paymentMethod.toUpperCase()}',
                                          style: TextStyle(
                                              color: Colors.grey.shade700),
                                        ),
                                        if (item.bankName.isNotEmpty ||
                                            item.transactionRef.isNotEmpty)
                                          Text(
                                            'Bank: ${item.bankName} • Tx: ${item.transactionRef}',
                                            style: TextStyle(
                                                color: Colors.grey.shade700),
                                          ),
                                        if (item.proofFileUrl.isNotEmpty) ...[
                                          const SizedBox(height: 10),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: CachedNetworkImage(
                                              imageUrl: item.proofFileUrl,
                                              height: 170,
                                              width: double.infinity,
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                        ],
                                        if (canApprove &&
                                            item.status == 'pending' &&
                                            item.paymentMethod == 'proof') ...[
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: OutlinedButton.icon(
                                                  onPressed: () =>
                                                      _review(item, 'reject'),
                                                  icon: const Icon(Icons.close,
                                                      color: Colors.red),
                                                  label: const Text('Reject',
                                                      style: TextStyle(
                                                          color: Colors.red)),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: FilledButton.icon(
                                                  onPressed: () =>
                                                      _review(item, 'approve'),
                                                  icon: const Icon(Icons.check),
                                                  label: const Text('Approve'),
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor:
                                                        Colors.green,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
