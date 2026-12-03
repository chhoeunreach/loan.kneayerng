import 'package:flutter/material.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/utils/app_formatters.dart';

class InstallmentPostFields extends StatelessWidget {
  const InstallmentPostFields({
    super.key,
    required this.values,
    required this.onChanged,
  });

  static const _terms = [12, 6, 3];
  static final _amountPattern = RegExp(r'^(\d{1,14})(?:\.(\d{1,2}))?$');

  final Map<String, String> values;
  final void Function(String name, String value) onChanged;

  static bool isValid(Map<String, String> values) {
    final price = _cents(values['price']);
    final deposit = _cents(values['down_payment']);
    return price != null &&
        price > 0 &&
        deposit != null &&
        deposit <= price &&
        _terms.every((months) => (_cents(values['monthly_$months']) ?? 0) > 0);
  }

  static int? _cents(String? value) {
    final match = _amountPattern.firstMatch(value ?? '');
    if (match == null) return null;
    return int.parse(match[1]!) * 100 +
        int.parse((match[2] ?? '').padRight(2, '0'));
  }

  Widget _field(String name, String label) {
    return TextFormField(
      key: ValueKey(name),
      initialValue: values[name],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (value) => onChanged(name, value.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final deposit = _cents(values['down_payment']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field('price', t.t('installmentPrice')),
        const SizedBox(height: 10),
        _field('down_payment', t.t('installmentDeposit')),
        for (final months in _terms) ...[
          const SizedBox(height: 10),
          _field(
            'monthly_$months',
            t.t('installmentMonthly').replaceFirst('{months}', '$months'),
          ),
          if (deposit != null)
            if (_cents(values['monthly_$months']) case final monthly?)
              Text(
                "${t.t('installmentTotal')} "
                "${AppFormatters.formatMoney((deposit + months * monthly) / 100, 'USD')}",
              ),
        ],
      ],
    );
  }
}
