import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_network_image.dart';
import '../../../../features/chat/domain/models/chat_channel.dart';
import '../../../../features/customer/domain/models/loan_model.dart';
import '../../../../features/location/data/location_request_repository.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/chat_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../data/staff_loan_repository.dart';
import 'staff_loans_screen.dart' show openCollectionPaymentForLoan;

class StaffLoanDetailScreen extends StatefulWidget {
  const StaffLoanDetailScreen({super.key, required this.loanId});

  final int loanId;

  @override
  State<StaffLoanDetailScreen> createState() => _StaffLoanDetailScreenState();
}

class _StaffLoanDetailScreenState extends State<StaffLoanDetailScreen> {
  bool _loading = true;
  String? _error;
  LoanModel? _loan;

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
      final loan = await context
          .read<StaffLoanRepository>()
          .getLoanDetail(widget.loanId);
      if (!mounted) return;
      setState(() => _loan = loan);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _callCustomer(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;
    final ok = await launchUrl(
      Uri(scheme: 'tel', path: digits),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      AppSnackBar.showError(context, 'Unable to open phone dialer');
    }
  }

  Future<void> _openLiveChat(LoanModel loan) async {
    if (loan.customerId <= 0) {
      AppSnackBar.showError(context, 'Customer ID is missing');
      return;
    }
    try {
      final chatProvider = context.read<ChatProvider>();
      final threadId = await chatProvider.createStaffChat(
        customerId: loan.customerId,
        loanId: loan.id,
        subject: loan.loanNumber.isEmpty ? 'Loan #${loan.id}' : loan.loanNumber,
      );
      if (!mounted) return;
      if (threadId == null || threadId <= 0) {
        AppSnackBar.showError(
            context, chatProvider.error ?? 'Failed to open chat');
        return;
      }
      context.push(
        AppRoutes.staffChatDetail.replaceAll(':id', threadId.toString()),
        extra: ChatChannel.live,
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _requestLocation(LoanModel loan) async {
    if (loan.customerId <= 0) {
      AppSnackBar.showError(context, 'Customer ID is missing');
      return;
    }
    try {
      final locationId = loan.businessLocationId > 0
          ? loan.businessLocationId
          : context.read<AuthProvider>().activeLocationId;
      final req =
          await context.read<LocationRequestRepository>().createStaffRequest(
                customerId: loan.customerId,
                locationId: locationId,
                loanId: loan.id,
                mode: 'live',
                durationMinutes: 15,
                reason: 'Loan ${loan.loanNumber} verification',
              );
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Location request sent to customer');
      context.push(
        AppRoutes.staffGps,
        extra: {
          'requestId': req.id,
          'customerName': loan.customerName,
        },
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan Detail'),
        actions: [
          if (_loan != null)
            IconButton(
              tooltip: 'Print PDF',
              onPressed: () =>
                  context.push(AppRoutes.staffLoanPrint, extra: _loan!),
              icon: const Icon(Icons.print_outlined),
            ),
        ],
      ),
      body: Builder(
        builder: (_) {
          if (_loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_error != null) {
            return ErrorStateWidget(message: _error!, onRetry: _load);
          }
          final loan = _loan;
          if (loan == null) {
            return const EmptyStateWidget(message: 'Loan not found');
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _LoanQuickActions(
                  loan: loan,
                  canReceivePayment: auth.hasPermission('loan.payment.receive'),
                  canChat: auth.hasPermission('loan.chat.reply'),
                  canRequestLocation:
                      auth.hasPermission('loan.location.request'),
                  onPay: () async {
                    final paid =
                        await openCollectionPaymentForLoan(context, loan.id);
                    if (paid && mounted) _load();
                  },
                  onCall: () => _callCustomer(loan.customerPhone),
                  onChat: () => _openLiveChat(loan),
                  onRequestLocation: () => _requestLocation(loan),
                ),
                const SizedBox(height: 12),
                _InfoCard(
                  title: loan.loanNumber,
                  rows: {
                    'Status': loan.status,
                    'Date': AppFormatters.formatDate(loan.loanDate),
                    if (loan.nextDueDate.isNotEmpty)
                      'Next Due': AppFormatters.formatDate(loan.nextDueDate),
                    'Principal': AppFormatters.formatMoney(
                        loan.principalAmount, loan.currency),
                    'Total': AppFormatters.formatMoney(
                        loan.totalPayable, loan.currency),
                    'Paid': AppFormatters.formatMoney(
                        loan.paidAmount, loan.currency),
                    'Balance': AppFormatters.formatMoney(
                        loan.balanceAmount, loan.currency),
                    if (loan.overdueAmount > 0)
                      'Overdue': AppFormatters.formatMoney(
                          loan.overdueAmount, loan.currency),
                  },
                ),
                const SizedBox(height: 12),
                _CustomerCard(loan: loan),
                const SizedBox(height: 12),
                _DocumentsCard(files: loan.files),
                const SizedBox(height: 12),
                _SectionList(
                  title: 'Items',
                  empty: 'No product items',
                  children: loan.items
                      .map((item) => ListTile(
                            leading: item.photoUrl.isEmpty
                                ? null
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: AuthNetworkImage(
                                        url: item.photoUrl,
                                        fallback: const Icon(
                                            Icons.inventory_2_outlined),
                                      ),
                                    ),
                                  ),
                            title: Text(item.productName),
                            subtitle: Text([item.imei, item.serialNumber]
                                .where((e) => e.isNotEmpty)
                                .join(' / ')),
                            trailing: Text(AppFormatters.formatMoney(
                                item.unitPrice, loan.currency)),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 12),
                _SectionList(
                  title: 'Schedule',
                  empty: 'No schedules',
                  children: loan.schedules
                      .map((s) => ListTile(
                            title: Text(
                                '${s.scheduleNo.isEmpty ? s.id : s.scheduleNo} - ${AppFormatters.formatDate(s.dueDate)}'),
                            subtitle: Text(s.status),
                            trailing: Text(AppFormatters.formatMoney(
                                s.balance, loan.currency)),
                          ))
                      .toList(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.loan});

  final LoanModel loan;

  @override
  Widget build(BuildContext context) {
    LoanFileModel? fileByCategory(String category) {
      for (final file in loan.files) {
        if (file.category == category) return file;
      }
      return null;
    }

    final profileFile = fileByCategory('customer_photo');
    final profile = (profileFile != null && profileFile.url.isNotEmpty)
        ? profileFile
        : (loan.customerPhotoUrl.trim().isNotEmpty
            ? LoanFileModel(
                id: 0,
                category: 'customer_photo',
                originalName: loan.customerName,
                mimeType: 'image/jpeg',
                url: loan.customerPhotoUrl.trim(),
              )
            : null);
    final idCard = fileByCategory('id_front');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Customer',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Row(
              children: [
                _ImagePreview(
                  file: profile,
                  fallbackIcon: Icons.person,
                  label: 'Profile',
                ),
                const SizedBox(width: 12),
                _ImagePreview(
                  file: idCard,
                  fallbackIcon: Icons.badge,
                  label: 'ID Card',
                ),
              ],
            ),
            const SizedBox(height: 12),
            _DetailRow(label: 'Name', value: loan.customerName),
            if (loan.customerKhmerName.isNotEmpty)
              _DetailRow(label: 'Khmer name', value: loan.customerKhmerName),
            if (loan.customerPhone.isNotEmpty)
              _DetailRow(label: 'Phone', value: loan.customerPhone),
            if (loan.customerIdCardNumber.isNotEmpty)
              _DetailRow(label: 'ID card', value: loan.customerIdCardNumber),
            if (loan.customerAddress.isNotEmpty)
              _DetailRow(label: 'Address', value: loan.customerAddress),
          ],
        ),
      ),
    );
  }
}

class _DocumentsCard extends StatelessWidget {
  const _DocumentsCard({required this.files});

  final List<LoanFileModel> files;

  @override
  Widget build(BuildContext context) {
    final docs = files
        .where((file) =>
            file.category == 'document' ||
            file.category == 'document_note' ||
            file.category == 'document_link')
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Documents',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (docs.isEmpty)
              const Text('No documents',
                  style: TextStyle(color: Colors.grey, fontSize: 13))
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: docs.map((file) => _FileChip(file: file)).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class _ImagePreview extends StatelessWidget {
  const _ImagePreview({
    required this.file,
    required this.fallbackIcon,
    required this.label,
  });

  final LoanFileModel? file;
  final IconData fallbackIcon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AspectRatio(
        aspectRatio: 1.4,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6FA),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE0E7F0)),
          ),
          child: file != null && file!.url.isNotEmpty && file!.isImage
              ? InkWell(
                  onTap: () => _showFullPhoto(context, file!),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AuthNetworkImage(
                        url: file!.url,
                        memCacheWidth: 480,
                        fit: BoxFit.cover,
                        fallback: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(fallbackIcon, color: Colors.grey.shade500),
                            const SizedBox(height: 6),
                            Text(label,
                                style: TextStyle(
                                    color: Colors.grey.shade600, fontSize: 12)),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.open_in_full,
                            color: Colors.white,
                            size: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(fallbackIcon, color: Colors.grey.shade500),
                    const SizedBox(height: 6),
                    Text(label,
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 12)),
                  ],
                ),
        ),
      ),
    );
  }
}

class _FileChip extends StatelessWidget {
  const _FileChip({required this.file});

  final LoanFileModel file;

  @override
  Widget build(BuildContext context) {
    if (file.isImage && file.url.isNotEmpty) {
      return SizedBox(
        width: 92,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: InkWell(
                onTap: () => _showFullPhoto(context, file),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AuthNetworkImage(
                        url: file.url,
                        memCacheWidth: 300,
                        fit: BoxFit.cover,
                        fallback: Container(
                          color: const Color(0xFFF3F6FA),
                          child: const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                      Positioned(
                        right: 5,
                        bottom: 5,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.open_in_full,
                            color: Colors.white,
                            size: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              file.originalName.isEmpty ? file.category : file.originalName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Container(
      width: 170,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE0E7F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.description_outlined, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              file.originalName.isEmpty ? file.category : file.originalName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

void _showFullPhoto(BuildContext context, LoanFileModel file) {
  final title = file.originalName.trim().isEmpty
      ? file.category.trim()
      : file.originalName.trim();
  showDialog<void>(
    context: context,
    barrierColor: Colors.black,
    builder: (context) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Center(
                  child: AuthNetworkImage(
                    url: file.url,
                    fit: BoxFit.contain,
                    fallback: const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white70,
                      size: 54,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 4,
              child: IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
            if (title.isNotEmpty)
              Positioned(
                left: 56,
                right: 16,
                top: 18,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(label,
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
          ),
          Expanded(
            child: Text(value,
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.rows});

  final String title;
  final Map<String, String> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const Divider(height: 24),
            for (final entry in rows.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                        child: Text(entry.key,
                            style: const TextStyle(color: Colors.grey))),
                    Text(entry.value,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionList extends StatelessWidget {
  const _SectionList(
      {required this.title, required this.empty, required this.children});

  final String title;
  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            if (children.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(empty, style: const TextStyle(color: Colors.grey)),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }
}

class _LoanQuickActions extends StatelessWidget {
  const _LoanQuickActions({
    required this.loan,
    required this.canReceivePayment,
    required this.canChat,
    required this.canRequestLocation,
    required this.onPay,
    required this.onCall,
    required this.onChat,
    required this.onRequestLocation,
  });

  final LoanModel loan;
  final bool canReceivePayment;
  final bool canChat;
  final bool canRequestLocation;
  final VoidCallback onPay;
  final VoidCallback onCall;
  final VoidCallback onChat;
  final VoidCallback onRequestLocation;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (canReceivePayment)
          FilledButton.icon(
            onPressed: onPay,
            icon: const Icon(Icons.add_card_outlined, size: 18),
            label: const Text('Add Pay'),
          ),
        if (loan.customerPhone.trim().isNotEmpty)
          OutlinedButton.icon(
            onPressed: onCall,
            icon: const Icon(Icons.call_outlined, size: 18),
            label: const Text('Call'),
          ),
        if (canChat)
          OutlinedButton.icon(
            onPressed: onChat,
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: const Text('Chat'),
          ),
        if (canRequestLocation)
          OutlinedButton.icon(
            onPressed: onRequestLocation,
            icon: const Icon(Icons.my_location, size: 18, color: Colors.red),
            label: const Text('Location'),
          ),
      ],
    );
  }
}
