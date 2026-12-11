// ASKS — "Download Day Summary": the whole day (summary, cash count, every
// sale / payment, expenses, products, stock changes, stock left, suppliers)
// as PDF or CSV, saved on the phone (Downloads...) or shared (WhatsApp,
// Gmail, Drive...). Used by the Day Summary screen.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/features/closing/services/day_export.dart';
import 'package:asks/features/reports/services/export_service.dart';

/// Asks PDF / CSV and Save / Share, then makes the file. [countedPaisa] is
/// the cash typed so far on an open day (shown in the cash count).
Future<void> showDaySummaryExport(BuildContext context,
    {int? countedPaisa}) async {
  var pdf = true;
  final save = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Download Day Summary'.tr,
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                  'Sales, payments, Udhaar, expenses, cash count, products, '
                          'stock and suppliers of today.'
                      .tr,
                  style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.picture_as_pdf_rounded),
                      label: Text('PDF'.tr)),
                  ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.table_chart_rounded),
                      label: Text('CSV (Excel)'.tr)),
                ],
                selected: {pdf},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setSheet(() => pdf = s.first),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.download_rounded),
                  label: Text('Save on phone'.tr),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, false),
                  icon: const Icon(Icons.share_rounded),
                  label: Text('Share (WhatsApp, Email...)'.tr),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (save == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final day = await loadDaySummaryRows(countedPaisa: countedPaisa);
    const title = 'Day Summary';
    final name = 'ASKS_day_summary_${day.date}.${pdf ? 'pdf' : 'csv'}';
    final bytes = pdf
        ? await fullDayPdf(day.rows, day.shop, day.date, title: title)
        : fullDayCsvBytes(day.rows, day.shop, day.date, title: title);
    if (save) {
      final path = await FilePicker.saveFile(
        dialogTitle: 'Save Day Summary'.tr,
        fileName: name,
        bytes: bytes,
      );
      if (path != null) {
        messenger.showSnackBar(SnackBar(content: Text('${'Saved'.tr}: $name')));
      }
    } else {
      await ExportService()
          .share(bytes, name, pdf ? 'application/pdf' : 'text/csv');
    }
  } catch (e) {
    messenger
        .showSnackBar(SnackBar(content: Text('${'Could not export'.tr}: $e')));
  }
}
