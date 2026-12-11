// ASKS — The shopkeeper's spoken answer on the AI Verification screen
// (paper Step 8, Problem 4: the shopkeeper can say "Haan" or "Nahi").
// Pure Dart, no phone needed: flutter test test/step_8_verify_test.dart
//
// Edit wins over Reject, Reject wins over Confirm, so "theek nahi" is
// Reject and "nahi, badlo" is Edit.

enum VerifyAnswer { confirm, edit, reject, unclear }

const _editWords = {
  'edit',
  'badlo',
  'badal',
  'badlein',
  'badlen',
  'tabdeel',
  'change',
  'correct',
  'بدلو',
  'بدلیں',
  'تبدیل',
  'ایڈٹ',
};

const _rejectWords = {
  'nahi',
  'nahin',
  'nai',
  'nahee',
  'nahii',
  'no',
  'nope',
  'ghalat',
  'galat',
  'wrong',
  'reject',
  'cancel',
  'mat',
  'نہیں',
  'غلط',
  'مت',
};

const _confirmWords = {
  'haan',
  'han',
  'haa',
  'ha',
  'haanji',
  'hanji',
  'ji',
  'jee',
  'jii',
  'yes',
  'yeah',
  'yep',
  'ok',
  'okay',
  'theek',
  'thik',
  'sahi',
  'bilkul',
  'confirm',
  'save',
  'ہاں',
  'ہان',
  'جی',
  'ٹھیک',
  'صحیح',
  'درست',
  'بالکل',
};

VerifyAnswer parseVerifyAnswer(String text) {
  final words = text
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toSet();
  if (words.any(_editWords.contains)) return VerifyAnswer.edit;
  if (words.any(_rejectWords.contains)) return VerifyAnswer.reject;
  if (words.any(_confirmWords.contains)) return VerifyAnswer.confirm;
  return VerifyAnswer.unclear;
}
