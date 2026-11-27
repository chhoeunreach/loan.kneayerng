import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../providers/chat_provider.dart';
import '../../../../providers/customer_providers.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../../chat/domain/models/chat_channel.dart';
import '../../domain/models/loan_model.dart';

class CustomerLoanDetailScreen extends StatefulWidget {
  const CustomerLoanDetailScreen({super.key, required this.loanId});
  final int loanId;

  @override
  State<CustomerLoanDetailScreen> createState() => _CustomerLoanDetailScreenState();
}

class _CustomerLoanDetailScreenState extends State<CustomerLoanDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LoanDetailProvider>().setLoanId(widget.loanId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LoanDetailProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Loan Details')),
      body: RefreshIndicator(
        onRefresh: () => provider.refresh(),
        child: Builder(
          builder: (context) {
            if (provider.loading && provider.data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (provider.error != null && provider.data == null) {
              return ErrorStateWidget(message: provider.error!, onRetry: provider.refresh);
            }
            final loan = provider.data;
            if (loan == null) {
              return const EmptyStateWidget(message: 'No loan details');
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (provider.usingSampleData) SampleDataBanner(message: provider.warning),
                _buildSummaryCard(loan),
                const SizedBox(height: 24),
                _buildProductSection(loan.items),
                const SizedBox(height: 24),
                _buildScheduleSection(loan.schedules, loan.currency),
                const SizedBox(height: 24),
                _buildHistorySection(loan.payments, loan.currency),
                const SizedBox(height: 32),
                _buildActionButtons(context, loan),
                const SizedBox(height: 32),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummaryCard(LoanModel loan) {
    return Card(
      elevation: 0,
      color: Colors.blue.shade50,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loan.loanNumber, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    Text(
                      'Loan Date: ${AppFormatters.formatDate(loan.loanDate)}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
                StatusBadge(text: loan.status.toUpperCase(), color: Colors.blue),
              ],
            ),
            const Divider(height: 32),
            _buildSummaryRow('Total Payable', AppFormatters.formatMoney(loan.totalPayable, loan.currency)),
            _buildSummaryRow('Total Paid', AppFormatters.formatMoney(loan.paidAmount, loan.currency)),
            _buildSummaryRow(
              'Balance',
              AppFormatters.formatMoney(loan.balanceAmount, loan.currency),
              isBold: true,
              color: Colors.blue,
            ),
            if (loan.overdueAmount > 0)
              _buildSummaryRow('Overdue', AppFormatters.formatMoney(loan.overdueAmount, loan.currency), color: Colors.red),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 15)),
          Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: isBold ? FontWeight.bold : FontWeight.normal, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildProductSection(List<LoanItemModel> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Product / Item', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (items.isEmpty) const Text('No items found'),
        ...items.map(
          (item) => Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: ListTile(
              title: Text(item.productName, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('IMEI: ${item.imei}\nSKU: ${item.sku}'),
              trailing: Text(AppFormatters.formatMoney(item.unitPrice, 'USD')),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScheduleSection(List<PaymentScheduleModel> schedules, String currency) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Payment Schedule', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (schedules.isEmpty) const Text('No schedules found'),
        ...schedules.map(
          (s) {
            final isPaid = s.status.toLowerCase() == 'paid';
            final isOverdue = s.status.toLowerCase() == 'overdue';
            final badgeColor = isPaid
                ? Colors.green
                : isOverdue
                    ? Colors.red
                    : Colors.orange;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: badgeColor.withValues(alpha: 0.16),
                child: Text(
                  s.scheduleNo,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
              title: Text(AppFormatters.formatDate(s.dueDate),
                  style: const TextStyle(fontWeight: FontWeight.w500)),
              subtitle: Text(
                'Balance: ${AppFormatters.formatMoney(s.balance, currency)} • ${s.status.toUpperCase()}',
                style: TextStyle(color: isOverdue ? Colors.red : null),
              ),
              trailing: Text(
                AppFormatters.formatMoney(s.amount, currency),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isPaid
                      ? Colors.green
                      : isOverdue
                          ? Colors.red
                          : Colors.black,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildHistorySection(List<PaymentModel> payments, String currency) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Payment History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (payments.isEmpty) const Text('No history found'),
        ...payments.map(
          (p) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.receipt_long_outlined, color: Colors.blue),
            title: Text(p.receiptNumber, style: const TextStyle(fontWeight: FontWeight.w500)),
            subtitle: Text('${AppFormatters.formatDate(p.paymentDate)} • ${p.method}'),
            trailing: Text(
              AppFormatters.formatMoney(p.amount, currency),
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openLoanChat(BuildContext context, LoanModel loan) async {
    try {
      final chatProvider = context.read<ChatProvider>();
      final threadId = await chatProvider.createCustomerChat(
        loanId: loan.id,
        subject: 'Loan ${loan.loanNumber}',
      );
      if (!context.mounted) return;
      if (threadId == null || threadId <= 0) {
        AppSnackBar.showError(
          context,
          chatProvider.error ?? 'Failed to open chat',
        );
        return;
      }
      context.push(
        '/customer/chats/$threadId',
        extra: ChatChannel.live,
      );
    } catch (e) {
      if (!context.mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Widget _buildActionButtons(BuildContext context, LoanModel loan) {
    PaymentScheduleModel? nextSchedule;
    for (final s in loan.schedules) {
      if (s.status.toLowerCase() != 'paid' && s.balance > 0) {
        nextSchedule = s;
        break;
      }
    }
    final payAmount = nextSchedule != null && nextSchedule.balance > 0
        ? nextSchedule.balance
        : loan.balanceAmount;
    final paymentArgs = <String, dynamic>{
      'loanId': loan.id,
      if (nextSchedule != null) 'scheduleId': nextSchedule.id,
      'amount': payAmount,
      'currency': loan.currency,
    };

    return Column(
      children: [
        AppButton(
          text: 'Pay Now (KHQR)',
          onPressed: () =>
              context.push(AppRoutes.customerKhqr, extra: paymentArgs),
        ),
        const SizedBox(height: 12),
        AppButton(
          text: 'Upload Payment Proof',
          isOutlined: true,
          onPressed: () =>
              context.push(AppRoutes.customerPay, extra: paymentArgs),
        ),
        const SizedBox(height: 12),
        AppButton(
          text: 'Chat Staff About This Loan',
          isOutlined: true,
          onPressed: () => _openLoanChat(context, loan),
        ),
      ],
    );
  }
}
