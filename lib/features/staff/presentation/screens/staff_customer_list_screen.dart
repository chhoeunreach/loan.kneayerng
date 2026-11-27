import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../core/widgets/customer_card.dart';
import '../../../../features/customer/domain/models/loan_model.dart';
import '../../../../providers/staff_providers.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../data/staff_loan_repository.dart';

class StaffCustomerListScreen extends StatelessWidget {
  const StaffCustomerListScreen({super.key, this.lateOnly = false});

  final bool lateOnly;

  @override
  Widget build(BuildContext context) {
    if (lateOnly) {
      return const _LateLoansListScreen();
    }

    final StaffCustomersProvider? allProvider =
        lateOnly ? null : context.watch<StaffCustomersProvider>();
    final StaffLateCustomersProvider? lateProvider =
        lateOnly ? context.watch<StaffLateCustomersProvider>() : null;
    final provider = lateProvider ?? allProvider!;

    return Scaffold(
      appBar: AppBar(
        title: Text(lateOnly ? 'Late Customers' : 'Customer Management'),
        actions: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.search)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => provider.refresh(),
        child: Builder(
          builder: (context) {
            if (provider.loading && provider.data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (provider.error != null && provider.data == null) {
              return ErrorStateWidget(
                  message: provider.error!, onRetry: provider.refresh);
            }
            final customers = provider.data ?? const [];
            if (customers.isEmpty) {
              return EmptyStateWidget(
                  message: lateOnly
                      ? 'No late customers found'
                      : 'No customers found');
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: customers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final c = customers[index];
                final statusColor =
                    c.lateAmount > 0 ? Colors.red : Colors.green;
                return CustomerCard(
                  name: c.name,
                  phone: c.phone,
                  status: c.status.isEmpty
                      ? (c.lateAmount > 0 ? 'Late' : 'Active')
                      : c.status,
                  statusColor: statusColor,
                  onTap: c.id <= 0
                      ? null
                      : () => context.push(AppRoutes.staffCustomerDetail
                          .replaceAll(':id', c.id.toString())),
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: lateOnly
          ? null
          : FloatingActionButton(
              onPressed: () => context.push(AppRoutes.staffCustomerCreate),
              child: const Icon(Icons.add),
            ),
    );
  }
}

class _LateLoansListScreen extends StatefulWidget {
  const _LateLoansListScreen();

  @override
  State<_LateLoansListScreen> createState() => _LateLoansListScreenState();
}

class _LateLoansListScreenState extends State<_LateLoansListScreen> {
  bool _loading = true;
  String? _error;
  List<LoanModel> _loans = const [];
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loans = await context
          .read<StaffLoanRepository>()
          .getLoans(status: 'All', collectionDue: true);
      if (!mounted) return;
      final visible = loans.where(_isLateOrDueLoan).toList();
      setState(() => _loans = visible);
      _loadProfilePhotos(visible, generation);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadProfilePhotos(List<LoanModel> loans, int generation) async {
    final repository = context.read<StaffLoanRepository>();
    final missing = loans
        .where((loan) => loan.customerPhotoUrl.trim().isEmpty)
        .toList();
    const chunkSize = 8;
    for (var i = 0; i < missing.length; i += chunkSize) {
      if (!mounted || generation != _loadGeneration) return;
      final batch = missing.skip(i).take(chunkSize).toList();
      final updatedById =
          await repository.fetchMissingPhotosBatch(batch, concurrency: chunkSize);
      if (!mounted || generation != _loadGeneration) return;
      if (updatedById.isEmpty) continue;
      setState(() {
        _loans = _loans
            .map((item) => updatedById[item.id] ?? item)
            .toList();
      });
    }
  }

  bool _isLateOrDueLoan(LoanModel loan) {
    final status = loan.status.toLowerCase();
    if (status.contains('late') || status.contains('overdue')) return true;
    if (loan.overdueAmount > 0) return true;
    final dueDate = DateTime.tryParse(loan.nextDueDate.trim());
    if (dueDate == null) return true;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return dueOnly.isBefore(today) || dueOnly.isAtSameMomentAs(today);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text('Late Customers'),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Builder(
          builder: (context) {
            if (_loading && _loans.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            if (_error != null && _loans.isEmpty) {
              return ErrorStateWidget(message: _error!, onRetry: _load);
            }
            if (_loans.isEmpty) {
              return const EmptyStateWidget(message: 'No late customers found');
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              itemCount: _loans.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                return _LateLoanCard(loan: _loans[index]);
              },
            );
          },
        ),
      ),
    );
  }
}

class _LateLoanCard extends StatelessWidget {
  const _LateLoanCard({required this.loan});

  final LoanModel loan;

  @override
  Widget build(BuildContext context) {
    final item = loan.items.isNotEmpty ? loan.items.first : null;
    final productText = _productText(item);
    final scheduleTotal = loan.durationMonths > loan.scheduleTotal
        ? loan.durationMonths
        : (loan.scheduleTotal <= 0 ? 1 : loan.scheduleTotal);
    final paidTotal = loan.schedulePaidTotal.clamp(0, scheduleTotal);
    final progress = paidTotal / scheduleTotal;
    final payoff =
        loan.payoffAmount > 0 ? loan.payoffAmount : loan.balanceAmount;
    final lateAmount =
        loan.overdueAmount > 0 ? loan.overdueAmount : loan.balanceAmount;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 5,
      shadowColor: Colors.black.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push(
          AppRoutes.staffLoanDetail.replaceAll(':id', loan.id.toString()),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      loan.loanNumber.isEmpty
                          ? 'Loan #${loan.id}'
                          : loan.loanNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  _LatePill(
                      label: safeTitleCase(loan.status, fallback: 'Late')),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LateCustomerAvatar(
                    name: loan.customerName,
                    photoUrl: loan.customerPhotoUrl,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _LateCustomerLines(
                      name: loan.customerName,
                      phone: loan.customerPhone,
                      payoffAmount: payoff,
                      currency: loan.currency,
                    ),
                  ),
                  const SizedBox(width: 10),
                  _LateProgressRing(
                    paid: paidTotal,
                    total: scheduleTotal,
                    progress: progress,
                  ),
                ],
              ),
              if (productText.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  productText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF344054),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: _LateInfoCell(
                      label: 'Late amount',
                      value: AppFormatters.formatMoney(
                        lateAmount,
                        loan.currency,
                      ),
                      color: const Color(0xFFD7373F),
                    ),
                  ),
                  Expanded(
                    child: _LateInfoCell(
                      label: 'Next due',
                      value: loan.nextDueDate.trim().isEmpty
                          ? '-'
                          : AppFormatters.formatDate(loan.nextDueDate),
                    ),
                  ),
                  Expanded(
                    child: _LateInfoCell(
                      label: 'Paid',
                      value: '$paidTotal of $scheduleTotal',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _productText(LoanItemModel? item) {
    if (item == null) return '';
    return [
      item.productName,
      if (item.color.isNotEmpty) item.color,
      if (item.storage.isNotEmpty) item.storage,
      if (item.imei.isNotEmpty) 'IMEI ${item.imei}',
      if (item.serialNumber.isNotEmpty && item.serialNumber != item.imei)
        'SN ${item.serialNumber}',
    ].where((value) => value.trim().isNotEmpty).join(' • ');
  }
}

class _LateCustomerLines extends StatelessWidget {
  const _LateCustomerLines({
    required this.name,
    required this.phone,
    required this.payoffAmount,
    required this.currency,
  });

  final String name;
  final String phone;
  final double payoffAmount;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final displayName = safeDisplayText(name, 'Unknown customer');
    final phoneText = phone.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            if (phoneText.isNotEmpty)
              Flexible(
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _callPhone(context, phoneText),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.call_outlined,
                        size: 14,
                        color: Color(0xFF1D7D8A),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          phoneText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF1D7D8A),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              const Text(
                'No phone',
                style: TextStyle(
                  color: Color(0xFF98A2B3),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Pay off ${AppFormatters.formatMoney(payoffAmount, currency)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF13751E),
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Future<void> _callPhone(BuildContext context, String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) {
      AppSnackBar.showError(context, 'Phone number is missing');
      return;
    }
    final opened = await launchUrl(
      Uri(scheme: 'tel', path: digits),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      AppSnackBar.showError(context, 'Unable to open phone dialer');
    }
  }
}

class _LateProgressRing extends StatelessWidget {
  const _LateProgressRing({
    required this.paid,
    required this.total,
    required this.progress,
  });

  final int paid;
  final int total;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final percent = (progress.clamp(0, 1) * 100).round();
    return SizedBox(
      width: 62,
      child: Column(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: CircularProgressIndicator(
                    value: progress.clamp(0, 1),
                    strokeWidth: 5,
                    backgroundColor: const Color(0xFFE3E8EF),
                    valueColor: const AlwaysStoppedAnimation(Color(0xFFD7373F)),
                  ),
                ),
                Text(
                  '$percent%',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '$paid/$total',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF667085),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _LateInfoCell extends StatelessWidget {
  const _LateInfoCell({
    required this.label,
    required this.value,
    this.color = const Color(0xFF344054),
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF667085),
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

class _LatePill extends StatelessWidget {
  const _LatePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFECEE),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6A6AB)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFFC92D36),
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _LateCustomerAvatar extends StatelessWidget {
  const _LateCustomerAvatar({
    required this.name,
    required this.photoUrl,
  });

  final String name;
  final String photoUrl;

  @override
  Widget build(BuildContext context) {
    final displayName = safeDisplayText(name, 'Unknown customer');
    final initial = safeInitial(displayName, fallback: 'U');
    return Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Theme.of(context).colorScheme.primaryContainer,
      ),
      child: AuthNetworkImage(
        url: photoUrl,
        width: 48,
        height: 48,
        memCacheWidth: 140,
        memCacheHeight: 140,
        showSpinner: false,
        fit: BoxFit.cover,
        fallback: _LateCustomerInitial(initial: initial),
      ),
    );
  }
}

class _LateCustomerInitial extends StatelessWidget {
  const _LateCustomerInitial({required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w900,
          fontSize: 14,
        ),
      ),
    );
  }
}
