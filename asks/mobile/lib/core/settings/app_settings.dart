// ASKS — App settings (Settings screen): look of the app and a few
// switches, kept on this phone with shared_preferences. Shop data (name,
// language, PINs) stays in the database; these are per-phone choices.
//
// AppSettings.instance is a ChangeNotifier: AsksApp listens to it, so a new
// theme or text size shows at once on every screen.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/tr.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  static const _kTheme = 'theme_mode';
  static const _kTextScale = 'text_scale';
  static const _kVoice = 'voice_replies';
  static const _kAutoReminders = 'auto_reminders';
  static const _kLastBackup = 'last_backup_at';
  static const _kAppLanguage = 'app_language';
  static const _kAssistantLanguage = 'assistant_language';
  static const _kSpeakLanguage = 'speak_language';

  /// Languages of the app's screens.
  static const appLanguages = {'en': 'English', 'ur': 'اردو'};

  /// Languages of the Ask chatbot (typing, speaking, answers and voice).
  static const assistantLanguages = {
    'en': 'English',
    'roman_ur': 'Roman Urdu',
    'ur': 'اردو',
  };

  /// Text size choices shown in Settings.
  static final textScales = <double, String>{
    0.9: 'Small',
    1.0: 'Normal',
    1.15: 'Large',
    1.3: 'Extra large',
  };

  ThemeMode _themeMode = ThemeMode.light;
  double _textScale = 1.0;
  bool _voiceReplies = true;
  bool _autoReminders = true;
  DateTime? _lastBackupAt;
  String _appLanguage = 'en';
  String? _assistantLanguage;
  String? _speakLanguage;

  ThemeMode get themeMode => _themeMode;

  /// 'en' or 'ur': the language of the app's screens.
  String get appLanguage => _appLanguage;

  /// 'en' | 'roman_ur' | 'ur', or null to follow the shop's language.
  String? get assistantLanguage => _assistantLanguage;

  /// The Speak screen's language (mic, spoken reply, "Haan / Nahi"), kept
  /// apart from the chatbot's: Ask in English, Speak in Urdu is fine.
  /// 'en' | 'roman_ur' | 'ur', or null to follow the shop's language.
  String? get speakLanguage => _speakLanguage;
  double get textScale => _textScale;

  /// The phone speaks back what it understood (Speak / Ask / Dukaan Band).
  bool get voiceReplies => _voiceReplies;

  /// Automatic Udhaar payment reminders (SMS + notification).
  bool get autoReminders => _autoReminders;

  DateTime? get lastBackupAt => _lastBackupAt;

  SharedPreferences? _prefs;

  Future<SharedPreferences?> _store() async {
    try {
      return _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {
      // No storage (tests, a broken plugin): settings work for this run.
      return null;
    }
  }

  /// Reads the saved choices. Call once before runApp.
  Future<void> load() async {
    final p = await _store();
    if (p == null) return;
    // "Phone" (follow the phone) was removed from Settings: a phone in
    // dark mode made it look the same as Dark. Old choices become Light.
    _themeMode = switch (p.getString(_kTheme)) {
      'dark' => ThemeMode.dark,
      _ => ThemeMode.light,
    };
    final lang = p.getString(_kAppLanguage);
    _appLanguage = appLanguages.containsKey(lang) ? lang! : 'en';
    AppLang.code = _appLanguage;
    final ask = p.getString(_kAssistantLanguage);
    _assistantLanguage = assistantLanguages.containsKey(ask) ? ask : null;
    final speak = p.getString(_kSpeakLanguage);
    _speakLanguage = assistantLanguages.containsKey(speak) ? speak : null;
    final scale = p.getDouble(_kTextScale) ?? 1.0;
    _textScale = textScales.containsKey(scale) ? scale : 1.0;
    _voiceReplies = p.getBool(_kVoice) ?? true;
    _autoReminders = p.getBool(_kAutoReminders) ?? true;
    final last = p.getString(_kLastBackup);
    _lastBackupAt = last == null ? null : DateTime.tryParse(last);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    await (await _store())?.setString(_kTheme, mode.name);
  }

  /// Changes every screen's language. The Ask chatbot follows it ('ur' ->
  /// Urdu, 'en' -> English); it can still be set on its own.
  Future<void> setAppLanguage(String code) async {
    if (!appLanguages.containsKey(code)) return;
    _appLanguage = code;
    _assistantLanguage = code;
    AppLang.code = code;
    notifyListeners();
    final p = await _store();
    await p?.setString(_kAppLanguage, code);
    await p?.setString(_kAssistantLanguage, code);
  }

  Future<void> setAssistantLanguage(String code) async {
    if (!assistantLanguages.containsKey(code)) return;
    _assistantLanguage = code;
    notifyListeners();
    await (await _store())?.setString(_kAssistantLanguage, code);
  }

  Future<void> setSpeakLanguage(String code) async {
    if (!assistantLanguages.containsKey(code)) return;
    _speakLanguage = code;
    notifyListeners();
    await (await _store())?.setString(_kSpeakLanguage, code);
  }

  Future<void> setTextScale(double scale) async {
    _textScale = scale;
    notifyListeners();
    await (await _store())?.setDouble(_kTextScale, scale);
  }

  Future<void> setVoiceReplies(bool on) async {
    _voiceReplies = on;
    notifyListeners();
    await (await _store())?.setBool(_kVoice, on);
  }

  Future<void> setAutoReminders(bool on) async {
    _autoReminders = on;
    notifyListeners();
    await (await _store())?.setBool(_kAutoReminders, on);
  }

  Future<void> markBackedUp(DateTime at) async {
    _lastBackupAt = at;
    notifyListeners();
    await (await _store())?.setString(_kLastBackup, at.toIso8601String());
  }

  /// For the background reminder task, which runs without the app's
  /// memory: reads the switch straight from storage. Defaults to on.
  static Future<bool> autoRemindersEnabled() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload();
      return p.getBool(_kAutoReminders) ?? true;
    } catch (_) {
      return instance._autoReminders;
    }
  }
}
