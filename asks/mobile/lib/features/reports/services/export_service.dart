import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'package:asks/features/reports/models/financial_statement.dart';
import 'package:asks/features/reports/models/financials.dart';

/// Paper Screen 10: [ Export PDF ] [ Export CSV ]. The file is made on the
/// phone and handed to the phone's share sheet (WhatsApp, Gmail, Files...).
/// USER DECISION (Step 10): packages 'pdf' and 'share_plus'. Nothing is
/// sent anywhere unless the shopkeeper picks an app in the share sheet.
class ExportService {
  static String fileBase(ReportData d) =>
      'ASKS_financial_${d.period.fromSql}_${d.period.toSql}';

  Uint8List csvBytes(ReportData d, String shopName) =>
      // BOM so Excel opens the UTF-8 file with the right letters.
      Uint8List.fromList(utf8.encode('﻿${statementCsv(d, shopName)}'));

  /// Built-in PDF font: Latin letters only (an Urdu shop name would not
  /// show). All labels are English, like the rest of the UI until Step 22.
  Future<Uint8List> pdfBytes(ReportData d, String shopName) async {
    final doc = pw.Document(title: 'Financial statement', author: 'ASKS');
    final lines = statementLines(d);
    final sections = <String>{for (final l in lines) l.section};

    pw.Widget row(StatementLine l) => pw.Container(
          padding: pw.EdgeInsets.fromLTRB(l.indent ? 14 : 0, 4, 0, 4),
          decoration: l.total
              ? const pw.BoxDecoration(
                  border: pw.Border(top: pw.BorderSide(width: 0.8)))
              : null,
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(l.label,
                  style: pw.TextStyle(
                      fontWeight: l.total ? pw.FontWeight.bold : null)),
              pw.Text(statementAmount(l),
                  style: pw.TextStyle(
                      fontWeight: l.total ? pw.FontWeight.bold : null)),
            ],
          ),
        );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (_) => [
          pw.Text(shopName,
              style:
                  pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.Text('Financial statement'),
          pw.Text('${d.period.label}: ${d.period.range}'),
          pw.SizedBox(height: 16),
          for (final s in sections) ...[
            pw.Text(s,
                style:
                    pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            for (final l in lines.where((l) => l.section == s)) row(l),
            pw.SizedBox(height: 14),
          ],
          pw.Text('Notes',
              style:
                  pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          for (final n in statementNotes(d))
            pw.Bullet(text: n, style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    );
    return doc.save();
  }

  Future<void> share(Uint8List bytes, String fileName, String mimeType) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
      fileNameOverrides: [fileName],
      subject: fileName,
    ));
  }
}
