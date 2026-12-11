// ASKS — Dukaan Band day closing (paper Step 10, Requirement 20, Screen 11,
// section 7.3). Pure Dart: flutter test test/step_10_reports_test.dart

import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;
import 'package:asks/features/reports/models/financials.dart';

/// Today's figures before closing: the day's report + the opening cash.
class ClosingSummary {
  final ReportData day;

  /// Null when the opening cash was not entered today (counted as 0).
  final int? openingPaisa;

  const ClosingSummary({required this.day, required this.openingPaisa});

  /// Expected cash in the drawer = opening + cash in - cash out
  /// (paper Requirement 15, same as the Cash Book).
  int get expectedPaisa =>
      (openingPaisa ?? 0) + day.cashInPaisa - day.cashOutPaisa;

  /// Actual - expected: below 0 = shortage, above 0 = surplus.
  int differenceFor(int actualPaisa) => actualPaisa - expectedPaisa;
}

/// One row of table CLOSING.
class ClosingRecord {
  final String id;
  final String date; // 'YYYY-MM-DD', the shop's local day
  final int totalSalesPaisa;
  final int openingPaisa;
  final int expectedPaisa;
  final int actualPaisa;
  final int differencePaisa;
  final int newUdhaarPaisa;
  final int udhaarRecoveredPaisa;
  final int expensesPaisa;
  final bool confirmed;
  final DateTime? confirmedAt;

  const ClosingRecord({
    required this.id,
    required this.date,
    required this.totalSalesPaisa,
    required this.openingPaisa,
    required this.expectedPaisa,
    required this.actualPaisa,
    required this.differencePaisa,
    required this.newUdhaarPaisa,
    required this.udhaarRecoveredPaisa,
    required this.expensesPaisa,
    required this.confirmed,
    required this.confirmedAt,
  });

  factory ClosingRecord.fromMap(Map<String, Object?> m) {
    int i(String k) => (m[k] as num).toInt();
    final at = m['confirmed_at'] as String?;
    return ClosingRecord(
      id: m['closing_id'] as String,
      date: m['closing_date'] as String,
      totalSalesPaisa: i('total_sales'),
      openingPaisa: i('opening_cash'),
      expectedPaisa: i('expected_cash'),
      actualPaisa: i('actual_cash'),
      differencePaisa: i('difference'),
      newUdhaarPaisa: i('new_udhaar'),
      udhaarRecoveredPaisa: i('udhaar_recovered'),
      expensesPaisa: i('total_expenses'),
      confirmed: i('confirmed') == 1,
      confirmedAt: at == null ? null : parseDbTimestamp(at),
    );
  }
}

/// "Shortage Rs. 50" / "Surplus Rs. 20" / "Matches".
String differenceLabel(int differencePaisa, String Function(int) rupees) {
  if (differencePaisa < 0) return 'Shortage ${rupees(-differencePaisa)}';
  if (differencePaisa > 0) return 'Surplus ${rupees(differencePaisa)}';
  return 'Matches';
}

String _rs(int paisa) => '${(paisa / 100).round()}';

/// Paper Requirement 20: what Dukaan Band "will show/speak", in the shop
/// language ('en' | 'roman_ur' | 'ur'). [actualPaisa] null = not counted yet.
String closingSentence(ClosingSummary s, int? actualPaisa, String language) {
  final d = s.day;
  final diff = actualPaisa == null ? null : s.differenceFor(actualPaisa);
  if (language == 'ur') {
    String diffUr() => diff! < 0
        ? 'کمی ${_rs(-diff)} روپے'
        : diff > 0
            ? 'زیادہ ${_rs(diff)} روپے'
            : 'پورا ہے';
    return [
      'دن کا خلاصہ۔ آج کی فروخت ${_rs(d.salesPaisa)} روپے۔',
      'نقد آیا ${_rs(d.cashInPaisa)}، ڈیجیٹل ${_rs(d.digitalReceivedPaisa)}۔',
      'نیا ادھار ${_rs(d.udhaarGivenPaisa)}، واپس آیا ${_rs(d.udhaarRecoveredPaisa)}۔',
      'خرچے ${_rs(d.expensesPaisa)}۔',
      'دراز میں ہونے چاہییں ${_rs(s.expectedPaisa)} روپے۔',
      if (actualPaisa != null) 'گنے ${_rs(actualPaisa)}، ${diffUr()}۔',
      'اسٹاک کی مالیت ${_rs(d.stock.valuePaisa)} روپے۔',
    ].join(' ');
  }
  if (language == 'roman_ur') {
    String diffRoman() => diff! < 0
        ? 'kami ${_rs(-diff)} rupay'
        : diff > 0
            ? 'zyada ${_rs(diff)} rupay'
            : 'poora hai';
    return [
      'Din ka khulasa. Aaj ki sale ${_rs(d.salesPaisa)} rupay.',
      'Cash aaya ${_rs(d.cashInPaisa)}, digital ${_rs(d.digitalReceivedPaisa)}.',
      'Naya Udhaar ${_rs(d.udhaarGivenPaisa)}, wapas aaya '
          '${_rs(d.udhaarRecoveredPaisa)}.',
      'Kharche ${_rs(d.expensesPaisa)}.',
      'Galle mein hone chahiye ${_rs(s.expectedPaisa)} rupay.',
      if (actualPaisa != null) 'Gine ${_rs(actualPaisa)}, ${diffRoman()}.',
      'Stock ki value ${_rs(d.stock.valuePaisa)} rupay.',
    ].join(' ');
  }
  String diffEn() => diff! < 0
      ? 'shortage of Rs. ${_rs(-diff)}'
      : diff > 0
          ? 'surplus of Rs. ${_rs(diff)}'
          : 'it matches';
  return [
    'Day summary. Total sales today Rs. ${_rs(d.salesPaisa)}.',
    'Cash received Rs. ${_rs(d.cashInPaisa)}, digital Rs. '
        '${_rs(d.digitalReceivedPaisa)}.',
    'New Udhaar Rs. ${_rs(d.udhaarGivenPaisa)}, recovered Rs. '
        '${_rs(d.udhaarRecoveredPaisa)}.',
    'Expenses Rs. ${_rs(d.expensesPaisa)}.',
    'Expected cash Rs. ${_rs(s.expectedPaisa)}.',
    if (actualPaisa != null) 'Counted Rs. ${_rs(actualPaisa)}, ${diffEn()}.',
    'Stock value Rs. ${_rs(d.stock.valuePaisa)}.',
  ].join(' ');
}
