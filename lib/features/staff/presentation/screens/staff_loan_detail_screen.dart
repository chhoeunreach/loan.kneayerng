import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../features/customer/domain/models/loan_model.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../data/staff_loan_repository.dart';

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Loan Detail')),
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
                _InfoCard(
                  title: loan.loanNumber,
                  rows: {
                    'Status': loan.status,
                    'Date': AppFormatters.formatDate(loan.loanDate),
                    'Principal': AppFormatters.formatMoney(
                        loan.principalAmount, loan.currency),
                    'Total': AppFormatters.formatMoney(
                        loan.totalPayable, loan.currency),
                    'Paid': AppFormatters.formatMoney(
                        loan.paidAmount, loan.currency),
                    'Balance': AppFormatters.formatMoney(
                        loan.balanceAmount, loan.currency),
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

    final profile = fileByCategory('customer_photo');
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
                      Image.network(file!.url, fit: BoxFit.cover),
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
                      Image.network(file.url, fit: BoxFit.cover),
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
                  child: Image.network(
                    file.url,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const CircularProgressIndicator(
                        color: Colors.white,
                      );
                    },
                    errorBuilder: (_, __, ___) => const Icon(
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
