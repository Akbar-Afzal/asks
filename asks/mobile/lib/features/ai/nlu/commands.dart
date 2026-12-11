// ASKS — Spoken commands that open a screen instead of making an entry.
// Paper Requirement 20 / section 7.3: the shopkeeper says "Dukaan Band" at
// the end of the day. Pure Dart: flutter test test/step_10_reports_test.dart

final _dukaanBand = [
  // Roman Urdu as phone STT writes it: dukaan / dukan / dokan, band / bandh.
  RegExp(r'\bd[uo]k(?:aa|a)n\s*bandh?\b', caseSensitive: false),
  RegExp(r'دکان\s*بند'),
  RegExp(r'\bclose\s+(?:the\s+)?(?:shop|day)\b', caseSensitive: false),
  // Same screen under its new name: "Day Summary" / "din ka khulasa".
  RegExp(r'\bday\s*summ?ary\b', caseSensitive: false),
  RegExp(r'\bdin\s+ka\s+khula?sa\b', caseSensitive: false),
  RegExp(r'دن\s*کا\s*خلاصہ'),
];

bool isDukaanBandCommand(String text) =>
    _dukaanBand.any((r) => r.hasMatch(text));
