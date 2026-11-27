import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/parsers.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../features/customer/domain/models/loan_model.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../data/staff_loan_repository.dart';

/// Opens the same collection flow used by the loans list, for contextual entry
/// points such as Telegram chat.
Future<bool> openCollectionPaymentForLoan(
    BuildContext context, int loanId) async {
  final repository = context.read<StaffLoanRepository>();
  try {
    final loan = await repository.getLoanDetail(loanId);
    if (!context.mounted) return false;
    final result = await showDialog<_CollectionPaymentResult>(
      context: context,
      builder: (_) => _CollectionPaymentDialog(loan: loan),
    );
    if (!context.mounted) return false;
    if (result == null) return false;
    if (result.totalAmount <= 0) {
      AppSnackBar.showError(context, 'Payment amount is required');
      return false;
    }
    if (loan.customerId <= 0) {
      AppSnackBar.showError(context, 'Loan customer is missing');
      return false;
    }
    await repository.receivePayment({
      'loan_id': loan.id,
      'customer_id': loan.customerId,
      'currency': loan.currency,
      'amount': result.totalAmount,
      'pay_off': result.payOff,
      if (result.selectedScheduleIds.isNotEmpty)
        'schedule_ids': result.selectedScheduleIds,
      'note': result.note,
      if (result.paymentDocs.isNotEmpty)
        'payment_docs': result.paymentDocs.map((doc) => doc.dataUri).toList(),
      'details': result.lines
          .map((line) => {
                'method': line.method,
                'amount': line.amount,
                'currency': loan.currency,
                'exchange_rate': 1,
                'transaction_no': line.reference,
              })
          .toList(),
    });
    if (!context.mounted) return true;
    AppSnackBar.showSuccess(context, 'Payment added');
    return true;
  } catch (e) {
    if (context.mounted) AppSnackBar.showError(context, extractApiMessage(e));
    return false;
  }
}

class StaffLoansScreen extends StatefulWidget {
  const StaffLoansScreen({super.key});

  @override
  State<StaffLoansScreen> createState() => _StaffLoansScreenState();
}

class _StaffLoansScreenState extends State<StaffLoansScreen> {
  static const _collectionDueFilter = 'collection_due';

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _status = 'All';
  bool _loading = true;
  String? _error;
  List<LoanModel> _loans = const [];
  final Set<int> _deletingLoanIds = {};
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final locationId = context.read<AuthProvider>().activeLocationId;
      final loans = await context.read<StaffLoanRepository>().getLoans(
            search: _searchController.text,
            status: _status == _collectionDueFilter ? 'All' : _status,
            collectionDue: _status == _collectionDueFilter,
            locationId: locationId,
          );
      if (!mounted) return;
      final visibleLoans = _status == _collectionDueFilter
          ? loans.where(_isCollectionDue).toList()
          : loans;
      setState(() => _loans = visibleLoans);
      unawaited(_loadProfilePhotos(visibleLoans, generation));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadProfilePhotos(
    List<LoanModel> loans,
    int generation,
  ) async {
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

  Future<void> _editLoan(LoanModel loan) async {
    final updated = await context.push<bool>(
      AppRoutes.staffLoanEdit.replaceAll(':id', loan.id.toString()),
    );
    if (mounted && updated == true) _load();
  }

  Future<void> _confirmDeleteLoan(LoanModel loan) async {
    final loanNumber =
        loan.loanNumber.isEmpty ? 'Loan #${loan.id}' : loan.loanNumber;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete loan?'),
        content: Text('Delete $loanNumber? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _deleteLoan(loan);
    }
  }

  Future<void> _receivePayment(LoanModel loan) async {
    final repository = context.read<StaffLoanRepository>();
    LoanModel detail;
    try {
      detail = await repository.getLoanDetail(loan.id);
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
      return;
    }
    if (!mounted) return;
    final result = await showDialog<_CollectionPaymentResult>(
      context: context,
      builder: (context) => _CollectionPaymentDialog(loan: detail),
    );
    if (result == null) return;
    if (!mounted) return;
    if (result.totalAmount <= 0) {
      AppSnackBar.showError(context, 'Payment amount is required');
      return;
    }
    if (detail.customerId <= 0) {
      AppSnackBar.showError(context, 'Loan customer is missing');
      return;
    }
    try {
      await repository.receivePayment({
        'loan_id': detail.id,
        'customer_id': detail.customerId,
        'currency': detail.currency,
        'amount': result.totalAmount,
        'pay_off': result.payOff,
        if (result.selectedScheduleIds.isNotEmpty)
          'schedule_ids': result.selectedScheduleIds,
        'note': result.note,
        if (result.paymentDocs.isNotEmpty)
          'payment_docs': result.paymentDocs.map((doc) => doc.dataUri).toList(),
        'details': result.lines
            .map(
              (line) => {
                'method': line.method,
                'amount': line.amount,
                'currency': detail.currency,
                'exchange_rate': 1,
                'transaction_no': line.reference,
              },
            )
            .toList(),
      });
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Payment added');
      _load();
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _printLoan(LoanModel loan) async {
    try {
      final fullLoan =
          await context.read<StaffLoanRepository>().getLoanDetail(loan.id);
      if (!mounted) return;
      context.push(AppRoutes.staffLoanPrint, extra: fullLoan);
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _connectTelegram(LoanModel loan) async {
    try {
      final result =
          await context.read<StaffLoanRepository>().createTelegramConnectLink(
                loan.id,
              );
      if (!mounted) return;
      if (result.connected) {
        AppSnackBar.showSuccess(context, 'Customer already connected');
        return;
      }
      if (result.link.isEmpty) {
        AppSnackBar.showError(context, 'Telegram link was not returned');
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Connect Telegram'),
          content: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Ask the customer to scan this QR code or use the link.',
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      width: 220,
                      height: 220,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: QrImageView(
                        data: result.link,
                        version: QrVersions.auto,
                        gapless: false,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: SelectableText(
                      result.link,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                  if (result.expiresAt.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Expires: ${AppFormatters.formatDateTime(result.expiresAt)}',
                      style:
                          const TextStyle(color: Colors.blueGrey, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: result.link));
                if (context.mounted) {
                  AppSnackBar.showSuccess(context, 'Link copied');
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy'),
            ),
            FilledButton.icon(
              onPressed: () async {
                final opened = await launchUrl(
                  Uri.parse(result.link),
                  mode: LaunchMode.externalApplication,
                );
                if (!opened && context.mounted) {
                  AppSnackBar.showError(context, 'Unable to open Telegram');
                }
              },
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _openTelegramChat(LoanModel loan) async {
    try {
      final result =
          await context.read<StaffLoanRepository>().createTelegramConnectLink(
                loan.id,
              );
      if (!mounted) return;
      if (result.link.isEmpty) {
        AppSnackBar.showError(context, 'Telegram link was not returned');
        return;
      }
      final opened = await launchUrl(
        Uri.parse(result.link),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        AppSnackBar.showError(context, 'Unable to open Telegram');
      }
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _deleteLoan(LoanModel loan) async {
    setState(() => _deletingLoanIds.add(loan.id));
    try {
      await context.read<StaffLoanRepository>().deleteLoan(loan.id);
      if (!mounted) return;
      setState(() {
        _loans = _loans.where((item) => item.id != loan.id).toList();
      });
      AppSnackBar.showSuccess(context, 'Loan deleted');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _deletingLoanIds.remove(loan.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text('Loans'),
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
      floatingActionButton: context.watch<AuthProvider>().hasPermission('loan.create')
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFFD8ECFF),
              foregroundColor: Colors.black,
              onPressed: () async {
                final created =
                    await context.push<bool>(AppRoutes.staffLoanCreate);
                if (created == true) _load();
              },
              icon: const Icon(Icons.add),
              label: const Text('Create'),
            )
          : null,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: BottomNavigationBar(
            currentIndex: 1,
            type: BottomNavigationBarType.fixed,
            selectedItemColor: const Color(0xFF1D7D8A),
            unselectedItemColor: const Color(0xFF667085),
            showUnselectedLabels: false,
            showSelectedLabels: true,
            onTap: (index) {
              if (index == 0) context.go(AppRoutes.staffDashboard);
              if (index == 2) context.push(AppRoutes.staffCalculate);
              if (index == 3) context.push(AppRoutes.staffChats);
              if (index == 4) context.push(AppRoutes.settings);
            },
            items: const [
              BottomNavigationBarItem(
                  icon: Icon(Icons.home_rounded), label: 'Home'),
              BottomNavigationBarItem(
                  icon: Icon(Icons.assignment), label: 'Loans'),
              BottomNavigationBarItem(
                  icon: Icon(Icons.calculate), label: 'Calculate'),
              BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'Chat'),
              BottomNavigationBarItem(
                  icon: Icon(Icons.settings), label: 'Settings'),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 10, 17, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search loan, customer, phone...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                          _load();
                        },
                        icon: const Icon(Icons.close),
                      ),
                filled: true,
                fillColor: const Color(0xFFE9EDF3),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: const BorderSide(color: Color(0xFF3BAED2)),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                setState(() {});
                _searchDebounce?.cancel();
                _searchDebounce =
                    Timer(const Duration(milliseconds: 400), _load);
              },
              onSubmitted: (_) => _load(),
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 17),
              children: [
                _StatusFilterChip(
                  label: 'All',
                  value: 'All',
                  selected: _status == 'All',
                  onSelected: _changeStatus,
                ),
                _StatusFilterChip(
                  label: 'Active',
                  value: 'active',
                  selected: _status == 'active',
                  onSelected: _changeStatus,
                ),
                _StatusFilterChip(
                  label: 'Pending',
                  value: _collectionDueFilter,
                  selected: _status == _collectionDueFilter,
                  onSelected: _changeStatus,
                ),
                _StatusFilterChip(
                  label: 'Overdue',
                  value: 'late',
                  selected: _status == 'late',
                  onSelected: _changeStatus,
                ),
                _StatusFilterChip(
                  label: 'Paid / Closed',
                  value: 'closed',
                  selected: _status == 'closed',
                  onSelected: _changeStatus,
                ),
              ],
            ),
          ),
          if (!_loading && _error == null && _loans.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_loans.length} ${_loans.length == 1 ? 'loan' : 'loans'}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF475467),
                    ),
                  ),
                  Text(
                    'Total Balance: ${AppFormatters.formatMoney(_loans.fold<double>(0, (sum, l) => sum + (l.payoffAmount > 0 ? l.payoffAmount : l.balanceAmount)), _loans.first.currency)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF13751E),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Builder(
              builder: (_) {
                if (_loading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (_error != null) {
                  return ErrorStateWidget(message: _error!, onRetry: _load);
                }
                if (_loans.isEmpty) {
                  return EmptyStateWidget(
                    message: _status == _collectionDueFilter
                        ? 'No payment due loans found'
                        : 'No loans found',
                  );
                }
                return RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(17, 8, 17, 110),
                    itemCount: _loans.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, index) {
                      final loan = _loans[index];
                      return _StaffLoanTile(
                        loan: loan,
                        deleting: _deletingLoanIds.contains(loan.id),
                        onEdit: () => _editLoan(loan),
                        onPay: () => _receivePayment(loan),
                        onPrint: () => _printLoan(loan),
                        onTelegramConnect: () => _connectTelegram(loan),
                        onTelegramMessage: () => _openTelegramChat(loan),
                        onDelete: () => _confirmDeleteLoan(loan),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _changeStatus(String value) {
    if (_status == value) return;
    setState(() => _status = value);
    _load();
  }

  bool _isCollectionDue(LoanModel loan) {
    if (loan.scheduleUnpaidTotal <= 0 && loan.balanceAmount <= 0) {
      return false;
    }
    final status = loan.status.toLowerCase();
    if (status == 'closed' || status == 'paid' || status == 'cancelled') {
      return false;
    }
    final dueDate = _parseDate(loan.nextDueDate);
    if (dueDate == null) return false;
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final dueOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return !dueOnly.isAfter(todayOnly);
  }

  DateTime? _parseDate(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final String value;
  final bool selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: const Color(0xFFD9EEFF),
        backgroundColor: Colors.white,
        side: BorderSide(
          color: selected ? const Color(0xFF2395BF) : const Color(0xFFD0D5DD),
        ),
        labelStyle: TextStyle(
          color: selected ? const Color(0xFF0F5F7C) : Colors.black,
          fontWeight: FontWeight.w700,
        ),
        onSelected: (_) => onSelected(value),
      ),
    );
  }
}

class _StaffLoanTile extends StatelessWidget {
  const _StaffLoanTile({
    required this.loan,
    required this.onEdit,
    required this.onPay,
    required this.onPrint,
    required this.onTelegramConnect,
    required this.onTelegramMessage,
    required this.onDelete,
    this.deleting = false,
  });

  final LoanModel loan;
  final VoidCallback onEdit;
  final VoidCallback onPay;
  final VoidCallback onPrint;
  final VoidCallback onTelegramConnect;
  final VoidCallback onTelegramMessage;
  final VoidCallback onDelete;
  final bool deleting;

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
          padding: const EdgeInsets.fromLTRB(20, 16, 18, 0),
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
                  _LoanStatusPill(loan.status),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: deleting
                        ? const Center(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : PopupMenuButton<_LoanAction>(
                            tooltip: 'Actions',
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.more_vert, size: 20),
                            onSelected: (action) {
                              switch (action) {
                                case _LoanAction.view:
                                  context.push(
                                    AppRoutes.staffLoanDetail.replaceAll(
                                      ':id',
                                      loan.id.toString(),
                                    ),
                                  );
                                case _LoanAction.edit:
                                  onEdit();
                                case _LoanAction.pay:
                                  onPay();
                                case _LoanAction.print:
                                  onPrint();
                                case _LoanAction.telegramConnect:
                                  onTelegramConnect();
                                case _LoanAction.telegramMessage:
                                  onTelegramMessage();
                                  break;
                                case _LoanAction.delete:
                                  onDelete();
                              }
                            },
                            itemBuilder: (context) {
                              final auth = context.read<AuthProvider>();
                              return [
                                const PopupMenuItem(
                                  value: _LoanAction.view,
                                  child: _LoanActionItem(
                                    icon: Icons.visibility_outlined,
                                    label: 'View',
                                  ),
                                ),
                                if (auth.hasPermission('loan.edit'))
                                  const PopupMenuItem(
                                    value: _LoanAction.edit,
                                    child: _LoanActionItem(
                                      icon: Icons.edit_outlined,
                                      label: 'Edit',
                                    ),
                                  ),
                                if (auth.hasPermission('loan.payment.receive'))
                                  const PopupMenuItem(
                                    value: _LoanAction.pay,
                                    child: _LoanActionItem(
                                      icon: Icons.add_card_outlined,
                                      label: 'Add Pay',
                                    ),
                                  ),
                                const PopupMenuItem(
                                  value: _LoanAction.print,
                                  child: _LoanActionItem(
                                    icon: Icons.print_outlined,
                                    label: 'Print Loan',
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: _LoanAction.telegramConnect,
                                  child: _LoanActionItem(
                                    icon: Icons.telegram,
                                    label: 'Connect Telegram',
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: _LoanAction.telegramMessage,
                                  child: _LoanActionItem(
                                    icon: Icons.open_in_new,
                                    label: 'Open Telegram Chat',
                                  ),
                                ),
                                if ((auth.session?.isOwnerOrAdmin ?? false) ||
                                    auth.hasPermission('loan.edit'))
                                  const PopupMenuItem(
                                    value: _LoanAction.delete,
                                    child: _LoanActionItem(
                                      icon: Icons.delete_outline,
                                      label: 'Delete',
                                      color: Colors.red,
                                    ),
                                  ),
                              ];
                            },
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CustomerAvatar(
                    name: loan.customerName,
                    photoUrl: loan.customerPhotoUrl,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CustomerAndProductLines(
                          customerName: loan.customerName,
                          phone: loan.customerPhone,
                          payoffAmount: payoff,
                          currency: loan.currency,
                          productText: '',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _CircularLoanProgress(
                    paid: paidTotal,
                    total: scheduleTotal,
                    progress: progress,
                  ),
                ],
              ),
              if (productText.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  productText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 14),
            ],
          ),
        ),
      ),
    );
  }

  String _productText(LoanItemModel? item) {
    if (item == null) return '';
    final detail = [
      item.productName,
      if (item.color.isNotEmpty) item.color,
      if (item.storage.isNotEmpty) item.storage,
      if (item.imei.isNotEmpty) 'IMEI ${item.imei}',
      if (item.serialNumber.isNotEmpty && item.serialNumber != item.imei)
        'SN ${item.serialNumber}',
    ].where((value) => value.trim().isNotEmpty).join(' • ');
    return detail;
  }
}

class _CircularLoanProgress extends StatelessWidget {
  const _CircularLoanProgress({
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
      width: 66,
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
                    valueColor: const AlwaysStoppedAnimation(Color(0xFF2FAD80)),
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

class _LoanStatusPill extends StatelessWidget {
  const _LoanStatusPill(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final label = safeDisplayText(status, 'Active');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE6E9F7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFB8BED5)),
      ),
      child: Text(
        safeTitleCase(label, fallback: 'Active'),
        style: const TextStyle(
          color: Color(0xFF44445F),
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CustomerAndProductLines extends StatelessWidget {
  const _CustomerAndProductLines({
    required this.customerName,
    required this.phone,
    required this.payoffAmount,
    required this.currency,
    required this.productText,
  });

  final String customerName;
  final String phone;
  final double payoffAmount;
  final String currency;
  final String productText;

  @override
  Widget build(BuildContext context) {
    final displayName =
        customerName.trim().isEmpty ? 'Unknown customer' : customerName.trim();
    final phoneText = phone.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (phoneText.isNotEmpty)
              Flexible(
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => _callPhone(context, phoneText),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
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
                ),
              )
            else
              const Text(
                'No phone',
                style: TextStyle(
                  color: Color(0xFF98A2B3),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(width: 8),
            Container(
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                color: Color(0xFFD0D5DD),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pay off ${AppFormatters.formatMoney(payoffAmount, currency)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF13751E),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        if (productText.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            productText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF344054),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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

class _CustomerAvatar extends StatelessWidget {
  const _CustomerAvatar({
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
      width: 46,
      height: 46,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Theme.of(context).colorScheme.primaryContainer,
      ),
      child: AuthNetworkImage(
        url: photoUrl,
        width: 46,
        height: 46,
        memCacheWidth: 140,
        memCacheHeight: 140,
        showSpinner: false,
        fit: BoxFit.cover,
        fallback: _CustomerInitial(initial: initial),
      ),
    );
  }
}

class _CustomerInitial extends StatelessWidget {
  const _CustomerInitial({required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _CollectionPaymentDialog extends StatefulWidget {
  const _CollectionPaymentDialog({required this.loan});

  final LoanModel loan;

  @override
  State<_CollectionPaymentDialog> createState() =>
      _CollectionPaymentDialogState();
}

class _CollectionPaymentDialogState extends State<_CollectionPaymentDialog> {
  late final List<PaymentScheduleModel> _payableSchedules;
  final Set<int> _selectedScheduleIds = {};
  final List<_PaymentLineDraft> _lines = [];
  final List<_PaymentDocAttachment> _paymentDocs = [];
  bool _payOff = false;

  @override
  void initState() {
    super.initState();
    _payableSchedules = widget.loan.schedules
        .where((schedule) =>
            schedule.balance > 0 &&
            !schedule.status.toLowerCase().contains('paid'))
        .toList();
    if (_payableSchedules.isNotEmpty) {
      _selectedScheduleIds.add(_payableSchedules.first.id);
    }
    _lines.add(_PaymentLineDraft(amount: _selectedAmount));
  }

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  double get _selectedAmount {
    if (_payOff) {
      return _payableSchedules.fold<double>(
        0,
        (total, schedule) => total + schedule.balance,
      );
    }
    return _payableSchedules
        .where((schedule) => _selectedScheduleIds.contains(schedule.id))
        .fold<double>(0, (total, schedule) => total + schedule.balance);
  }

  double get _totalPayment => _lines.fold<double>(
        0,
        (total, line) => total + parseDouble(line.amountController.text),
      );

  void _syncFirstLineAmount() {
    if (_lines.length == 1) {
      _lines.first.amountController.text = _numberText(_selectedAmount);
    }
  }

  void _togglePayOff(bool value) {
    setState(() {
      _payOff = value;
      _selectedScheduleIds
        ..clear()
        ..addAll(value ? _payableSchedules.map((e) => e.id) : const []);
      if (!value && _payableSchedules.isNotEmpty) {
        _selectedScheduleIds.add(_payableSchedules.first.id);
      }
      _syncFirstLineAmount();
    });
  }

  void _toggleSchedule(PaymentScheduleModel schedule, bool selected) {
    setState(() {
      _payOff = false;
      if (selected) {
        _selectedScheduleIds.add(schedule.id);
      } else {
        _selectedScheduleIds.remove(schedule.id);
      }
      _syncFirstLineAmount();
    });
  }

  void _addPaymentLine() {
    setState(() => _lines.add(_PaymentLineDraft()));
  }

  void _removePaymentLine(int index) {
    if (_lines.length == 1) return;
    setState(() => _lines.removeAt(index).dispose());
  }

  Future<void> _pickPaymentDoc() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Upload Photo'),
              onTap: () => Navigator.of(context).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('Upload File'),
              subtitle: const Text('PDF, image, text, or CSV'),
              onTap: () => Navigator.of(context).pop('file'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      if (source == 'camera') {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 95,
        );
        if (picked == null) return;
        final attachment = await _preparePaymentDocImage(
          picked,
          label: picked.name,
        );
        if (!mounted) return;
        setState(() => _paymentDocs.add(attachment));
        return;
      }

      if (source == 'gallery') {
        final picked = await ImagePicker().pickMultiImage(imageQuality: 95);
        if (picked.isEmpty) return;
        final attachments = <_PaymentDocAttachment>[];
        for (final image in picked) {
          attachments.add(
            await _preparePaymentDocImage(image, label: image.name),
          );
        }
        if (!mounted) return;
        setState(() => _paymentDocs.addAll(attachments));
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
          'csv',
        ],
      );
      final files = result?.files.where((file) => file.path != null).toList() ??
          const <PlatformFile>[];
      if (files.isEmpty) return;
      final attachments = <_PaymentDocAttachment>[];
      for (final file in files) {
        attachments.add(await _preparePaymentDocFile(file));
      }
      if (!mounted) return;
      setState(() => _paymentDocs.addAll(attachments));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add payment document: $e')),
      );
    }
  }

  Future<_PaymentDocAttachment> _preparePaymentDocImage(
    XFile picked, {
    required String label,
  }) async {
    final originalBytes = await picked.readAsBytes();
    return _compressedPaymentDocImage(originalBytes, label: label);
  }

  Future<_PaymentDocAttachment> _preparePaymentDocFile(
    PlatformFile file,
  ) async {
    final path = file.path!;
    if (!_isCompressibleImagePath(path)) {
      return _PaymentDocAttachment.fromPath(path, label: file.name);
    }

    final originalBytes = await File(path).readAsBytes();
    final baseName = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return _compressedPaymentDocImage(originalBytes, label: '$baseName.jpg');
  }

  Future<_PaymentDocAttachment> _compressedPaymentDocImage(
    Uint8List originalBytes, {
    required String label,
  }) async {
    final compressed = await FlutterImageCompress.compressWithList(
      originalBytes,
      quality: 78,
      minWidth: 900,
      minHeight: 900,
      format: CompressFormat.jpeg,
    );
    final dir = await getTemporaryDirectory();
    final displayName = label.trim().isNotEmpty ? label.trim() : 'payment.jpg';
    final baseName = displayName.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final safeName = baseName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final outputName = safeName.isEmpty ? 'payment_doc' : safeName;
    final outputFile = File(
      '${dir.path}/payment_${outputName}_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await outputFile.writeAsBytes(compressed, flush: true);
    return _PaymentDocAttachment.fromBytes(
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

  void _submit() {
    final selectedIds = _payOff
        ? _payableSchedules.map((e) => e.id).toList()
        : _selectedScheduleIds.toList();
    if (selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select payment month or Pay Off')),
      );
      return;
    }
    final lines = _lines
        .map((line) => _PaymentLineResult(
              method: line.method,
              amount: parseDouble(line.amountController.text),
              reference: line.referenceController.text.trim(),
            ))
        .where((line) => line.amount > 0)
        .toList();
    if (lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one payment amount')),
      );
      return;
    }
    final selectedLabels = _payableSchedules
        .where((schedule) => selectedIds.contains(schedule.id))
        .map((schedule) => schedule.scheduleNo.isEmpty
            ? schedule.dueDate
            : schedule.scheduleNo)
        .join(', ');
    Navigator.of(context).pop(
      _CollectionPaymentResult(
        selectedScheduleIds: selectedIds,
        lines: lines,
        payOff: _payOff,
        note: [
          if (_payOff) 'Pay off',
          if (selectedLabels.isNotEmpty) 'Schedules: $selectedLabels',
        ].join(' | '),
        paymentDocs: List.unmodifiable(_paymentDocs),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = widget.loan.currency;
    return AlertDialog(
      title: const Text('Collection Payment'),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Balance ${AppFormatters.formatMoney(widget.loan.balanceAmount, currency)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    'Pay ${AppFormatters.formatMoney(_totalPayment, currency)}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _payOff,
                onChanged: _togglePayOff,
                title: const Text('Pay off full balance'),
                subtitle: Text(AppFormatters.formatMoney(
                  _payableSchedules.fold<double>(
                    0,
                    (total, schedule) => total + schedule.balance,
                  ),
                  currency,
                )),
              ),
              const SizedBox(height: 8),
              const Text(
                'Pay month / time',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              if (_payableSchedules.isEmpty)
                const Text('No unpaid schedule found')
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 190),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _payableSchedules.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final schedule = _payableSchedules[index];
                      final selected =
                          _selectedScheduleIds.contains(schedule.id);
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: selected,
                        onChanged: _payOff
                            ? null
                            : (value) =>
                                _toggleSchedule(schedule, value ?? false),
                        title: Text(
                          schedule.scheduleNo.isEmpty
                              ? 'Payment ${index + 1}'
                              : schedule.scheduleNo,
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          '${AppFormatters.formatDate(schedule.dueDate)} • ${schedule.status}',
                        ),
                        secondary: Text(
                          AppFormatters.formatMoney(schedule.balance, currency),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Payment methods',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _addPaymentLine,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add'),
                  ),
                ],
              ),
              for (var i = 0; i < _lines.length; i++) ...[
                _PaymentLineEditor(
                  line: _lines[i],
                  canRemove: _lines.length > 1,
                  onChanged: () => setState(() {}),
                  onRemove: () => _removePaymentLine(i),
                ),
                if (i != _lines.length - 1) const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Payment Doc',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickPaymentDoc,
                    icon: const Icon(Icons.add_photo_alternate_outlined,
                        size: 16),
                    label: const Text('Add'),
                  ),
                ],
              ),
              if (_paymentDocs.isEmpty)
                const Text(
                  'Take photo, upload photo, or attach a file.',
                  style: TextStyle(color: Colors.blueGrey, fontSize: 12),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _paymentDocs.length; i++)
                      InputChip(
                        avatar: Icon(
                          _paymentDocs[i].isImage
                              ? Icons.image_outlined
                              : Icons.description_outlined,
                          size: 18,
                        ),
                        label: Text(
                          '${_paymentDocs[i].name} (${_paymentDocs[i].sizeLabel})',
                          overflow: TextOverflow.ellipsis,
                        ),
                        onDeleted: () =>
                            setState(() => _paymentDocs.removeAt(i)),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              Text(
                'Selected ${AppFormatters.formatMoney(_selectedAmount, currency)}',
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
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
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.add_card_outlined),
          label: const Text('Save Pay'),
        ),
      ],
    );
  }

  String _numberText(num value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }
}

class _PaymentLineEditor extends StatelessWidget {
  const _PaymentLineEditor({
    required this.line,
    required this.canRemove,
    required this.onChanged,
    required this.onRemove,
  });

  final _PaymentLineDraft line;
  final bool canRemove;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: line.method,
            decoration: const InputDecoration(labelText: 'Method'),
            items: const [
              DropdownMenuItem(value: 'cash', child: Text('Cash')),
              DropdownMenuItem(value: 'bank_transfer', child: Text('Bank')),
              DropdownMenuItem(value: 'aba', child: Text('ABA')),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (value) {
              if (value == null) return;
              line.method = value;
              onChanged();
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: line.amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount'),
            onChanged: (_) => onChanged(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: line.referenceController,
            decoration: const InputDecoration(labelText: 'Ref'),
          ),
        ),
        IconButton(
          tooltip: 'Remove',
          onPressed: canRemove ? onRemove : null,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }
}

class _PaymentLineDraft {
  _PaymentLineDraft({double amount = 0})
      : amountController = TextEditingController(
          text: amount > 0 ? _numberText(amount) : '',
        );

  String method = 'cash';
  final TextEditingController amountController;
  final TextEditingController referenceController = TextEditingController();

  void dispose() {
    amountController.dispose();
    referenceController.dispose();
  }

  static String _numberText(num value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }
}

class _PaymentLineResult {
  const _PaymentLineResult({
    required this.method,
    required this.amount,
    required this.reference,
  });

  final String method;
  final double amount;
  final String reference;
}

class _CollectionPaymentResult {
  const _CollectionPaymentResult({
    required this.selectedScheduleIds,
    required this.lines,
    required this.payOff,
    required this.note,
    required this.paymentDocs,
  });

  final List<int> selectedScheduleIds;
  final List<_PaymentLineResult> lines;
  final bool payOff;
  final String note;
  final List<_PaymentDocAttachment> paymentDocs;

  double get totalAmount =>
      lines.fold<double>(0, (total, line) => total + line.amount);
}

class _PaymentDocAttachment {
  const _PaymentDocAttachment({
    required this.name,
    required this.path,
    required this.dataUri,
    required this.bytes,
    required this.mimeType,
  });

  final String name;
  final String path;
  final String dataUri;
  final int bytes;
  final String mimeType;

  bool get isImage => mimeType.startsWith('image/');

  String get sizeLabel {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  static Future<_PaymentDocAttachment> fromPath(
    String path, {
    required String label,
  }) async {
    final file = File(path);
    final bytes = await file.readAsBytes();
    final name = label.trim().isNotEmpty
        ? label.trim()
        : path.split(Platform.pathSeparator).last;
    final mimeType = _mimeTypeForPath(path);
    return _PaymentDocAttachment(
      name: name,
      path: path,
      dataUri: 'data:$mimeType;base64,${base64Encode(bytes)}',
      bytes: bytes.length,
      mimeType: mimeType,
    );
  }

  factory _PaymentDocAttachment.fromBytes(
    List<int> bytes, {
    required String path,
    required String label,
    required String mimeType,
  }) {
    final name = label.trim().isNotEmpty
        ? label.trim()
        : path.split(Platform.pathSeparator).last;
    return _PaymentDocAttachment(
      name: name,
      path: path,
      dataUri: 'data:$mimeType;base64,${base64Encode(bytes)}',
      bytes: bytes.length,
      mimeType: mimeType,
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

enum _LoanAction {
  view,
  edit,
  pay,
  print,
  telegramConnect,
  telegramMessage,
  delete,
}

class _LoanActionItem extends StatelessWidget {
  const _LoanActionItem({
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? const Color(0xFF344054);
    return Row(
      children: [
        Icon(icon, size: 18, color: effectiveColor),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: effectiveColor)),
      ],
    );
  }
}
