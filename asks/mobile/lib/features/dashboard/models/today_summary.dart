// ASKS — Aaj ka hisaab, Dashboard ke liye (Step 3). Sab amounts paise mein.

class TodaySummary {
  final int sales;
  final int cash;
  final int easypaisa;
  final int jazzcash;
  final int bank;
  final int udhaar; // naya udhaar (credit) jo aaj diya gaya

  const TodaySummary({
    required this.sales,
    required this.cash,
    required this.easypaisa,
    required this.jazzcash,
    required this.bank,
    required this.udhaar,
  });
}
