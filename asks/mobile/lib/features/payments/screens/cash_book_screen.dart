import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/payments/models/cash_book.dart';
import 'package:asks/features/payments/services/cash_service.dart';

/// Cash Book (paper Step 6, Requirement 15): opening cash, cash received,
/// cash spent and expected closing cash for today. Actual cash and
/// shortage/surplus are counted at Dukaan Band (paper Screen 11, Step 10).
class CashBookScreen extends StatefulWidget {
  const CashBookScreen({super.key});

  @override
  State<CashBookScreen> createState() => _CashBookScreenState();
}

class _CashBookScreenState extends State<CashBookScreen> {
  final _service = CashService();
  CashBook? _book;
  String _filter = 'all';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final book = await _service.today();
      if (!mounted) return;
      setState(() {
        _book = book;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load the cash book: $e');
    }
  }

  Future<void> _editOpening(CashBook book) async {
    final controller = TextEditingController(
      text: book.openingPaisa == null || book.openingPaisa == 0
          ? ''
          : (book.openingPaisa! / 100)
              .toStringAsFixed(book.openingPaisa! % 100 == 0 ? 0 : 2),
    );
    final entered = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Opening cash (Rs.)'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: const TextStyle(fontSize: 22),
          decoration:
              const InputDecoration(hintText: 'Cash in the drawer at start'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (entered == null) return;

    final paisa = entered.trim().isEmpty ? 0 : parseRupeesToPaisa(entered);
    if (paisa == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid amount.')));
      return;
    }
    try {
      await _service.setOpeningCash(paisa);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  /// Icon, small label with the amount under it, optional button.
  Widget _row(IconData icon, Color color, String label, Widget value,
      {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        IconCircle(icon: icon, color: color, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: value,
              ),
            ],
          ),
        ),
        if (trailing != null) trailing,
      ]),
    );
  }

  Text _amount(String text, {Color? color}) => Text(text,
      style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: color ?? AppColors.ink));

  Widget _drawer(CashBook b) {
    final moved = b.cashInPaisa + b.cashOutPaisa;
    final inShare = moved == 0 ? 0.5 : b.cashInPaisa / moved;
    return SectionCard(
      title: "Today's drawer",
      icon: Icons.point_of_sale_rounded,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      children: [
        _row(
          Icons.lock_open_rounded,
          AppColors.bank,
          'Opening cash',
          b.openingPaisa == null
              ? const Text('Not entered',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.udhaar))
              : _amount(formatRupees(b.openingPaisa!)),
          trailing: IconButton(
            tooltip: 'Enter opening cash',
            icon: const Icon(Icons.edit, color: AppColors.seed),
            onPressed: () => _editOpening(b),
          ),
        ),
        _row(Icons.south_west_rounded, AppColors.cash, 'Cash received',
            _amount('+ ${formatRupees(b.cashInPaisa)}', color: AppColors.cash)),
        _row(
            Icons.north_east_rounded,
            Colors.red.shade600,
            'Cash spent',
            _amount('- ${formatRupees(b.cashOutPaisa)}',
                color: Colors.red.shade700)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Row(children: [
            Expanded(
              flex: (inShare * 1000).round().clamp(1, 999),
              child: Container(height: 10, color: AppColors.cash),
            ),
            Expanded(
              flex: ((1 - inShare) * 1000).round().clamp(1, 999),
              child: Container(height: 10, color: Colors.red.shade400),
            ),
          ]),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('In', style: TextStyle(fontSize: 12, color: AppColors.muted)),
            Text('Out', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      ],
    );
  }

  Widget _entryCard(CashEntry e) {
    final color = e.isIn ? AppColors.cash : Colors.red.shade600;
    return StripeCard(
      color: color,
      child: Row(children: [
        IconCircle(
            icon: e.isIn ? Icons.south_west_rounded : Icons.north_east_rounded,
            color: color,
            size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.note ?? (e.isIn ? 'Cash in' : 'Cash out'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(clockText(e.time.toLocal()),
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ),
        ),
        Text('${e.isIn ? '+' : '-'} ${formatRupees(e.amountPaisa)}',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }

  Widget _content(CashBook b) {
    final shown = [
      for (final e in b.entries)
        if (_filter == 'all' || (_filter == 'in') == e.isIn) e,
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        HeroCard(
          label: 'Expected cash in the drawer',
          value: formatRupees(b.expectedPaisa),
          trailing: const Icon(Icons.account_balance_wallet_rounded,
              color: Colors.white70, size: 38),
        ),
        _drawer(b),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(children: [
            Icon(Icons.storefront_rounded, size: 18, color: AppColors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                  'Actual cash and shortage/surplus are counted at Day Summary.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
            ),
          ]),
        ),
        const DayHeader('Cash in / out'),
        FilterChips<String>(
          values: const ['all', 'in', 'out'],
          labels: const {'all': 'All', 'in': 'Cash in', 'out': 'Cash out'},
          selected: _filter,
          onSelected: (f) => setState(() => _filter = f),
        ),
        if (shown.isEmpty)
          EmptyState(
              b.entries.isEmpty
                  ? 'No cash in or out today.'
                  : 'Nothing here for this filter.',
              icon: Icons.payments_outlined)
        else
          ...shown.map(_entryCard),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = _book;
    Widget body;
    if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, style: const TextStyle(fontSize: 18)),
        ),
      );
    } else if (b == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = RefreshIndicator(onRefresh: _load, child: _content(b));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Cash Book')),
      body: SafeArea(child: body),
    );
  }
}
