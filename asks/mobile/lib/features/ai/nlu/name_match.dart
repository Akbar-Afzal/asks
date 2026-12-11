// ASKS — Same name in Urdu script and Roman letters ("اسلم" = "Aslam").
// The mic writes Urdu script when Urdu is chosen, but Khata names are
// usually typed in English letters. Both are turned into a "skeleton" of
// consonants (vowels and silent letters left out, a doubled letter once),
// and the skeletons are compared:
//   اسلم -> slm,  Aslam -> slm
//   علی رضا -> l rz,  Ali Raza -> l rz
//   خان -> kn,  Khan -> kn
// Pure Dart.

/// Urdu letter -> its Roman consonant ('' = vowel or silent).
const _urduLetters = <String, String>{
  'ا': '', 'آ': '', 'أ': '', 'ع': '', 'ء': '', 'ئ': '', //
  'و': '', 'ی': '', 'ے': '', 'ي': '', 'ى': '', 'ہ': '', 'ھ': '', 'ة': '',
  'ه': '',
  'ب': 'b', 'پ': 'p', 'ت': 't', 'ٹ': 't', 'ط': 't', //
  'ث': 's', 'س': 's', 'ص': 's', 'ش': 's', //
  'ج': 'j', 'چ': 'c', 'ح': '', 'خ': 'k', //
  'د': 'd', 'ڈ': 'd', 'ذ': 'z', 'ز': 'z', 'ض': 'z', 'ظ': 'z', 'ژ': 'z', //
  'ر': 'r', 'ڑ': 'r', 'غ': 'g', 'ف': 'f', 'ق': 'k', 'ک': 'k', 'ك': 'k', //
  'گ': 'g', 'ل': 'l', 'م': 'm', 'ن': 'n', 'ں': 'n',
};

final _urduScript = RegExp(r'[؀-ۿ]');

/// True when [s] has Urdu / Arabic letters.
bool hasUrduScript(String s) => _urduScript.hasMatch(s);

String _skeletonWord(String w) {
  final b = StringBuffer();
  if (hasUrduScript(w)) {
    for (final ch in w.split('')) {
      b.write(_urduLetters[ch] ?? '');
    }
  } else {
    final s = w
        .toLowerCase()
        .replaceAll('kh', 'k')
        .replaceAll('gh', 'g')
        .replaceAll('sh', 's')
        .replaceAll('ch', 'c')
        .replaceAll('ph', 'f')
        .replaceAll('q', 'k');
    for (final ch in s.split('')) {
      // Vowels, h, w, v and y are written differently in each script.
      if ('aeiouhwvy'.contains(ch)) continue;
      if (RegExp(r'[a-z]').hasMatch(ch)) b.write(ch);
    }
  }
  // A doubled letter counts once ("Bilal" = "بلال").
  final out = StringBuffer();
  final s = b.toString();
  for (var i = 0; i < s.length; i++) {
    if (i == 0 || s[i] != s[i - 1]) out.write(s[i]);
  }
  return out.toString();
}

/// "Ali Raza" -> "l rz".
String nameSkeleton(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .map(_skeletonWord)
    .where((w) => w.isNotEmpty)
    .join(' ');

/// The one name in [names] that [heard] (Urdu script) stands for, or null
/// when none or more than one fits (then it is better to ask).
String? matchUrduName(String heard, List<String> names) {
  if (!hasUrduScript(heard)) return null;
  final k = nameSkeleton(heard);
  // Two letters or more, so "علی" (l) does not match every "Ali".
  if (k.replaceAll(' ', '').length < 2) return null;
  final hits = [
    for (final n in names)
      if (!hasUrduScript(n) && nameSkeleton(n) == k) n,
  ];
  return hits.length == 1 ? hits.first : null;
}
