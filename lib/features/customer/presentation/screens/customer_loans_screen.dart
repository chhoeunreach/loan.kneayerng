import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../providers/customer_providers.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../domain/models/loan_model.dart';

class CustomerLoansScreen extends StatefulWidget {
  const CustomerLoansScreen({super.key});

  @override
  State<CustomerLoansScreen> createState() => _CustomerLoansScreenState();
}

class _CustomerLoansScreenState extends State<CustomerLoansScreen> {
  String _searchQuery = '';
  String _selectedStatus = 'All';

  final List<String> _statuses = ['All', 'Active', 'Late', 'Completed', 'Cancelled'];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CustomerLoansProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Loans'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(110),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search loan no, product, IMEI...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    contentPadding: const EdgeInsets.all(8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: _statuses.map((status) {
                    final isSelected = _selectedStatus == status;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilterChip(
                        label: Text(status),
                        selected: isSelected,
                        onSelected: (v) => setState(() => _selectedStatus = status),
                        selectedColor: Colors.blue.shade100,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.blue.shade900 : Colors.black,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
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
            final loans = provider.data ?? const <LoanModel>[];

            final filtered = loans.where((loan) {
              final matchStatus =
                  _selectedStatus == 'All' || loan.status.toLowerCase() == _selectedStatus.toLowerCase();
              final query = _searchQuery.toLowerCase();
              final matchQuery = loan.loanNumber.toLowerCase().contains(query) ||
                  loan.items.any(
                    (item) => item.productName.toLowerCase().contains(query) || item.imei.toLowerCase().contains(query),
                  );
              return matchStatus && matchQuery;
            }).toList();

            if (filtered.isEmpty) {
              return const EmptyStateWidget(message: 'No loans found');
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _LoanListItem(loan: filtered[index]),
            );
          },
        ),
      ),
    );
  }
}

class _LoanListItem extends StatelessWidget {
  const _LoanListItem({required this.loan});
  final LoanModel loan;

  @override
  Widget build(BuildContext context) {
    final product = loan.items.isNotEmpty ? loan.items.first.productName : 'N/A';
    final progress = loan.totalPayable > 0 ? loan.paidAmount / loan.totalPayable : 0.0;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: InkWell(
        onTap: () => context.push(AppRoutes.customerLoanDetail.replaceAll(':id', loan.id.toString())),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    loan.loanNumber,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  StatusBadge(text: loan.status.toUpperCase(), color: _getStatusColor(loan.status)),
                ],
              ),
              const Divider(height: 24),
              Text(product, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              if (loan.items.isNotEmpty && loan.items.first.imei.isNotEmpty)
                Text(
                  'IMEI: ${loan.items.first.imei}',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildMiniDetail('Payable', AppFormatters.formatMoney(loan.totalPayable, loan.currency)),
                  _buildMiniDetail('Balance', AppFormatters.formatMoney(loan.balanceAmount, loan.currency), isPrimary: true),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: progress,
                backgroundColor: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(4),
                minHeight: 8,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Next: ${AppFormatters.formatDate(loan.nextDueDate)}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}% Paid',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniDetail(String label, String value, {bool isPrimary = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isPrimary ? Colors.blue : Colors.black),
        ),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return Colors.green;
      case 'late':
      case 'overdue':
        return Colors.red;
      case 'completed':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }
}

