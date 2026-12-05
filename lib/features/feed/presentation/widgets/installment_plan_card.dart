import 'package:flutter/material.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../domain/models/feed_post_model.dart';

/// Interactive installment summary & term selector displayed on installment posts.
class InstallmentPlanCard extends StatefulWidget {
  const InstallmentPlanCard({
    super.key,
    required this.post,
    this.onApplyPlan,
  });

  final FeedPostModel post;
  final Future<void> Function(InstallmentPlanOption? selectedPlan)? onApplyPlan;

  @override
  State<InstallmentPlanCard> createState() => _InstallmentPlanCardState();
}

class _InstallmentPlanCardState extends State<InstallmentPlanCard> {
  int _selectedIndex = 0;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final post = widget.post;
    final plans = post.effectiveInstallmentPlans;
    final downPayment = post.effectiveDownPayment;
    final safeIndex = plans.isEmpty
        ? 0
        : (_selectedIndex >= 0 && _selectedIndex < plans.length
            ? _selectedIndex
            : 0);
    final selectedPlan = plans.isNotEmpty ? plans[safeIndex] : null;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD0E1FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (post.price != null && post.price! > 0)
                        _SummaryPill(
                          label: t.t('fullPrice'),
                          value: AppFormatters.formatMoney(
                              post.price!, post.currency),
                          highlight: false,
                        ),
                      if (downPayment != null && downPayment > 0)
                        _SummaryPill(
                          label: t.t('downPaymentLabel'),
                          value: AppFormatters.formatMoney(
                              downPayment, post.currency),
                          highlight: true,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _expanded
                        ? const Color(0xFFE2E8F0)
                        : const Color(0xFF1877F2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _expanded
                            ? t.t('collapseLabel')
                            : '${t.t('applyInstallment')} · ${t.t('expandLabel')}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _expanded
                              ? const Color(0xFF334155)
                              : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color:
                            _expanded ? const Color(0xFF334155) : Colors.white,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (plans.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    t.t('chooseInstallmentPlan'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF344054),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: List.generate(plans.length, (i) {
                      final plan = plans[i];
                      final isSelected = i == safeIndex;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: i == plans.length - 1 ? 0 : 8,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _selectedIndex = i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 10),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF1877F2)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFF1877F2)
                                      : const Color(0xFFD0D5DD),
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    '${plan.months} ${t.t('monthsLabel')}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected
                                          ? Colors.white
                                              .withValues(alpha: 0.92)
                                          : const Color(0xFF475467),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${AppFormatters.formatMoney(plan.monthlyPayment, post.currency)}${t.t('perMonth')}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: isSelected
                                          ? Colors.white
                                          : const Color(0xFF101828),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  if (selectedPlan != null && downPayment != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${t.t('installmentTotalLabel')}: ${AppFormatters.formatMoney(downPayment + (selectedPlan.monthlyPayment * selectedPlan.months), post.currency)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF475467),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
                if (widget.onApplyPlan != null && !post.isPending) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 40,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1877F2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => widget.onApplyPlan!(selectedPlan),
                      icon: const Icon(Icons.assignment_turned_in_outlined,
                          size: 17),
                      label: Text(
                        selectedPlan != null
                            ? '${t.t('applyInstallment')} (${selectedPlan.months} ${t.t('monthsLabel')})'
                            : t.t('applyInstallment'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.value,
    required this.highlight,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFFFF4D4) : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: highlight ? const Color(0xFFF5C451) : const Color(0xFFD0D5DD),
        ),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF101828)),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: highlight
                    ? const Color(0xFF9A5B00)
                    : const Color(0xFF1877F2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
