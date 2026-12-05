import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/app_snackbar.dart';

class InstallmentCalculatorResult {
  const InstallmentCalculatorResult({
    required this.title,
    required this.price,
    required this.caption,
    required this.amounts,
    this.useInstallmentPost = false,
  });

  final String title;
  final String price;
  final String caption;
  final Map<String, String> amounts;
  final bool useInstallmentPost;
}

class InstallmentPostFields extends StatefulWidget {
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

  /// Calculates `down_payment`, `monthly_12`, `monthly_6`, and `monthly_3`
  /// cleanly from [price], [depositPercent], and [monthlyRatePercent].
  static Map<String, String> calculateAmounts({
    required double price,
    double depositPercent = 30.0,
    double monthlyRatePercent = 1.5,
  }) {
    final safePrice = price < 0 ? 0.0 : price;
    final safeDepositPct = depositPercent.clamp(0.0, 95.0);
    final safeRatePct = monthlyRatePercent.clamp(0.0, 50.0);

    var deposit = (safePrice * (safeDepositPct / 100.0)).roundToDouble();
    if (deposit > safePrice) {
      deposit = safePrice.floorToDouble();
    }
    final financed = (safePrice - deposit) < 0 ? 0.0 : (safePrice - deposit);

    String fmtNum(double val) {
      final rounded = val.roundToDouble();
      if ((val - rounded).abs() < 0.005) {
        return rounded.toInt().toString();
      }
      return val.toStringAsFixed(2);
    }

    String calcTerm(int months) {
      if (financed <= 0) return '0';
      final raw = (financed / months) + (financed * (safeRatePct / 100.0));
      return raw.ceil().toString();
    }

    return <String, String>{
      'price': fmtNum(safePrice),
      'down_payment': deposit.toInt().toString(),
      'monthly_12': calcTerm(12),
      'monthly_6': calcTerm(6),
      'monthly_3': calcTerm(3),
    };
  }

  /// Formats the Khmer installment caption matching Admin Panel & Feed style.
  static String formatCaption({
    String? title,
    required Map<String, String> values,
    bool includeTitle = true,
  }) {
    String cleanAmount(String? raw) {
      final trimmed = (raw ?? '').trim();
      if (trimmed.isEmpty) return '0';
      final parsed = double.tryParse(trimmed);
      if (parsed == null) return trimmed;
      if ((parsed - parsed.roundToDouble()).abs() < 0.005) {
        return parsed.round().toString();
      }
      return parsed.toStringAsFixed(2);
    }

    final lines = <String>[];
    final cleanTitle = (title ?? '').trim();
    if (includeTitle && cleanTitle.isNotEmpty) {
      lines.add(cleanTitle);
    }
    final priceRaw = (values['price'] ?? '').trim();
    if (priceRaw.isNotEmpty) {
      lines.add('តម្លៃ ${cleanAmount(priceRaw)}\$');
      lines.add('');
    }
    lines.add('កក់មុន ${cleanAmount(values['down_payment'])} \$');
    lines.add('12ខែ បង់ ១ខែ/ ${cleanAmount(values['monthly_12'])}\$');
    lines.add('6ខែ បង់ ១ខែ / ${cleanAmount(values['monthly_6'])}\$');
    lines.add('3ខែ បង់ 1ខែ / ${cleanAmount(values['monthly_3'])}\$');
    return lines.join('\n');
  }

  static int? _cents(String? value) {
    final match = _amountPattern.firstMatch(value ?? '');
    if (match == null) return null;
    return int.parse(match[1]!) * 100 +
        int.parse((match[2] ?? '').padRight(2, '0'));
  }

  @override
  State<InstallmentPostFields> createState() => _InstallmentPostFieldsState();
}

class _InstallmentPostFieldsState extends State<InstallmentPostFields> {
  static const _fieldKeys = [
    'price',
    'down_payment',
    'monthly_12',
    'monthly_6',
    'monthly_3',
  ];

  late final Map<String, TextEditingController> _ctrls;
  double _depositPercent = 30.0;
  final _rateCtrl = TextEditingController(text: '1.5');
  bool _autoCalculate = true;
  bool _calcExpanded = false;

  @override
  void initState() {
    super.initState();
    _ctrls = {
      for (final key in _fieldKeys)
        key: TextEditingController(text: widget.values[key] ?? ''),
    };
  }

  @override
  void didUpdateWidget(covariant InstallmentPostFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final key in _fieldKeys) {
      final externalVal = widget.values[key] ?? '';
      final ctrl = _ctrls[key]!;
      if (ctrl.text != externalVal && !ctrl.selection.isValid) {
        ctrl.text = externalVal;
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    _rateCtrl.dispose();
    super.dispose();
  }

  void _applyCalculation() {
    final rawPrice = double.tryParse(_ctrls['price']!.text.trim());
    if (rawPrice == null || rawPrice <= 0) return;
    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 1.5;
    final calc = InstallmentPostFields.calculateAmounts(
      price: rawPrice,
      depositPercent: _depositPercent,
      monthlyRatePercent: rate,
    );
    for (final key in ['down_payment', 'monthly_12', 'monthly_6', 'monthly_3']) {
      final nextVal = calc[key] ?? '';
      _ctrls[key]!.text = nextVal;
      widget.onChanged(key, nextVal);
    }
    setState(() {});
  }

  Widget _field(String name, String label, {bool isPrice = false}) {
    return TextFormField(
      key: ValueKey(name),
      controller: _ctrls[name],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: (raw) {
        final value = raw.trim();
        widget.onChanged(name, value);
        if (isPrice && _autoCalculate) {
          _applyCalculation();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final deposit = InstallmentPostFields._cents(_ctrls['down_payment']!.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F7FF),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.calculate_outlined,
                      size: 18, color: Color(0xFF1D4ED8)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      t.t('calcInstallmentLabel'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => _calcExpanded = !_calcExpanded),
                    icon: Icon(
                      _calcExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _calcExpanded
                          ? t.t('collapseLabel')
                          : t.t('expandLabel'),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                    ),
                  ),
                ],
              ),
              if (_calcExpanded) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final pct in [20.0, 30.0, 50.0])
                      ChoiceChip(
                        label: Text('${pct.toInt()}%'),
                        selected: _depositPercent == pct,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() => _depositPercent = pct);
                          _applyCalculation();
                        },
                      ),
                    SizedBox(
                      width: 82,
                      child: TextField(
                        controller: _rateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Rate %',
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        ),
                        onChanged: (_) {
                          if (_autoCalculate) _applyCalculation();
                        },
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _autoCalculate,
                          visualDensity: VisualDensity.compact,
                          onChanged: (v) =>
                              setState(() => _autoCalculate = v ?? true),
                        ),
                        const Text('Auto', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                    TextButton(
                      onPressed: _applyCalculation,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                      child: Text(t.t('calculateNowLabel')),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        _field('price', t.t('installmentPrice'), isPrice: true),
        const SizedBox(height: 10),
        _field('down_payment', t.t('installmentDeposit')),
        for (final months in InstallmentPostFields._terms) ...[
          const SizedBox(height: 10),
          _field(
            'monthly_$months',
            t.t('installmentMonthly').replaceFirst('{months}', '$months'),
          ),
          if (deposit != null)
            if (InstallmentPostFields._cents(_ctrls['monthly_$months']!.text)
                case final monthly?)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  "${t.t('installmentTotal')} "
                  "${AppFormatters.formatMoney((deposit + months * monthly) / 100, 'USD')}",
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ),
        ],
      ],
    );
  }
}

/// Interactive calculator sheet where staff/shop users only type Product Name +
/// Price and immediately get the formatted Khmer installment caption.
Future<InstallmentCalculatorResult?> showInstallmentCaptionCalculatorSheet(
  BuildContext context, {
  String initialTitle = '',
  String initialPrice = '',
  bool allowInstallmentPost = false,
}) {
  return showModalBottomSheet<InstallmentCalculatorResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _InstallmentCaptionCalculatorSheet(
      initialTitle: initialTitle,
      initialPrice: initialPrice,
      allowInstallmentPost: allowInstallmentPost,
    ),
  );
}

class _InstallmentCaptionCalculatorSheet extends StatefulWidget {
  const _InstallmentCaptionCalculatorSheet({
    required this.initialTitle,
    required this.initialPrice,
    required this.allowInstallmentPost,
  });

  final String initialTitle;
  final String initialPrice;
  final bool allowInstallmentPost;

  @override
  State<_InstallmentCaptionCalculatorSheet> createState() =>
      _InstallmentCaptionCalculatorSheetState();
}

class _InstallmentCaptionCalculatorSheetState
    extends State<_InstallmentCaptionCalculatorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _priceCtrl;
  final TextEditingController _rateCtrl = TextEditingController(text: '1.5');
  double _depositPercent = 50.0;
  Map<String, String> _amounts = const {};

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.initialTitle);
    _priceCtrl = TextEditingController(text: widget.initialPrice);
    _recalculate();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _priceCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  void _recalculate() {
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 1.5;
    setState(() {
      _amounts = price > 0
          ? InstallmentPostFields.calculateAmounts(
              price: price,
              depositPercent: _depositPercent,
              monthlyRatePercent: rate,
            )
          : const {};
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final hasValid = _amounts.isNotEmpty;
    final captionWithPrice = hasValid
        ? InstallmentPostFields.formatCaption(
            title: _titleCtrl.text.trim(),
            values: _amounts,
            includeTitle: false,
          )
        : '';
    final fullCopyCaption = hasValid
        ? InstallmentPostFields.formatCaption(
            title: _titleCtrl.text.trim(),
            values: _amounts,
            includeTitle: true,
          )
        : '';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        MediaQuery.viewInsetsOf(context).bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.calculate_outlined, color: Color(0xFF1877F2)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.t('calcInstallmentLabel'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: t.t('productNameLabel'),
                hintText: t.t('postTitleHint'),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: t.t('installmentPrice'),
                      hintText: '2700',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => _recalculate(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _rateCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'ការប្រាក់/ខែ %',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => _recalculate(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('កក់មុន៖',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                for (final pct in [20.0, 30.0, 50.0])
                  ChoiceChip(
                    label: Text('${pct.toInt()}%'),
                    selected: _depositPercent == pct,
                    onSelected: (_) {
                      _depositPercent = pct;
                      _recalculate();
                    },
                  ),
              ],
            ),
            if (hasValid) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Caption Post Preview',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: fullCopyCaption),
                            );
                            if (context.mounted) {
                              AppSnackBar.showSuccess(
                                  context, t.t('captionCopied'));
                            }
                          },
                          icon: const Icon(Icons.copy, size: 15),
                          label: const Text('Copy'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 26),
                          ),
                        ),
                      ],
                    ),
                    SelectableText(
                      fullCopyCaption,
                      style: const TextStyle(fontSize: 14.5, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: hasValid
                        ? () => Navigator.of(context).pop(
                              InstallmentCalculatorResult(
                                title: _titleCtrl.text.trim(),
                                price: _priceCtrl.text.trim(),
                                caption: captionWithPrice,
                                amounts: _amounts,
                                useInstallmentPost: false,
                              ),
                            )
                        : null,
                    icon: const Icon(Icons.post_add, size: 18),
                    label: Text(t.t('insertCaptionLabel')),
                  ),
                ),
                if (widget.allowInstallmentPost) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: hasValid
                          ? () => Navigator.of(context).pop(
                                InstallmentCalculatorResult(
                                  title: _titleCtrl.text.trim(),
                                  price: _priceCtrl.text.trim(),
                                  caption: captionWithPrice,
                                  amounts: _amounts,
                                  useInstallmentPost: true,
                                ),
                              )
                          : null,
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: Text(t.t('installmentPost')),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
