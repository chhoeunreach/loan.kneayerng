import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../../../core/utils/app_formatters.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../data/staff_loan_repository.dart';
import '../../../customer/domain/models/loan_model.dart';

class StaffCollectionVisitScreen extends StatefulWidget {
  const StaffCollectionVisitScreen({super.key});

  @override
  State<StaffCollectionVisitScreen> createState() =>
      _StaffCollectionVisitScreenState();
}

class _StaffCollectionVisitScreenState
    extends State<StaffCollectionVisitScreen> {
  final _noteController = TextEditingController();
  List<LoanModel> _loans = const [];
  LoanModel? _selectedLoan;
  String _result = 'pending';
  Position? _position;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadLoans());
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadLoans() async {
    try {
      final loans = await context.read<StaffLoanRepository>().getLoans(
            status: 'active',
          );
      if (!mounted) return;
      setState(() {
        _loans = loans;
        _selectedLoan = loans.isEmpty ? null : loans.first;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _getLocation() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location permission is required')),
        );
      }
      return;
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    if (mounted) setState(() => _position = position);
  }

  Future<void> _save() async {
    final loan = _selectedLoan;
    if (loan == null || loan.customerId <= 0) return;
    setState(() => _saving = true);
    try {
      await context.read<StaffLoanRepository>().createCollectionVisit({
        'loan_id': loan.id,
        'customer_id': loan.customerId,
        'result': _result,
        'note': _noteController.text.trim(),
        if (_position != null) ...{
          'latitude': _position!.latitude,
          'longitude': _position!.longitude,
        },
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Collection visit saved')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Collection Visit')),
      body: Builder(
        builder: (context) {
          if (_loading) return const Center(child: CircularProgressIndicator());
          if (_error != null) {
            return ErrorStateWidget(message: _error!, onRetry: _loadLoans);
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<LoanModel>(
                initialValue: _selectedLoan,
                decoration: const InputDecoration(
                  labelText: 'Loan / customer',
                  border: OutlineInputBorder(),
                ),
                items: _loans
                    .map((loan) => DropdownMenuItem(
                          value: loan,
                          child: Text(
                            '${loan.loanNumber} • ${loan.customerName}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (loan) => setState(() => _selectedLoan = loan),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _result,
                decoration: const InputDecoration(
                  labelText: 'Visit result',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'pending', child: Text('Pending')),
                  DropdownMenuItem(
                      value: 'contacted', child: Text('Contacted')),
                  DropdownMenuItem(
                      value: 'promised', child: Text('Payment promised')),
                  DropdownMenuItem(
                      value: 'no_answer', child: Text('No answer')),
                  DropdownMenuItem(value: 'refused', child: Text('Refused')),
                ],
                onChanged: (value) =>
                    setState(() => _result = value ?? 'pending'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _noteController,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Visit note',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _getLocation,
                icon: const Icon(Icons.my_location_outlined),
                label: Text(_position == null
                    ? 'Add current location'
                    : '${_position!.latitude.toStringAsFixed(5)}, ${_position!.longitude.toStringAsFixed(5)}'),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _saving || _selectedLoan == null ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: const Text('Save visit'),
              ),
              if (_selectedLoan != null) ...[
                const SizedBox(height: 18),
                Text(
                  'Balance ${AppFormatters.formatMoney(_selectedLoan!.balanceAmount, _selectedLoan!.currency)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
