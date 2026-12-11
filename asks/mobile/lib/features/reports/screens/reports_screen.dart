import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/closing/models/closing_summary.dart';
import 'package:asks/features/closing/services/closing_service.dart';
import 'package:asks/features/expenses/models/expense_model.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/payments/models/payments_overview.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/screens/view_switch.dart';
import 'package:asks/features/reports/screens/financial_view_screen.dart';
import 'package:asks/features/reports/screens/period_chips.dart';
import 'package:asks/features/reports/screens/report_charts.dart';
import 'package:asks/features/reports/services/report_service.dart';

/// Reports (paper Requirement 17, Problem 6): sales, products sold,
/// expenses, customer credit, supplier payable, cash, stock and profit for
/// Today / Last 7 days / This month, each card with its chart. The Owner
/// also gets the Formal Financial View (paper section 8).
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.isOwner, this.initial});

  final bool isOwner;

  /// Period to open with (from the Financial view switch).
  final ReportPeriod? initial;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late ReportPeriod _period = widget.initial ?? ReportPeriod.today();
  ReportData? _data;
  List<ClosingRecord> _closings = const [];
  String? _error;

  static const _methods = ['cash', 'easypaisa', 'jazzcash', 'bank', 'udhaar'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await ReportService().forPeriod(_period);
      final closings = await ClosingService().recentClosings(limit: 7);
      if (!mounted) return;
      setState(() {
        _data = data;
        _closings = closings;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load the report: $e');
    }
  }

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child:
            Text(text, style: TextStyle(fontSize: 13, color: AppColors.muted)),
      );

  Widget _sub(String text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(text,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.muted)),
      );

  List<Widget> _sections(ReportData d) {
    final profitColor =
        d.netProfitPaisa < 0 ? Colors.red.shade700 : AppColors.cash;
    final margin = d.netMarginPercent;
    final expenseKeys = d.expensesByCategory.keys.toList();
    return [
      SectionCard(
        title: 'Sales',
        icon: Icons.point_of_sale_rounded,
        children: [
          KeyValueRow(
              'Total sales (${d.saleCount})', formatRupees(d.salesPaisa),
              bold: true),
          const SizedBox(height: 8),
          SalesTrendChart(points: d.trend),
          _sub('How customers paid'),
          DonutWithLegend(
            centerLabel: 'sales',
            slices: [
              for (final m in _methods)
                ChartSlice(paymentMethodLabel(m), d.salesByMethod[m] ?? 0,
                    AppColors.method[m]!),
            ],
          ),
        ],
      ),
      SectionCard(
        title: 'Products sold',
        icon: Icons.shopping_basket_rounded,
        color: AppColors.bank,
        trailing:
            Pill('${formatQty(d.itemsSoldCount)} items', color: AppColors.bank),
        children: [
          if (d.productsSold.isEmpty)
            _note('No products sold in this period.')
          else
            HBars(
              bars: [
                for (var i = 0; i < d.productsSold.length && i < 6; i++)
                  ChartSlice(
                      '${d.productsSold[i].name}  '
                      '(${formatQty(d.productsSold[i].quantity)} '
                      '${d.productsSold[i].unit})',
                      d.productsSold[i].amountPaisa,
                      chartPalette[i % chartPalette.length]),
              ],
            ),
          if (d.productsSold.length > 6)
            _note('+ ${d.productsSold.length - 6} more products'),
        ],
      ),
      SectionCard(
        title: 'Expenses',
        icon: Icons.receipt_long_rounded,
        color: Colors.red.shade600,
        children: [
          KeyValueRow('Total expenses', formatRupees(d.expensesPaisa),
              bold: true),
          const SizedBox(height: 6),
          DonutWithLegend(
            centerLabel: 'spent',
            slices: [
              for (var i = 0; i < expenseKeys.length; i++)
                ChartSlice(
                    expenseCategoryLabel(expenseKeys[i]),
                    d.expensesByCategory[expenseKeys[i]]!,
                    chartPalette[(i + 3) % chartPalette.length]),
            ],
          ),
        ],
      ),
      SectionCard(
        title: 'Customer credit (Udhaar)',
        icon: Icons.menu_book_rounded,
        color: AppColors.udhaar,
        children: [
          HBars(bars: [
            ChartSlice(
                'New Udhaar given', d.udhaarGivenPaisa, AppColors.udhaar),
            ChartSlice(
                'Udhaar recovered', d.udhaarRecoveredPaisa, AppColors.cash),
          ]),
          const Divider(),
          KeyValueRow(
              'Total owed by customers now', formatRupees(d.receivablesPaisa),
              bold: true),
          if (d.topCustomers.isNotEmpty) ...[
            _sub('Who owes the most'),
            HBars(bars: [
              for (final c in d.topCustomers)
                ChartSlice(c.key, c.value, Colors.orange.shade700),
            ]),
          ],
        ],
      ),
      SectionCard(
        title: 'Supplier payable',
        icon: Icons.local_shipping_rounded,
        color: AppColors.bank,
        children: [
          KeyValueRow(
              'Total owed to suppliers now', formatRupees(d.payablesPaisa),
              bold: true),
          KeyValueRow('Bought in this period', formatRupees(d.purchasedPaisa)),
          KeyValueRow(
              'Paid to suppliers', formatRupees(d.paidToSuppliersPaisa)),
          if (d.topSuppliers.isNotEmpty) ...[
            _sub('Owed the most'),
            HBars(bars: [
              for (final s in d.topSuppliers)
                ChartSlice(s.key, s.value, Colors.red.shade400),
            ]),
          ],
        ],
      ),
      SectionCard(
        title: 'Cash',
        icon: Icons.payments_rounded,
        color: AppColors.cash,
        children: [
          HBars(bars: [
            ChartSlice('Cash in (drawer)', d.cashInPaisa, AppColors.cash),
            ChartSlice(
                'Cash out (drawer)', d.cashOutPaisa, Colors.red.shade600),
            ChartSlice(
                'Digital received', d.digitalReceivedPaisa, AppColors.bank),
          ]),
          if (_closings.isNotEmpty) ...[
            const Divider(),
            const Text('Last Day Summary closings',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            for (final c in _closings)
              KeyValueRow(
                c.date,
                differenceLabel(c.differencePaisa, formatRupees),
                color: c.differencePaisa < 0
                    ? Colors.red.shade700
                    : c.differencePaisa > 0
                        ? Colors.orange.shade800
                        : AppColors.cash,
              ),
          ],
        ],
      ),
      SectionCard(
        title: 'Stock',
        icon: Icons.inventory_2_rounded,
        color: Colors.teal,
        children: [
          KeyValueRow('Stock value now', formatRupees(d.stock.valuePaisa),
              bold: true),
          KeyValueRow('Products low on stock', '${d.lowStockCount}',
              color: d.lowStockCount > 0 ? AppColors.damagedDark : null),
          if (d.losses.isNotEmpty) ...[
            _sub('Damaged / expired in this period'),
            for (final l in d.losses)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Pill(l.reason == 'expired' ? 'Expired' : 'Damaged',
                      color: l.reason == 'expired'
                          ? AppColors.expired
                          : AppColors.damagedDark),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        '${l.name} ${formatQty(l.quantity)} ${l.unit}'
                        '${l.note == null ? '' : ' · ${l.note}'}',
                        style: const TextStyle(fontSize: 14)),
                  ),
                ]),
              ),
          ],
        ],
      ),
      SectionCard(
        title: 'Profit summary',
        icon: Icons.trending_up_rounded,
        color: profitColor,
        trailing: margin == null
            ? null
            : Pill('${margin.toStringAsFixed(0)}% margin', color: profitColor),
        children: [
          HBars(
              bars: [
                ChartSlice('Sales', d.salesPaisa, AppColors.seed),
                ChartSlice('Cost of sales', d.cost.costPaisa, Colors.blueGrey),
                ChartSlice('Expenses', d.expensesPaisa, Colors.red.shade400),
                ChartSlice('Net profit', d.netProfitPaisa.abs(), profitColor),
              ],
              valueText: (b) => b.label == 'Net profit'
                  ? formatRupees(d.netProfitPaisa)
                  : formatRupees(b.paisa)),
          const Divider(),
          KeyValueRow('Gross profit', formatRupees(d.grossProfitPaisa),
              bold: true),
          KeyValueRow('Net profit', formatRupees(d.netProfitPaisa),
              bold: true, color: profitColor),
          if (d.cost.revenueWithoutCostPaisa > 0)
            _note('Some products have no purchase cost; profit may be lower.'),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        bottom: widget.isOwner
            ? ViewSwitch(
                financial: false,
                onSwitch: (_) => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                        builder: (_) => FinancialViewScreen(initial: _period))),
              )
            : null,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              PeriodChips(
                selected: _period.label,
                onSelected: (p) {
                  setState(() => _period = p);
                  _load();
                },
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.red, fontSize: 16)),
                ),
              if (d == null && _error == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (d != null) ...[
                HeroCard(
                  margin: const EdgeInsets.only(top: 12),
                  label: '${d.period.label} · ${d.period.range}',
                  value: formatRupees(d.salesPaisa),
                  stats: [
                    HeroStat('Net profit', formatRupees(d.netProfitPaisa),
                        Icons.trending_up_rounded),
                    HeroStat('Sales', '${d.saleCount}', Icons.receipt_rounded),
                    HeroStat('Udhaar given', formatRupees(d.udhaarGivenPaisa),
                        Icons.menu_book_rounded),
                  ],
                ),
                ..._sections(d),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
