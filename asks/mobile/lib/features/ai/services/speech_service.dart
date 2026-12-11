// ASKS — Speech-to-Text (paper Step 7, Requirement 2 "Voice Transaction
// Entry"). Uses the phone's own recognizer (Google on Android): no API key.
// Urdu -> Urdu script; Roman Urdu and English -> Latin letters.

import 'package:speech_to_text/speech_to_text.dart';

class SpeechService {
  final _stt = SpeechToText();

  /// Locale per spoken language. 'en_IN' writes Urdu speech as Roman Urdu
  /// ("teen kilo cheeni"), which matches Khata names typed in English.
  static const localeFor = {
    'ur': 'ur_PK',
    'roman_ur': 'en_IN',
    'en': 'en_US',
  };

  void Function(String status)? _onStatus;
  void Function(String error)? _onError;

  bool get isListening => _stt.isListening;

  /// False when the phone has no recognizer or the mic is not allowed.
  Future<bool> init({
    required void Function(String status) onStatus,
    required void Function(String error) onError,
  }) {
    _onStatus = onStatus;
    _onError = onError;
    _useMyCallbacks();
    return _stt.initialize(
      onStatus: onStatus,
      onError: (e) => onError(e.errorMsg),
    );
  }

  // The plugin is one shared object and a second initialize() keeps the
  // first screen's callbacks. Speak and AI Verification both listen, so
  // each one puts its own callbacks back before it listens.
  void _useMyCallbacks() {
    _stt.statusListener = _onStatus;
    _stt.errorListener = _onError == null ? null : (e) => _onError!(e.errorMsg);
  }

  /// Other spellings of the same language a phone may list.
  static const _alternatives = {
    'ur_PK': ['ur_PK', 'ur_IN', 'ur'],
    'en_IN': ['en_IN', 'en_PK', 'en_GB', 'en_US'],
    'en_US': ['en_US', 'en_GB', 'en_IN'],
  };

  /// True for the recognizer's "this language is not here" errors: the
  /// screen then shows how to add Urdu to the mic.
  static bool isLanguageError(String error) =>
      error.contains('language_not_supported') ||
      error.contains('language_unavailable');

  /// Falls back to the phone's default language if [language] is missing.
  /// Returns false when the phone has no recognizer for [language] (e.g.
  /// Urdu not downloaded), so the screen can say so.
  /// Urdu is always asked for: many phones leave it out of the list (that
  /// list is only the offline languages) while Google's online recognizer
  /// — the one Gboard uses — writes Urdu script fine. Only a real
  /// [isLanguageError] from the recognizer means the mic has no Urdu.
  Future<bool> listen({
    required String language,
    required void Function(String words, bool isFinal) onWords,
  }) async {
    _useMyCallbacks();
    final wanted = localeFor[language] ?? 'en_US';
    var installed = const <String>[];
    try {
      installed = [
        for (final l in await _stt.locales())
          l.localeId.replaceAll('-', '_').toLowerCase()
      ];
    } catch (_) {}
    String? use;
    for (final c in _alternatives[wanted] ?? [wanted]) {
      if (installed.contains(c.toLowerCase())) {
        use = c;
        break;
      }
    }
    // The list can be empty on some phones even when the language works:
    // then just ask for the wanted one. Urdu: ask for it even when it is
    // not listed (see above).
    final urdu = wanted == 'ur_PK';
    final hasIt = use != null || installed.isEmpty || urdu;
    use ??= (installed.isEmpty || urdu) ? wanted : null;
    await _stt.listen(
      onResult: (r) => onWords(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        localeId: use,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
    );
    return hasIt;
  }

  Future<void> stop() => _stt.stop();

  Future<void> cancel() => _stt.cancel();
}
