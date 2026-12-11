// ASKS — Setting a customer's credit limit (paper Step 9, Req. 8): a big
// amount with − / + steps, quick amounts, and a live preview of what the
// new limit means for this customer (used %, Udhaar left, blocked or not).
// Used by the "Change limit" sheet and the Add / Edit Customer screen.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/screens/risk_badge.dart';

/// Quick limits in rupees (0 = no limit).
const quickLimits = [0, 1000, 2000, 5000, 10000, 20000, 50000];

const _step = 500;

String _groupDigits(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// Circular "used of limit" gauge with the percent in the middle.
class LimitGauge extends StatelessWidget {
  const LimitGauge(
      {super.key,
      required this.balancePaisa,
      required this.limitPaisa,
      this.size = 112});

  final int balancePaisa;
  final int limitPaisa;
  final double size;

  @override
  Widget build(BuildContext context) {
    final risk =
        riskLevelFor(balancePaisa: balancePaisa, creditLimitPaisa: limitPaisa);
    final color = riskColor(risk);
    final noLimit = limitPaisa <= 0;
    final used = noLimit ? 0.0 : balancePaisa / limitPaisa;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: noLimit ? 1 : used.clamp(0.0, 1.0),
            strokeWidth: size / 9,
            strokeCap: StrokeCap.round,
            color: noLimit ? Colors.grey.shade300 : color,
            backgroundColor: color.withValues(alpha: 0.12),
          ),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          noLimit
              ? Icon(Icons.all_inclusive_rounded,
                  color: Colors.grey.shade500, size: size / 3.2)
              : FittedBox(
                  child: Text('${(used * 100).round()}%',
                      style: TextStyle(
                          fontSize: size / 4.6,
                          fontWeight: FontWeight.w800,
                          color: color)),
                ),
          Text(noLimit ? 'no limit' : 'used',
              style: TextStyle(fontSize: size / 9.5, color: AppColors.muted)),
        ]),
      ]),
    );
  }
}

/// What the limit means for this customer, in words and colour.
class LimitPreview extends StatelessWidget {
  const LimitPreview(
      {super.key, required this.balancePaisa, required this.limitPaisa});

  final int balancePaisa;
  final int limitPaisa;

  @override
  Widget build(BuildContext context) {
    final risk =
        riskLevelFor(balancePaisa: balancePaisa, creditLimitPaisa: limitPaisa);
    final color = riskColor(risk);
    final left = limitPaisa - balancePaisa;
    final (IconData icon, String text) = switch (risk) {
      RiskLevel.noLimit => (
          Icons.info_outline_rounded,
          'No limit: Udhaar is never warned or blocked.'
        ),
      RiskLevel.high => (
          Icons.block_rounded,
          balancePaisa > limitPaisa
              ? 'Already ${formatRupees(-left)} over this limit: '
                  'new Udhaar will be blocked.'
              : 'Limit reached: new Udhaar will be blocked.'
        ),
      RiskLevel.medium => (
          Icons.warning_amber_rounded,
          'Near the limit: ${formatRupees(left)} of Udhaar left.'
        ),
      RiskLevel.low => (
          Icons.check_circle_rounded,
          '${formatRupees(left)} of Udhaar left.'
        ),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(children: [
        LimitGauge(
            balancePaisa: balancePaisa, limitPaisa: limitPaisa, size: 70),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Udhaar now ${formatRupees(balancePaisa)}',
                  style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(text,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: color)),
                ),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Amount field (whole rupees, empty = no limit) with − / + and quick
/// amounts, and the live preview.
class CreditLimitEditor extends StatefulWidget {
  const CreditLimitEditor(
      {super.key, required this.controller, required this.balancePaisa});

  final TextEditingController controller;
  final int balancePaisa;

  @override
  State<CreditLimitEditor> createState() => _CreditLimitEditorState();
}

class _CreditLimitEditorState extends State<CreditLimitEditor> {
  int get _rupees => int.tryParse(widget.controller.text.trim()) ?? 0;

  void _set(int rupees) {
    final v = rupees <= 0 ? '' : '$rupees';
    widget.controller.value = TextEditingValue(
        text: v, selection: TextSelection.collapsed(offset: v.length));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final r = _rupees;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          IconButton.filledTonal(
            tooltip: 'Less',
            iconSize: 28,
            onPressed: r <= 0 ? null : () => _set(r - _step),
            icon: const Icon(Icons.remove_rounded),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: widget.controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                labelText: 'Credit limit (Rs.)',
                hintText: 'No limit',
                prefixText: 'Rs. ',
                floatingLabelAlignment: FloatingLabelAlignment.center,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'More',
            iconSize: 28,
            onPressed: () => _set(r + _step),
            icon: const Icon(Icons.add_rounded),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final q in quickLimits)
              ChoiceChip(
                label: Text(q == 0 ? 'No limit' : _groupDigits(q)),
                selected: r == q,
                showCheckmark: false,
                selectedColor: AppColors.seed,
                labelStyle: TextStyle(
                    color: r == q ? Colors.white : AppColors.ink,
                    fontWeight: FontWeight.w600),
                onSelected: (_) => _set(q),
              ),
          ],
        ),
        const SizedBox(height: 14),
        LimitPreview(balancePaisa: widget.balancePaisa, limitPaisa: r * 100),
      ],
    );
  }
}

/// Bottom sheet "Credit limit for Aslam". Returns the new limit in paisa
/// (0 = no limit), or null when closed without saving.
Future<int?> showCreditLimitSheet(BuildContext context, Customer customer) {
  final controller = TextEditingController(
      text: customer.creditLimitPaisa > 0
          ? '${customer.creditLimitPaisa ~/ 100}'
          : '');
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.udhaar.withValues(alpha: 0.15),
                child: const Icon(Icons.credit_score_rounded,
                    color: AppColors.udhaar),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Credit limit',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700)),
                    Text('How much Udhaar ${customer.name} may take',
                        style: TextStyle(fontSize: 14, color: AppColors.muted)),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 18),
            CreditLimitEditor(
                controller: controller, balancePaisa: customer.balancePaisa),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54)),
                  onPressed: () => Navigator.pop(ctx),
                  child: const FittedBox(child: Text('Cancel')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54)),
                  onPressed: () => Navigator.pop(
                      ctx, (int.tryParse(controller.text.trim()) ?? 0) * 100),
                  icon: const Icon(Icons.check_rounded),
                  label: const FittedBox(child: Text('Save limit')),
                ),
              ),
            ]),
          ],
        ),
      ),
    ),
  );
  // The controller is left to the garbage collector: the sheet may still
  // be animating closed when the Future completes.
}
