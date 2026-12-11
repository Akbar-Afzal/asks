// ASKS — Exports the whole accounting cycle (journal, ledgers, trial
// balance, closing entries, post-closing trial balance, statements) as a
// PDF for a bank or a CSV for a spreadsheet.

import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/accounting/models/accounting.dart';
import 'package:asks/features/reports/models/financial_statement.dart'
    show statementAmount;

String _d(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

String _r(int paisa) => (paisa / 100).toStringAsFixed(2);

String _csvField(String v) =>
    RegExp(r'[",\n]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;

String accountingCsv(AccountingBook b, String shopName) {
  final rows = <List<String>>[
    ['Shop', shopName],
    ['Period', b.periodLabel],
    [],
    ['GENERAL JOURNAL'],
    ['No', 'Date', 'Account', 'Description', 'Debit', 'Credit'],
    for (final e in [...b.journal, ...b.closingEntries])
      for (final (i, l) in e.lines.indexed)
        [
          i == 0 ? '${e.no}' : '',
          i == 0 ? _d(e.date) : '',
          l.account.title,
          i == 0 ? e.description : '',
          l.debit == 0 ? '' : _r(l.debit),
          l.credit == 0 ? '' : _r(l.credit),
        ],
    [],
    ['LEDGERS'],
    for (final g in b.ledgers()) ...[
      [g.account.title],
      ['Date', 'Entry', 'Description', 'Debit', 'Credit', 'Balance'],
      for (final p in g.postings)
        [
          _d(p.date),
          '${p.entryNo}',
          p.description,
          p.debit == 0 ? '' : _r(p.debit),
          p.credit == 0 ? '' : _r(p.credit),
          _r(p.balance),
        ],
      [],
    ],
    for (final (title, tb) in [
      ('TRIAL BALANCE', b.trialBalance),
      ('POST-CLOSING TRIAL BALANCE', b.postClosingTrialBalance),
    ]) ...[
      [title],
      ['Account', 'Debit', 'Credit'],
      for (final r in tb.rows)
        [
          r.account.title,
          r.debit == 0 ? '' : _r(r.debit),
          r.credit == 0 ? '' : _r(r.credit),
        ],
      ['Total', _r(tb.totalDebit), _r(tb.totalCredit)],
      [],
    ],
    ['FINANCIAL STATEMENTS'],
    ['Statement', 'Item', 'Amount (Rs.)'],
    for (final l in b.statements)
      [l.section, l.label, _r(l.minus ? -l.paisa : l.paisa)],
    [],
    for (final n in accountingNotes) ['Note', n],
  ];
  return '${rows.map((r) => r.map(_csvField).join(',')).join('\r\n')}\r\n';
}

Uint8List accountingCsvBytes(AccountingBook b, String shopName) =>
    Uint8List.fromList(utf8.encode('﻿${accountingCsv(b, shopName)}'));

Future<Uint8List> accountingPdf(AccountingBook b, String shopName) async {
  final doc = pw.Document(title: 'Accounts', author: 'ASKS');
  const small = pw.TextStyle(fontSize: 8.5);
  final bold = pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold);
  final head = pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold);

  pw.Widget table(List<String> header, List<List<String>> rows,
          {List<int> rightCols = const [], Map<int, double>? widths}) =>
      pw.TableHelper.fromTextArray(
        headers: header,
        data: rows,
        headerStyle: bold,
        cellStyle: small,
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        cellAlignments: {
          for (final c in rightCols) c: pw.Alignment.centerRight,
        },
        columnWidths: widths?.map((k, v) => MapEntry(k, pw.FlexColumnWidth(v))),
      );

  pw.Widget tb(String title, TrialBalance t) =>
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(title, style: head),
        pw.SizedBox(height: 4),
        table([
          'Account',
          'Debit',
          'Credit'
        ], [
          for (final r in t.rows)
            [r.account.title, amountOrBlank(r.debit), amountOrBlank(r.credit)],
          ['Total', formatRupees(t.totalDebit), formatRupees(t.totalCredit)],
        ], rightCols: [
          1,
          2
        ], widths: {
          0: 4,
          1: 1.5,
          2: 1.5
        }),
        pw.SizedBox(height: 14),
      ]);

  final sections = <String>{for (final l in b.statements) l.section};
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    header: (c) => c.pageNumber == 1
        ? pw.SizedBox()
        : pw.Text('$shopName · ${b.periodLabel}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
    footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${c.pageNumber} of ${c.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey))),
    build: (_) => [
      pw.Text(shopName,
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
      pw.Text('Accounts: ${b.periodLabel}'),
      pw.SizedBox(height: 16),
      // Statements first: what a bank reads.
      for (final s in sections) ...[
        pw.Text(s, style: head),
        pw.SizedBox(height: 4),
        for (final l in b.statements.where((l) => l.section == s))
          pw.Container(
            padding: pw.EdgeInsets.fromLTRB(l.indent ? 14 : 0, 3, 0, 3),
            decoration: l.total
                ? const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(width: 0.8)))
                : null,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(l.label, style: l.total ? bold : small),
                pw.Text(statementAmount(l), style: l.total ? bold : small),
              ],
            ),
          ),
        pw.SizedBox(height: 12),
      ],
      tb('Trial balance', b.trialBalance),
      pw.Text('General journal', style: head),
      pw.SizedBox(height: 4),
      table([
        'No',
        'Date',
        'Account / description',
        'Debit',
        'Credit'
      ], [
        for (final e in [...b.journal, ...b.closingEntries]) ...[
          ['${e.no}', _d(e.date), e.description, '', ''],
          for (final l in e.lines)
            [
              '',
              '',
              '${l.credit > 0 ? '      ' : '  '}${l.account.name}',
              amountOrBlank(l.debit),
              amountOrBlank(l.credit),
            ],
        ],
      ], rightCols: [
        3,
        4
      ], widths: {
        0: 0.5,
        1: 1.2,
        2: 4,
        3: 1.4,
        4: 1.4
      }),
      pw.SizedBox(height: 14),
      pw.Text('Ledgers', style: head),
      for (final g in b.ledgers()) ...[
        pw.SizedBox(height: 8),
        pw.Text(g.account.title, style: bold),
        pw.SizedBox(height: 2),
        table([
          'Date',
          'No',
          'Description',
          'Debit',
          'Credit',
          'Balance'
        ], [
          for (final p in g.postings)
            [
              _d(p.date),
              '${p.entryNo}',
              p.description,
              amountOrBlank(p.debit),
              amountOrBlank(p.credit),
              balanceText(p.balance),
            ],
        ], rightCols: [
          3,
          4,
          5
        ], widths: {
          0: 1.2,
          1: 0.5,
          2: 3.5,
          3: 1.3,
          4: 1.3,
          5: 1.5
        }),
      ],
      pw.SizedBox(height: 14),
      tb('Post-closing trial balance', b.postClosingTrialBalance),
      pw.Text('Notes', style: bold),
      for (final n in accountingNotes)
        pw.Bullet(text: n, style: const pw.TextStyle(fontSize: 9)),
    ],
  ));
  return doc.save();
}
