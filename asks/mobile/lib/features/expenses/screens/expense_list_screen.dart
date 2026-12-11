import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/expenses/models/expense_model.dart';
import 'package:asks/features/expenses/screens/add_expense_screen.dart';
import 'package:asks/features/expenses/services/expense_service.dart';

/// Expenses (paper Step 6, Requirement 14): this month's total with today's,
/// where the money went (per category), this month's list by day, and
/// "+ Add Expense".
class ExpenseListScreen extends StatefulWidget {
  const ExpenseListScreen({super.key, this.userId});

  final String? userId;

  @override
  State<ExpenseListScreen> createState() => _ExpenseListScreenState();
}

/// Icon and colour per expense category (same codes as expenseCategories).
const expenseIcons = <String, IconData>{
  'rent': Icons.home_work_rounded,
  'electricity': Icons.bolt_rounded,
  'transport': Icons.local_shipping_rounded,
  'wages': Icons.badge_rounded,
  'maintenance': Icons.build_rounded,
  'other': Icons.more_horiz_rounded,
};

const expenseColors = <String, Color>{
  'rent': Color(0xFF6A4FB6),
  'electricity': Color(0xFFF2A900),
  'transport': Color(0xFF1E5AA8),
  'wages': Color(0xFF00897B),
  'maintenance': Color(0xFF8D6E63),
  'other': Color(0xFF78909C),
};

const _expenseGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF8E1B1B), Color(0xFFC62828), Color(0xFFE65A3C)],
);

class _ExpenseListScreenState extends State<ExpenseListScreen> {
  final _service = ExpenseService();
  ExpenseSummary? _summary;
  String? _error;

  /// null = every category.
  String? _category;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final summary = await _service.thisMonth();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load expenses: $e');
    }
  }

  Future<void> _openAdd() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddExpenseScreen(userId: widget.userId),
      ),
    );
    if (!mounted) return;
    if (added == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Expense saved')));
      await _load();
    }
  }

  static Color _color(String c) => expenseColors[c] ?? expenseColors['other']!;
  static IconData _icon(String c) => expenseIcons[c] ?? Icons.receipt_rounded;

  Map<String, int> _byCategory(List<Expense> list) {
    final m = <String, int>{};
    for (final e in list) {
      m[e.category] = (m[e.category] ?? 0) + e.amountPaisa;
    }
    return Map.fromEntries(
        m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  }

  Widget _breakdown(Map<String, int> byCat, int total) {
    return SectionCard(
      title: 'Where the money went',
      icon: Icons.pie_chart_rounded,
      color: Colors.red.shade600,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      children: [
        for (final e in byCat.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              IconCircle(icon: _icon(e.key), color: _color(e.key), size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(expenseCategoryLabel(e.key),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                      Text(
                          '${total == 0 ? 0 : (e.value * 100 / total).round()}%',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _color(e.key))),
                    ]),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : e.value / total,
                        minHeight: 6,
                        color: _color(e.key),
                        backgroundColor: _color(e.key).withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
              ),
            ]),
          ),
      ],
    );
  }

  Widget _card(Expense e) {
    final color = _color(e.category);
    return StripeCard(
      color: color,
      child: Row(children: [
        IconCircle(icon: _icon(e.category), color: color, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.categoryLabel,
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(clockText(e.time.toLocal()),
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  if (e.note != null)
                    Text(e.note!,
                        style: TextStyle(fontSize: 13, color: AppColors.ink)),
                ],
              ),
            ],
          ),
        ),
        Text('- ${formatRupees(e.amountPaisa)}',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.red.shade700)),
      ]),
    );
  }

  Widget _body() {
    final s = _summary;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, style: const TextStyle(fontSize: 18)),
        ),
      );
    }
    if (s == null) return const Center(child: CircularProgressIndicator());
    final byCat = _byCategory(s.monthExpenses);
    final shown = [
      for (final e in s.monthExpenses)
        if (_category == null || e.category == _category) e,
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          HeroCard(
            gradient: _expenseGradient,
            label: 'Spent this month',
            value: formatRupees(s.monthPaisa),
            trailing: const Icon(Icons.receipt_long_rounded,
                color: Colors.white70, size: 36),
            stats: [
              HeroStat(
                  'Today', formatRupees(s.todayPaisa), Icons.today_rounded),
              HeroStat('Entries', '${s.monthExpenses.length}',
                  Icons.format_list_numbered_rounded),
              HeroStat(
                  'Most on',
                  byCat.isEmpty ? '-' : expenseCategoryLabel(byCat.keys.first),
                  Icons.trending_up_rounded),
            ],
          ),
          if (s.monthExpenses.isEmpty)
            const EmptyState('No expenses this month.',
                icon: Icons.receipt_long_rounded)
          else ...[
            _breakdown(byCat, s.monthPaisa),
            const DayHeader('This month'),
            if (byCat.length > 1)
              FilterChips<String?>(
                values: [null, ...byCat.keys],
                labels: {
                  null: 'All',
                  for (final c in byCat.keys) c: expenseCategoryLabel(c),
                },
                selected: _category,
                onSelected: (c) => setState(() => _category = c),
              ),
            ...groupedByDay(shown, (e) => e.time.toLocal(), _card),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      body: _body(),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(60),
              backgroundColor: Colors.red.shade700,
            ),
            onPressed: _openAdd,
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('+ Add Expense', maxLines: 1),
            ),
          ),
        ),
      ),
    );
  }
}
