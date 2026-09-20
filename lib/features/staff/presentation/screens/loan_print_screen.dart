import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../../../features/customer/domain/models/loan_model.dart';
import '../../data/staff_loan_repository.dart';

class LoanPrintScreen extends StatefulWidget {
  const LoanPrintScreen({super.key, required this.loan});

  final LoanModel loan;

  @override
  State<LoanPrintScreen> createState() => _LoanPrintScreenState();
}

class _LoanPrintScreenState extends State<LoanPrintScreen> {
  bool _printing = false;
  late final Future<Uint8List> _pdfFuture;

  LoanModel get _loan => widget.loan;

  @override
  void initState() {
    super.initState();
    _pdfFuture = _buildPdf();
  }

  Future<void> _print() async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final pdfBytes = await _pdfFuture;
      if (!mounted) return;
      await Printing.layoutPdf(
        name: 'Loan ${_loan.loanNumber}',
        onLayout: (_) async => pdfBytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Print failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<Uint8List> _buildPdf() async {
    final serverPdf = await context
        .read<StaffLoanRepository>()
        .downloadLoanPrintPdf(_loan.id);
    if (serverPdf.isEmpty) {
      throw StateError('Server returned an empty loan print PDF.');
    }
    return serverPdf;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE9EEF3),
      appBar: AppBar(
        title: Text('Print ${_loan.loanNumber}'),
        actions: [
          IconButton(
            tooltip: 'Print',
            onPressed: _printing ? null : _print,
            icon: _printing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.print),
          ),
        ],
      ),
      body: FutureBuilder<Uint8List>(
        future: _pdfFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _PrintError(message: snapshot.error.toString());
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final pdfBytes = snapshot.data!;
          return PdfPreview(
            build: (_) async => pdfBytes,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            allowSharing: true,
            allowPrinting: true,
            initialPageFormat: PdfPageFormat.a4,
            pdfFileName: 'Loan ${_loan.loanNumber}.pdf',
            padding: const EdgeInsets.all(10),
          );
        },
      ),
    );
  }
}

class _PrintError extends StatelessWidget {
  const _PrintError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 42, color: Colors.red),
            const SizedBox(height: 12),
            const Text(
              'Print preview failed',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}
