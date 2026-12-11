// ASKS — Text-to-Speech: the app speaks back what it understood
// (paper Requirement 4 "shows/speaks", Requirement 18 "voice assistance").
// Uses the phone's own TTS voice: offline, no API key.
//
// Language per sentence:
//   en        English sentence, English voice
//   ur        Urdu-script sentence, Urdu voice
//   roman_ur  Urdu voice reading the Urdu sentence (the same words, spoken
//             as Urdu) — the screen keeps showing Roman Urdu
// A phone without the Urdu voice *installed* (Google TTS lists Urdu but
// the voice data may not be downloaded, which made it silent) hears the
// Roman Urdu sentence with an Indian-English voice instead, and
// [urduVoiceMissing] turns true so the screen can say how to add it.
//
// Ask (the chatbot) passes force: true — it has its own speaker button —
// so Settings > Speak replies only silences the other screens. Ask also
// listens to [onStart] / [onProgress] / [onDone] to write the answer on
// screen while it is being spoken.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_tts/flutter_tts.dart';

import '../../../core/settings/app_settings.dart';

import '../../customers/models/credit_check.dart';
import '../models/parsed_entry.dart';
import '../nlu/summary.dart';

class VoiceReplyService {
  final _tts = FlutterTts();

  /// Shared by every screen: checked once per app run.
  static bool? _hasUrduVoice;

  /// The phone answered the check (a phone / test without the TTS plugin
  /// does not: then no "install" help is shown).
  static bool _checked = false;

  /// True once the phone told us it has no Urdu voice installed.
  static bool get urduVoiceMissing => _checked && _hasUrduVoice == false;

  /// MainActivity.kt: opens the phone's voice-data install screen.
  static const _channel = MethodChannel('asks/tts');

  /// Opens Google's "Install voice data" screen (or its Play Store page /
  /// the phone's Text-to-speech settings). Android never lets an app
  /// install a voice silently: the shopkeeper taps "Urdu > Download".
  /// Returns false when nothing could be opened.
  static Future<bool> openUrduVoiceInstall() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final r = await _channel.invokeMethod<String>('installVoiceData');
      return r != null && r != 'none';
    } catch (_) {
      return false;
    }
  }

  /// Is the Urdu voice installed? [fresh]: ask the phone again (after the
  /// shopkeeper comes back from the install screen) instead of the answer
  /// remembered for this app run.
  Future<bool> hasUrduVoice({bool fresh = false}) {
    if (fresh) _hasUrduVoice = null;
    return _urduVoice();
  }

  /// Speaking started (after the voice was set).
  void Function()? onStart;

  /// 0..1: how much of the sentence has been spoken (Android 8+ reports
  /// each word; other phones only start and done).
  void Function(double done)? onProgress;

  /// Finished, stopped or failed.
  void Function()? onDone;

  bool _handlersSet = false;

  void _setHandlers() {
    if (_handlersSet) return;
    _handlersSet = true;
    try {
      _tts.setStartHandler(() => onStart?.call());
      _tts.setProgressHandler((text, start, end, word) {
        if (text.isNotEmpty) onProgress?.call(end / text.length);
      });
      _tts.setCompletionHandler(() => onDone?.call());
      _tts.setCancelHandler(() => onDone?.call());
      _tts.setErrorHandler((_) => onDone?.call());
    } catch (_) {}
  }

  Future<void> speak(ParsedEntry entry, String language) =>
      _speak((lang) => understoodSentence(entry, lang), language, wait: false);

  /// Step 8: "I understood ... Is this correct?". Completes when the phone
  /// has finished speaking, so listening for "Haan / Nahi" starts after it
  /// and does not hear the phone's own voice.
  /// Step 9: a credit warning / block in [credit] is said before the
  /// question.
  Future<void> ask(ParsedEntry entry, String language,
          {required bool complete, CreditCheck? credit}) =>
      _speak(
        (lang) => [
          understoodSentence(entry, lang),
          if (credit != null) creditSentence(credit, lang),
          verifyQuestion(lang,
              complete: complete, blocked: credit?.isBlocked ?? false),
        ].where((s) => s.isNotEmpty).join(' '),
        language,
        wait: true,
      );

  /// Any sentence given per language (Step 10: the Day Summary).
  /// [force]: speak even when Settings > Speak replies is off.
  Future<void> say(String Function(String language) sentence, String language,
          {bool force = false}) =>
      _speak(sentence, language, wait: false, force: force);

  /// Like [say], but completes when the phone has finished speaking (Ask's
  /// hands-free mode listens again only after that).
  Future<void> sayAndWait(
          String Function(String language) sentence, String language,
          {bool force = false}) =>
      _speak(sentence, language, wait: true, force: force);

  bool get _android => !kIsWeb && Platform.isAndroid;

  /// Installed, not only "known": Google TTS lists Urdu before its voice
  /// data is downloaded, and then speaks nothing.
  Future<bool> _urduVoice() async {
    if (_hasUrduVoice != null) return _hasUrduVoice!;
    var ok = false;
    _checked = false;
    try {
      ok = _android
          ? await _tts.isLanguageInstalled('ur-PK') == true
          : await _tts.isLanguageAvailable('ur-PK') == true;
      _checked = true;
    } catch (_) {
      try {
        ok = await _tts.isLanguageAvailable('ur-PK') == true;
        _checked = true;
      } catch (_) {}
    }
    return _hasUrduVoice = ok;
  }

  Future<void> _speak(
      String Function(String language) sentence, String language,
      {required bool wait, bool force = false}) async {
    // Settings > Speak replies off: the sentence is still on screen.
    if (!force && !AppSettings.instance.voiceReplies) {
      onDone?.call();
      return;
    }
    _setHandlers();
    try {
      await _tts.stop();
      if (language == 'en') {
        await _say(sentence('en'), const ['en-US', 'en-GB', 'en-IN'], wait);
        return;
      }
      if (await _urduVoice()) {
        await _say(sentence('ur'), const ['ur-PK', 'ur-IN', 'ur'], wait);
      } else {
        await _say(
            sentence('roman_ur'), const ['en-IN', 'hi-IN', 'en-US'], wait);
      }
    } catch (_) {
      // Speaking is a help, not a must: the same sentence is on screen.
      onDone?.call();
    }
  }

  /// Sets the first voice in [locales] the phone accepts, then speaks. If
  /// the phone refuses (a stuck earlier utterance), stops and tries once
  /// more.
  Future<void> _say(String text, List<String> locales, bool wait) async {
    if (text.trim().isEmpty) {
      onDone?.call();
      return;
    }
    await _tts.awaitSpeakCompletion(wait);
    for (final l in locales) {
      try {
        final r = await _tts.setLanguage(l);
        if (r == 1 || r == true || r == null) break;
      } catch (_) {}
    }
    await _tts.setSpeechRate(0.45); // slower, easier to follow
    await _tts.setVolume(1.0);
    // A voice that never reports "done" must not block listening forever.
    final limit = Duration(seconds: 20 + text.length ~/ 8);
    var r = await _tts.speak(text).timeout(limit, onTimeout: () => 1);
    if (r == 0) {
      await _tts.stop();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      r = await _tts.speak(text).timeout(limit, onTimeout: () => 1);
    }
    if (r == 0) onDone?.call();
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    onDone?.call();
  }
}
