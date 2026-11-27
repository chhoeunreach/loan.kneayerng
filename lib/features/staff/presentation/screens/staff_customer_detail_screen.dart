import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/string_safety.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../models/customer_model.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../repositories/staff_repository.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../../location/data/location_request_repository.dart';

class StaffCustomerDetailScreen extends StatefulWidget {
  const StaffCustomerDetailScreen({super.key, required this.customerId});

  final int customerId;

  @override
  State<StaffCustomerDetailScreen> createState() =>
      _StaffCustomerDetailScreenState();
}

class _StaffCustomerDetailScreenState extends State<StaffCustomerDetailScreen> {
  late Future<CustomerModel> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<CustomerModel> _load() {
    return context.read<StaffRepository>().getCustomerDetail(widget.customerId);
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  void _setCustomer(CustomerModel customer) {
    setState(() => _future = Future.value(customer));
  }

  Future<void> _verifyCustomer(CustomerModel customer) async {
    try {
      final updated =
          await context.read<StaffRepository>().verifyCustomer(customer.id);
      if (!mounted) return;
      _setCustomer(updated);
      AppSnackBar.showSuccess(context, 'Customer information verified');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _editCustomer(CustomerModel customer) async {
    final repository = context.read<StaffRepository>();
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _EditCustomerDialog(customer: customer),
    );
    if (payload == null) return;
    try {
      final updated = await repository.updateCustomer(customer.id, payload);
      if (!mounted) return;
      _setCustomer(updated);
      AppSnackBar.showSuccess(context, 'Customer information updated');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _requestLiveLocation(CustomerModel customer) async {
    String mode = 'live';
    int duration = 15;
    final reasonController = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Request Customer Location'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: mode,
                decoration: const InputDecoration(
                  labelText: 'Tracking Mode',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'live', child: Text('Live Tracking')),
                  DropdownMenuItem(value: 'once', child: Text('Current Pin Once')),
                ],
                onChanged: (v) => setDialogState(() => mode = v ?? 'live'),
              ),
              if (mode == 'live') ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: duration,
                  decoration: const InputDecoration(
                    labelText: 'Duration',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 15, child: Text('15 minutes')),
                    DropdownMenuItem(value: 30, child: Text('30 minutes')),
                    DropdownMenuItem(value: 60, child: Text('60 minutes')),
                  ],
                  onChanged: (v) => setDialogState(() => duration = v ?? 15),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'Reason (shown to customer)',
                  border: OutlineInputBorder(),
                ),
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
              child: const Text('Send Request'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    try {
      final locationId = context.read<AuthProvider>().activeLocationId;
      final req =
          await context.read<LocationRequestRepository>().createStaffRequest(
                customerId: customer.id,
                locationId: locationId,
                mode: mode,
                durationMinutes: duration,
                reason: reasonController.text,
              );
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Location request sent to customer');
      context.push(
        AppRoutes.staffGps,
        extra: {'requestId': req.id, 'customerName': customer.name},
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text('Customer Detail'),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        elevation: 0,
      ),
      body: FutureBuilder<CustomerModel>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorStateWidget(
              message: snapshot.error.toString(),
              onRetry: () => setState(() => _future = _load()),
            );
          }
          final customer = snapshot.data;
          if (customer == null) {
            return const EmptyStateWidget(message: 'Customer not found');
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                _CustomerHeader(customer: customer),
                const SizedBox(height: 14),
                _ActionPanel(
                  customer: customer,
                  onVerify: () => _verifyCustomer(customer),
                  onEdit: () => _editCustomer(customer),
                ),
                if (context
                    .watch<AuthProvider>()
                    .hasPermission('loan.location.request')) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _requestLiveLocation(customer),
                      icon: const Icon(Icons.my_location, color: Colors.red),
                      label: const Text('Request Live Location'),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _InfoCard(
                  title: 'Customer Information',
                  rows: [
                    _InfoRow('Customer Code', customer.customerCode),
                    _InfoRow('Name', customer.name),
                    _InfoRow('Khmer Name', customer.khmerName),
                    _InfoRow('Phone', customer.phone),
                    _InfoRow('ID Card Number', customer.idCardNumber),
                    _InfoRow('Address', customer.address),
                    _InfoRow('Status',
                        customer.status.isEmpty ? 'Active' : customer.status),
                    _InfoRow('Verified', customer.verified ? 'Yes' : 'No',
                        highlight: !customer.verified),
                  ],
                ),
                const SizedBox(height: 14),
                _InfoCard(
                  title: 'Collection',
                  rows: [
                    _InfoRow(
                      'Late Amount',
                      AppFormatters.formatMoney(customer.lateAmount, 'USD'),
                      highlight: customer.lateAmount > 0,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CustomerHeader extends StatelessWidget {
  const _CustomerHeader({required this.customer});

  final CustomerModel customer;

  @override
  Widget build(BuildContext context) {
    final name = safeDisplayText(customer.name, 'Unknown customer');
    final initial = safeInitial(name, fallback: 'U');
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: Colors.blue.shade100,
            child: Text(
              initial,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (customer.phone.trim().isNotEmpty)
                  Text(
                    customer.phone.trim(),
                    style: const TextStyle(
                      color: Color(0xFF667085),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionPanel extends StatelessWidget {
  const _ActionPanel({
    required this.customer,
    required this.onVerify,
    required this.onEdit,
  });

  final CustomerModel customer;
  final VoidCallback onVerify;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final missing = [
      if (customer.name.trim().isEmpty) 'Name',
      if (customer.phone.trim().isEmpty) 'Phone',
      if (customer.idCardNumber.trim().isEmpty) 'ID card',
      if (customer.address.trim().isEmpty) 'Address',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                customer.verified
                    ? Icons.verified_outlined
                    : Icons.error_outline,
                color: customer.verified ? Colors.green : Colors.orange,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  customer.verified
                      ? 'Information verified'
                      : 'Check imported information',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Missing: ${missing.join(', ')}',
              style: const TextStyle(
                color: Colors.orange,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onVerify,
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Verify'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditCustomerDialog extends StatefulWidget {
  const _EditCustomerDialog({required this.customer});

  final CustomerModel customer;

  @override
  State<_EditCustomerDialog> createState() => _EditCustomerDialogState();
}

class _EditCustomerDialogState extends State<_EditCustomerDialog> {
  late final TextEditingController _name;
  late final TextEditingController _khmerName;
  late final TextEditingController _phone;
  late final TextEditingController _idCard;
  late final TextEditingController _address;
  late final TextEditingController _status;

  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    _name = TextEditingController(text: customer.name);
    _khmerName = TextEditingController(text: customer.khmerName);
    _phone = TextEditingController(text: customer.phone);
    _idCard = TextEditingController(text: customer.idCardNumber);
    _address = TextEditingController(text: customer.address);
    _status = TextEditingController(text: customer.status);
  }

  @override
  void dispose() {
    _name.dispose();
    _khmerName.dispose();
    _phone.dispose();
    _idCard.dispose();
    _address.dispose();
    _status.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Customer'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(_name, 'Name'),
            _field(_khmerName, 'Khmer Name'),
            _field(_phone, 'Phone', keyboardType: TextInputType.phone),
            _field(_idCard, 'ID Card Number'),
            _field(_address, 'Address', maxLines: 3),
            _field(_status, 'Status'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop({
            'name': _name.text.trim(),
            'khmer_name': _khmerName.text.trim(),
            'phone': _phone.text.trim(),
            'id_card_number': _idCard.text.trim(),
            'address': _address.text.trim(),
            'status': _status.text.trim(),
          }),
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.rows});

  final String title;
  final List<_InfoRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          ...rows.where((row) => row.value.trim().isNotEmpty).map(
                (row) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.label,
                          style: const TextStyle(color: Color(0xFF667085)),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          row.value,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: row.highlight
                                ? Colors.red
                                : const Color(0xFF111827),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _InfoRow {
  const _InfoRow(this.label, this.value, {this.highlight = false});

  final String label;
  final String value;
  final bool highlight;
}
