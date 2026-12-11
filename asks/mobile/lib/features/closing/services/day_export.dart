// ASKS — Full Day export: summary, sales and payments, expenses, products
// sold, stock changes, stock left and suppliers of today, as CSV or PDF.

import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart' show clockText;
import 'package:asks/features/customers/models/customer_transaction.dart'
    show isSameLocalDay;
import 'package:asks/features/closing/models/closing_summary.dart';
import 'package:asks/features/closing/models/stock_changes.dart';
import 'package:asks/features/closing/services/closing_service.dart';
import 'package:asks/features/expenses/models/expense_model.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/models/payments_overview.dart';
import 'package:asks/features/payments/services/payment_service.dart';
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/services/report_service.dart';

/// One row: section, item, detail, amount (paisa, null = no amount).
typedef DayRow = (String, String, String, int?);

/// Everything of today for the Day Summary download: shop name, date and
/// all rows (summary, cash count, sales and payments, expenses, products,
/// stock, suppliers).
Future<({String shop, String date, List<DayRow> rows})> loadDaySummaryRows(
    {int? countedPaisa}) async {
  final now = DateTime.now();
  final shop = (await ReportService().shopInfo()).name;
  final day = await ReportService().forPeriod(ReportPeriod.today());
  final overview = await PaymentService().todayOverview();
  final month = await ExpenseService().thisMonth();
  final moves = await InventoryService().movements();
  final closing = ClosingService();
  final summary = await closing.todaySummary();
  final record = await closing.todayRecord();
  final date = ReportPeriod.sqlDate(now);
  return (
    shop: shop,
    date: date,
    rows: fullDayRows(
      d: day,
      money: overview.entries,
      expenses: month.monthExpenses
          .where((e) => isSameLocalDay(e.time, now))
          .toList(),
      changes: StockChanges.from(
          moves.where((m) => isSameLocalDay(m.time, now)).toList()),
      cash: cashCountRows(
          summary: summary, record: record, countedPaisa: countedPaisa),
    ),
  );
}

/// Cash count lines of the Day Summary: from the saved closing when the
/// day is closed, else from today's figures (and the cash counted so far).
List<DayRow> cashCountRows(
    {ClosingSummary? summary, ClosingRecord? record, int? countedPaisa}) {
  const s = 'Cash count';
  if (record != null && record.confirmed) {
    return [
      (s, 'Opening cash', '', record.openingPaisa),
      (s, 'Expected cash', '', record.expectedPaisa),
      (s, 'Actual cash (counted)', '', record.actualPaisa),
      (
        s,
        'Difference',
        differenceLabel(record.differencePaisa, formatRupees),
        record.differencePaisa
      ),
      (
        s,
        'Day closed',
        record.confirmedAt == null
            ? record.date
            : '${record.date} ${clockText(record.confirmedAt!.toLocal())}',
        null
      ),
    ];
  }
  if (summary == null) return const [];
  return [
    (
      s,
      'Opening cash',
      summary.openingPaisa == null ? 'not entered' : '',
      summary.openingPaisa ?? 0
    ),
    (s, 'Expected cash', '', summary.expectedPaisa),
    if (countedPaisa != null) ...[
      (s, 'Actual cash (counted)', '', countedPaisa),
      (
        s,
        'Difference',
        differenceLabel(summary.differenceFor(countedPaisa), formatRupees),
        summary.differenceFor(countedPaisa)
      ),
    ],
    (s, 'Day closed', 'not yet', null),
  ];
}

List<DayRow> fullDayRows({
  required ReportData d,
  required List<PaymentEntry> money,
  required List<Expense> expenses,
  required StockChanges changes,
  List<DayRow> cash = const [],
}) {
  const s1 = 'Summary', s2 = 'Sales and payments', s3 = 'Expenses';
  const s4 = 'Products sold', s5 = 'Stock changes', s6 = 'Stock left';
  const s7 = 'Suppliers';
  return [
    (s1, 'Sales', '${d.saleCount} sale(s)', d.salesPaisa),
    (s1, 'Cash received', '', d.cashInPaisa),
    (s1, 'Digital received', '', d.digitalReceivedPaisa),
    (s1, 'Udhaar given', '', d.udhaarGivenPaisa),
    (s1, 'Udhaar recovered', '', d.udhaarRecoveredPaisa),
    (s1, 'Expenses', '', d.expensesPaisa),
    (s1, 'Items sold', formatQty(d.itemsSoldCount), null),
    (s1, 'Gross profit', '', d.grossProfitPaisa),
    (s1, 'Net profit', '', d.netProfitPaisa),
    ...cash,
    for (final e in money)
      (
        s2,
        '${e.type == 'sale' ? 'Sale' : 'Udhaar payment'}'
            '${e.customerName == null ? '' : ': ${e.customerName}'}',
        '${clockText(e.time.toLocal())} ${paymentMethodLabel(e.method)}',
        e.amountPaisa,
      ),
    for (final e in expenses)
      (
        s3,
        expenseCategoryLabel(e.category),
        '${clockText(e.time.toLocal())}${e.note == null ? '' : ' ${e.note}'}',
        e.amountPaisa,
      ),
    for (final p in d.productsSold)
      (s4, p.name, '${formatQty(p.quantity)} ${p.unit}', p.amountPaisa),
    for (final p in changes.products)
      for (final k in stockChangeKinds)
        if ((p.byKind[k] ?? 0) > 0)
          (
            s5,
            p.name,
            '${k == 'in' ? '+' : '-'}${formatQty(p.byKind[k]!)} ${p.unit} '
                '${stockChangeLabels[k]!.toLowerCase()}'
                '${(k == 'damaged' || k == 'expired') && p.notes.isNotEmpty ? ' (${p.notes.join(', ')})' : ''}',
            null,
          ),
    for (final i in d.stockItems)
      (
        s6,
        i.name,
        '${formatQty(i.quantity)} ${i.unit}'
            '${i.isOut ? ' OUT' : i.isLow ? ' LOW' : ''}',
        null,
      ),
    (s6, 'Stock value', '', d.stock.valuePaisa),
    (s7, 'Bought (purchases)', '', d.purchasedPaisa),
    (s7, 'Paid to suppliers', '', d.paidToSuppliersPaisa),
    (s7, 'Received from suppliers', '', d.receivedFromSuppliersPaisa),
    (s7, 'Total owed to suppliers now', '', d.payablesPaisa),
  ];
}

String _csvField(String v) =>
    RegExp(r'[",\n]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;

String fullDayCsv(List<DayRow> rows, String shopName, String date,
    {String title = 'Full Day'}) {
  final out = <List<String>>[
    ['Shop', shopName],
    [title, date],
    [],
    ['Section', 'Item', 'Detail', 'Amount (Rs.)'],
    for (final r in rows)
      [r.$1, r.$2, r.$3, r.$4 == null ? '' : (r.$4! / 100).toStringAsFixed(2)],
  ];
  return '${out.map((r) => r.map(_csvField).join(',')).join('\r\n')}\r\n';
}

Uint8List fullDayCsvBytes(List<DayRow> rows, String shopName, String date,
        {String title = 'Full Day'}) =>
    // BOM so Excel opens the UTF-8 file with the right letters.
    Uint8List.fromList(utf8
        .encode('\u{FEFF}${fullDayCsv(rows, shopName, date, title: title)}'));

Future<Uint8List> fullDayPdf(List<DayRow> rows, String shopName, String date,
    {String title = 'Full Day'}) async {
  final doc = pw.Document(title: title, author: 'ASKS');
  final sections = <String>{for (final r in rows) r.$1};
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(40),
    build: (_) => [
      pw.Text(shopName,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.Text('$title: $date'),
      pw.SizedBox(height: 14),
      for (final s in sections) ...[
        pw.Text(s,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        for (final r in rows.where((r) => r.$1 == s))
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            decoration: const pw.BoxDecoration(
                border: pw.Border(
                    bottom: pw.BorderSide(width: 0.3, color: PdfColors.grey))),
            child: pw.Row(children: [
              pw.Expanded(flex: 4, child: pw.Text(r.$2)),
              pw.Expanded(
                  flex: 5,
                  child: pw.Text(r.$3,
                      style: const pw.TextStyle(color: PdfColors.grey700))),
              pw.SizedBox(
                width: 90,
                child: pw.Text(r.$4 == null ? '' : formatRupees(r.$4!),
                    textAlign: pw.TextAlign.right),
              ),
            ]),
          ),
        pw.SizedBox(height: 12),
      ],
    ],
  ));
  return doc.save();
}
