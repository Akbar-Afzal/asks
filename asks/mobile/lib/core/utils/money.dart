// ASKS — Money helpers (Step 3)
// Paisa hamesha integer paise mein store hota hai (Rs. 500 = 50000).
// Screen par rupay dikhte hain; yahan dono taraf ka tarjuma hota hai.

/// Dukaandar ka likha hua amount ("390", "390.5", "1,000") integer paise mein.
/// Galat text par null deta hai.
int? parseRupeesToPaisa(String text) {
  final t = text.trim().replaceAll(',', '');
  if (t.isEmpty) return null;
  final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final rupees = int.parse(m.group(1)!);
  final fraction = (m.group(2) ?? '').padRight(2, '0');
  return rupees * 100 + int.parse(fraction);
}

/// Integer paise ko "Rs. 1,000" ya "Rs. 390.50" ki shakal mein.
String formatRupees(int paisa) {
  final negative = paisa < 0;
  final abs = paisa.abs();
  final rupees = (abs ~/ 100).toString();
  final fraction = abs % 100;

  final grouped = StringBuffer();
  for (var i = 0; i < rupees.length; i++) {
    if (i > 0 && (rupees.length - i) % 3 == 0) grouped.write(',');
    grouped.write(rupees[i]);
  }
  final fractionPart =
      fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}Rs. $grouped$fractionPart';
}
