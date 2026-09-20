import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/parsers.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../data/staff_loan_repository.dart';

class StaffCalculateScreen extends StatefulWidget {
  const StaffCalculateScreen({super.key});

  @override
  State<StaffCalculateScreen> createState() => _StaffCalculateScreenState();
}

class _StaffCalculateScreenState extends State<StaffCalculateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _productPriceController = TextEditingController();
  final _downPaymentController = TextEditingController(text: '0');
  final _interestRateController = TextEditingController(text: '4');
  final _durationController = TextEditingController(text: '12');
  final _loanDateController = TextEditingController();
  final _firstDueDateController = TextEditingController();

  String _currency = 'USD';
  String _interestType = 'flat';
  String _frequency = 'monthly';
  bool _loading = false;
  List<LoanSchedulePreview> _schedule = const [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _loanDateController.text = _dateText(now);
    _firstDueDateController.text =
        _dateText(DateTime(now.year, now.month + 1, now.day));
  }

  @override
  void dispose() {
    _productPriceController.dispose();
    _downPaymentController.dispose();
    _interestRateController.dispose();
    _durationController.dispose();
    _loanDateController.dispose();
    _firstDueDateController.dispose();
    super.dispose();
  }

  double get _price => parseDouble(_productPriceController.text);
  double get _downPayment => parseDouble(_downPaymentController.text);
  double get _financed => (_price - _downPayment).clamp(0, double.infinity);
  double get _totalPreview =>
      _schedule.fold<double>(0, (total, row) => total + row.total);
  double get _interestPreview =>
      _schedule.fold<double>(0, (total, row) => total + row.interest);

  Future<void> _calculate() async {
    if (!_formKey.currentState!.validate()) {
      AppSnackBar.showError(context, 'Complete calculate fields first');
      return;
    }

    setState(() => _loading = true);
    try {
      final schedule =
          await context.read<StaffLoanRepository>().previewSchedule({
        'customer_name': 'Calculate Preview',
        'loan_date': _loanDateController.text.trim(),
        'first_due_date': _firstDueDateController.text.trim(),
        'principal_amount': _price,
        'down_payment': _downPayment,
        'interest_rate': parseDouble(_interestRateController.text),
        'interest_type': _interestType,
        'duration_months': parseInt(_durationController.text),
        'payment_frequency': _frequency,
        'currency': _currency,
        'exchange_rate': 1,
        'action_type': 'draft',
        'items': [
          {
            'product_name': 'Calculate Preview',
            'qty': 1,
            'unit_price': _price,
          }
        ],
      });
      if (!mounted) return;
      setState(() => _schedule = schedule);
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, extractApiMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final current = DateTime.tryParse(controller.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) controller.text = _dateText(picked);
  }

  String _dateText(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text('Calculate'),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        elevation: 0,
      ),
      bottomNavigationBar: const _StaffBottomNav(currentIndex: 2),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 110),
          children: [
            _SummaryBand(
              currency: _currency,
              price: _price,
              downPayment: _downPayment,
              financed: _financed,
              total: _schedule.isEmpty ? 0 : _totalPreview,
            ),
            const SizedBox(height: 14),
            _Panel(
              title: 'Loan Calculate',
              children: [
                _MoneyField(
                  label: 'Product price',
                  controller: _productPriceController,
                  onChanged: (_) => setState(() => _schedule = const []),
                ),
                const SizedBox(height: 12),
                _MoneyField(
                  label: 'Down payment',
                  controller: _downPaymentController,
                  onChanged: (_) => setState(() => _schedule = const []),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MoneyField(
                        label: 'Interest %',
                        controller: _interestRateController,
                        onChanged: (_) => setState(() => _schedule = const []),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MoneyField(
                        label: 'Duration',
                        controller: _durationController,
                        integer: true,
                        onChanged: (_) => setState(() => _schedule = const []),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SelectField<String>(
                        label: 'Currency',
                        value: _currency,
                        items: const ['USD', 'KHR'],
                        onChanged: (value) => setState(() {
                          _currency = value;
                          _schedule = const [];
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SelectField<String>(
                        label: 'Frequency',
                        value: _frequency,
                        items: const ['monthly', 'weekly', 'daily'],
                        labelFor: (value) =>
                            value[0].toUpperCase() + value.substring(1),
                        onChanged: (value) => setState(() {
                          _frequency = value;
                          _schedule = const [];
                        }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _SelectField<String>(
                  label: 'Interest type',
                  value: _interestType,
                  items: const ['flat', 'reducing_balance'],
                  labelFor: (value) =>
                      value == 'flat' ? 'Flat' : 'Reducing Balance',
                  onChanged: (value) => setState(() {
                    _interestType = value;
                    _schedule = const [];
                  }),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _DateBox(
                        label: 'Loan date',
                        controller: _loanDateController,
                        onTap: () => _pickDate(_loanDateController),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DateBox(
                        label: 'First due',
                        controller: _firstDueDateController,
                        onTap: () => _pickDate(_firstDueDateController),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 52,
                  child: AppButton(
                    text: 'Preview Schedule',
                    isLoading: _loading,
                    color: const Color(0xFF1D7D8A),
                    onPressed: _calculate,
                  ),
                ),
              ],
            ),
            if (_schedule.isNotEmpty) ...[
              const SizedBox(height: 14),
              _Panel(
                title: 'Preview',
                trailing: Text(
                  '${_schedule.length} payments',
                  style: const TextStyle(
                    color: Color(0xFF667085),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _PreviewMetric(
                          label: 'Interest',
                          value: AppFormatters.formatMoney(
                            _interestPreview,
                            _currency,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PreviewMetric(
                          label: 'Total pay',
                          value: AppFormatters.formatMoney(
                            _totalPreview,
                            _currency,
                          ),
                          strong: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ..._schedule.map(
                    (row) => _ScheduleRow(row: row, currency: _currency),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StaffBottomNav extends StatelessWidget {
  const _StaffBottomNav({required this.currentIndex});

  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    return Container(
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
          currentIndex: currentIndex,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: const Color(0xFF1D7D8A),
          unselectedItemColor: const Color(0xFF667085),
          showUnselectedLabels: true,
          onTap: (index) {
            if (index == currentIndex) return;
            if (index == 0) context.go(AppRoutes.staffDashboard);
            if (index == 1) context.go(AppRoutes.staffLoans);
            if (index == 2) context.go(AppRoutes.staffCalculate);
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
    );
  }
}

class _SummaryBand extends StatelessWidget {
  const _SummaryBand({
    required this.currency,
    required this.price,
    required this.downPayment,
    required this.financed,
    required this.total,
  });

  final String currency;
  final double price;
  final double downPayment;
  final double financed;
  final double total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF1D7D8A)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Icon(Icons.calculate, color: Colors.white, size: 34),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  total > 0
                      ? AppFormatters.formatMoney(total, currency)
                      : AppFormatters.formatMoney(financed, currency),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Price ${AppFormatters.formatMoney(price, currency)}  •  Down ${AppFormatters.formatMoney(downPayment, currency)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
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

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({
    required this.label,
    required this.controller,
    required this.onChanged,
    this.integer = false,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool integer;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: _inputDecoration(label),
      onChanged: onChanged,
      validator: (value) {
        final parsed = integer ? parseInt(value) : parseDouble(value);
        return parsed <= 0 && label != 'Down payment' ? 'Required' : null;
      },
    );
  }
}

class _SelectField<T> extends StatelessWidget {
  const _SelectField({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.labelFor,
  });

  final String label;
  final T value;
  final List<T> items;
  final ValueChanged<T> onChanged;
  final String Function(T value)? labelFor;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: _inputDecoration(label),
      items: items
          .map(
            (item) => DropdownMenuItem<T>(
              value: item,
              child: Text(labelFor?.call(item) ?? item.toString()),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({
    required this.label,
    required this.controller,
    required this.onTap,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      decoration: _inputDecoration(label).copyWith(
        suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
      ),
      onTap: onTap,
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Required' : null,
    );
  }
}

class _PreviewMetric extends StatelessWidget {
  const _PreviewMetric({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: strong ? const Color(0xFFE9F8F4) : const Color(0xFFF3F6FA),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF667085),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: strong ? const Color(0xFF0F766E) : Colors.black,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.row, required this.currency});

  final LoanSchedulePreview row;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4E7EC)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFE0F2FE),
              shape: BoxShape.circle,
            ),
            child: Text(
              row.scheduleNo.toString(),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppFormatters.formatDate(row.dueDate),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  'Principal ${AppFormatters.formatMoney(row.principal, currency)}  •  Interest ${AppFormatters.formatMoney(row.interest, currency)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF667085),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            AppFormatters.formatMoney(row.total, currency),
            style: const TextStyle(
              color: Color(0xFF0F766E),
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration _inputDecoration(String label) {
  return InputDecoration(
    labelText: label,
    filled: true,
    fillColor: const Color(0xFFF8FAFC),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFE4E7EC)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFE4E7EC)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFF1D7D8A), width: 1.4),
    ),
  );
}
