// ASKS — Speak / Photo entry (paper Step 7)
// Voice -> STT -> text, or photo -> OCR -> text; then the NLU picks out
// customer, items, amount and payment and shows it.
// NOTHING is saved here: NEXT opens the AI Verification screen (Step 8),
// where the shopkeeper confirms, edits or rejects it. A spoken entry that
// was understood opens it by itself, so the shopkeeper can answer by voice.
// Step 10: saying "Dukaan Band" opens the day closing instead.

import 'package:flutter/material.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/big_button.dart';
import '../../closing/screens/dukaan_band_screen.dart';
import '../nlu/commands.dart';
import '../models/parsed_entry.dart';
import '../services/ai_context_service.dart';
import '../services/ocr_service.dart';
import '../services/speech_service.dart';
import '../services/voice_reply_service.dart';
import 'ai_verification_screen.dart';
import 'understood_card.dart';
import 'urdu_voice_help.dart';

enum AiInput { voice, photo }

class AiEntryScreen extends StatefulWidget {
  final String shopId;
  final String userId;
  final AiInput input;

  const AiEntryScreen({
    super.key,
    required this.shopId,
    required this.userId,
    required this.input,
  });

  @override
  State<AiEntryScreen> createState() => _AiEntryScreenState();
}

class _AiEntryScreenState extends State<AiEntryScreen> {
  static const _spokenLanguages = {
    'ur': 'اردو',
    'roman_ur': 'Roman Urdu',
    'en': 'English',
  };
  static const _languageShort = {'en': 'EN', 'roman_ur': 'RU', 'ur': 'اردو'};

  final _speech = SpeechService();
  final _ocr = OcrService();
  final _reply = VoiceReplyService();
  final _text = TextEditingController();

  AiContext? _ctx;
  ParsedEntry? _entry;
  /// Speak's own language (Settings keeps it apart from Ask's): the mic
  /// listens in it, the reply is spoken in it, and AI Verification asks
  /// "Is this correct?" in it.
  String _spokenLanguage = 'roman_ur';
  bool _micLanguageMissing = false;
  bool _speechReady = false;
  bool _listening = false;
  bool _reading = false;
  bool _verifying = false;
  bool _dukaanBand = false; // the text is the "Dukaan Band" command
  String? _error;
  String? _notice;

  bool get _isVoice => widget.input == AiInput.voice;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    // Errors here only mean the plugin never started; nothing to clean.
    if (_speechReady) _speech.cancel().catchError((_) {});
    _reply.stop();
    if (!_isVoice) _ocr.dispose().catchError((_) {});
    _text.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final ctx = await AiContextService().load(widget.shopId);
      if (!mounted) return;
      setState(() {
        _ctx = ctx;
        _spokenLanguage = AppSettings.instance.speakLanguage ?? ctx.language;
      });
      await _checkUrduVoice();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load the Khata: $e');
      return;
    }
    if (_isVoice) {
      final ready = await _speech.init(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => _listening = false);
          }
        },
        onError: (error) {
          if (!mounted) return;
          if (SpeechService.isLanguageError(error)) {
            // The mic really has no Urdu: the help box says how to add it.
            setState(() {
              _listening = false;
              _micLanguageMissing = true;
            });
            return;
          }
          setState(() {
            _listening = false;
            _error =
                error == 'error_no_match' || error == 'error_speech_timeout'
                    ? 'Nothing was heard. Tap the mic and speak again.'
                    : 'Voice error: $error';
          });
        },
      ).catchError((_) => false);
      if (!mounted) return;
      setState(() {
        _speechReady = ready;
        if (!ready) {
          _error = 'Voice is not available on this phone (or the mic is '
              'not allowed). You can type below.';
        }
      });
      if (ready) await _listen();
    } else {
      await _readPhoto(fromCamera: true);
    }
  }

  /// Not English: find out now whether the Urdu voice is installed, so the
  /// "Install Urdu voice" help shows before anything is spoken.
  Future<void> _checkUrduVoice() async {
    if (_spokenLanguage == 'en') return;
    await _reply.hasUrduVoice();
    if (mounted) setState(() {});
  }

  /// The shopkeeper picks another language (chips or the top-right button):
  /// stops the mic, remembers it for next time, and says one sentence in it.
  Future<void> _setLanguage(String code) async {
    if (code == _spokenLanguage) return;
    if (_listening) await _speech.cancel().catchError((_) {});
    await _reply.stop();
    await AppSettings.instance.setSpeakLanguage(code);
    if (!mounted) return;
    setState(() {
      _spokenLanguage = code;
      _listening = false;
      _micLanguageMissing = false;
    });
    await _checkUrduVoice();
    _reply.say(
        (l) => l == 'ur'
            ? 'اب میں اردو میں سنوں گا اور بولوں گا۔'
            : l == 'roman_ur'
                ? 'Ab main Roman Urdu mein sununga aur bolunga.'
                : 'I will now listen and speak in English.',
        code);
  }

  Future<void> _listen() async {
    await _reply.stop();
    setState(() {
      _listening = true;
      _error = null;
      _notice = null;
      _entry = null;
      _text.clear();
    });
    try {
      final hasLanguage = await _speech.listen(
        language: _spokenLanguage,
        onWords: (words, isFinal) {
          if (!mounted) return;
          setState(() => _text.text = words);
          if (isFinal) _understand(fromInput: true);
        },
      );
      if (mounted) setState(() => _micLanguageMissing = !hasLanguage);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _listening = false;
        _error = 'Could not start listening: $e';
      });
    }
  }

  Future<void> _stopListening() async {
    await _speech.stop();
    if (mounted) setState(() => _listening = false);
  }

  Future<void> _readPhoto({required bool fromCamera}) async {
    await _reply.stop();
    setState(() {
      _reading = true;
      _error = null;
      _notice = null;
    });
    try {
      final text = await _ocr.pickAndRead(fromCamera: fromCamera);
      if (!mounted) return;
      if (text == null) {
        setState(() => _reading = false);
        return;
      }
      setState(() {
        _reading = false;
        _text.text = text;
      });
      if (text.trim().isEmpty) {
        setState(() {
          _entry = null;
          _error = 'No text found in the photo. Try a clearer photo.';
        });
      } else {
        _understand(fromInput: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _error = 'Could not read the photo: $e';
      });
    }
  }

  /// [fromInput]: the text just came from the mic or the camera (not
  /// typed). Not understood -> say so. Understood by voice -> open AI
  /// Verification by itself; it speaks the entry and asks "Is this correct?".
  void _understand({required bool fromInput}) {
    final ctx = _ctx;
    if (ctx == null) return;
    final entry = ctx.parser.parse(_text.text);
    final command = isDukaanBandCommand(_text.text);
    setState(() {
      _dukaanBand = command;
      _entry = (_text.text.trim().isEmpty || command) ? null : entry;
    });
    if (command) {
      if (fromInput && _isVoice) _openDukaanBand();
      return;
    }
    if (!fromInput || _entry == null) return;
    if (entry.kind == EntryKind.unknown) {
      _reply.speak(entry, _spokenLanguage);
    } else if (_isVoice) {
      _next();
    }
  }

  Future<void> _openDukaanBand() async {
    if (_verifying) return;
    _verifying = true;
    await _reply.stop();
    if (_listening) await _stopListening();
    if (!mounted) return;
    final closed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            DukaanBandScreen(userId: widget.userId, speakOnOpen: true),
      ),
    );
    _verifying = false;
    if (!mounted) return;
    if (closed == true) Navigator.of(context).pop(true);
  }

  Future<void> _next() async {
    if (_dukaanBand) return _openDukaanBand();
    final e = _entry;
    final ctx = _ctx;
    if (e == null || ctx == null || e.kind == EntryKind.unknown) return;
    if (_verifying) return;
    _verifying = true;
    await _reply.stop();
    if (_listening) await _stopListening();
    if (!mounted) return;

    final result = await Navigator.of(context).push<VerifyResult>(
      MaterialPageRoute(
        builder: (_) => AiVerificationScreen(
          shopId: widget.shopId,
          userId: widget.userId,
          entry: e,
          language: _spokenLanguage,
          listenForAnswer: _isVoice && _speechReady,
        ),
      ),
    );
    _verifying = false;
    if (!mounted) return;
    if (result == VerifyResult.saved) {
      Navigator.of(context).pop(true);
    } else if (result == VerifyResult.rejected) {
      setState(() {
        _entry = null;
        _text.clear();
        _error = null;
        _notice = _isVoice
            ? 'Rejected: nothing was saved. Tap the mic and speak again.'
            : 'Rejected: nothing was saved. Take another photo.';
      });
    }
  }

  // ---- UI ----

  // The app's Khata green (AppColors), like the dashboard and Ask.
  static const _voiceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.brandDark, AppColors.seed, AppColors.brandLight],
  );
  static const _photoGradient = _voiceGradient;

  Widget _hero({required Gradient gradient, required List<Widget> children}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
                color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6)),
          ],
        ),
        child: Column(children: children),
      );

  Widget _voiceControls() {
    final ready = _speechReady;
    return _hero(gradient: _voiceGradient, children: [
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.translate_rounded, size: 18, color: Colors.white70),
        SizedBox(width: 6),
        Text('Speaking language',
            style: TextStyle(
                fontSize: 14,
                color: Colors.white70,
                fontWeight: FontWeight.w600)),
      ]),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final l in _spokenLanguages.entries)
            ChoiceChip(
              label: Text(l.value),
              selected: _spokenLanguage == l.key,
              showCheckmark: false,
              labelStyle: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: _spokenLanguage == l.key
                      ? AppColors.seed
                      : Colors.white),
              selectedColor: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.15),
              side: const BorderSide(color: Colors.white54),
              onSelected: (_) => _setLanguage(l.key),
            ),
        ],
      ),
      const SizedBox(height: 20),
      SizedBox(
        width: 150,
        height: 150,
        child: Stack(alignment: Alignment.center, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: _listening ? 150 : 128,
            height: _listening ? 150 : 128,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: _listening ? 0.25 : 0.14),
            ),
          ),
          if (_listening)
            const SizedBox(
              width: 132,
              height: 132,
              child: CircularProgressIndicator(
                  strokeWidth: 3, color: Colors.white),
            ),
          SizedBox(
            width: 104,
            height: 104,
            child: ElevatedButton(
              key: const Key('mic'),
              style: ElevatedButton.styleFrom(
                shape: const CircleBorder(),
                elevation: 6,
                backgroundColor: _listening ? Colors.red : Colors.white,
                foregroundColor:
                    _listening ? Colors.white : AppColors.seed,
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.5),
              ),
              onPressed:
                  !ready ? null : (_listening ? _stopListening : _listen),
              child: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded,
                  size: 52),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Text(
        _listening
            ? switch (_spokenLanguage) {
                'ur' => 'سن رہا ہوں... اب بولیں',
                'roman_ur' => 'Sun raha hoon... ab bolein',
                _ => 'Listening... speak now',
              }
            : switch (_spokenLanguage) {
                'ur' =>
                  'مائیک دبائیں اور سودا بتائیں، جیسے "اسلم کو تین کلو چینی ادھار دی"',
                'roman_ur' => 'Mic dabayein aur sauda batayein, jaise '
                    '"Aslam ko teen kilo cheeni udhaar di"',
                _ => 'Tap the mic and say the sale, e.g. '
                    '"Aslam ko teen kilo cheeni udhaar di"',
              },
        textDirection:
            _spokenLanguage == 'ur' ? TextDirection.rtl : TextDirection.ltr,
        textAlign: TextAlign.center,
        style: const TextStyle(
            fontSize: 15.5, color: Colors.white, fontWeight: FontWeight.w500),
      ),
    ]);
  }

  Widget _photoTile(String label, IconData icon, VoidCallback? onPressed) =>
      Expanded(
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          elevation: 3,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor:
                      AppColors.seed.withValues(alpha: 0.12),
                  child: Icon(icon, size: 30, color: AppColors.seed),
                ),
                const SizedBox(height: 8),
                Text(label,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      );

  Widget _photoControls() {
    return _hero(gradient: _photoGradient, children: [
      const Icon(Icons.document_scanner_rounded, color: Colors.white, size: 44),
      const SizedBox(height: 6),
      const Text('Photo of a bill or receipt',
          style: TextStyle(
              fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
      const SizedBox(height: 16),
      Row(children: [
        _photoTile('Camera', Icons.photo_camera_rounded,
            _reading ? null : () => _readPhoto(fromCamera: true)),
        const SizedBox(width: 12),
        _photoTile('Gallery', Icons.photo_library_rounded,
            _reading ? null : () => _readPhoto(fromCamera: false)),
      ]),
    ]);
  }

  /// Top-right language button, the same as Ask's.
  Widget _languageButton() {
    return PopupMenuButton<String>(
      tooltip: 'Speaking language',
      initialValue: _spokenLanguage,
      onSelected: _setLanguage,
      itemBuilder: (_) => [
        for (final e in AppSettings.assistantLanguages.entries)
          CheckedPopupMenuItem(
            value: e.key,
            checked: e.key == _spokenLanguage,
            child: Text(e.value, style: const TextStyle(fontSize: 17)),
          ),
      ],
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.translate_rounded, size: 18, color: Colors.white),
          const SizedBox(width: 4),
          Text(_languageShort[_spokenLanguage] ?? 'EN',
              key: const Key('speakLanguage'),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }

  Widget _messageBox(String text, {required bool error}) {
    final color = error ? Colors.red.shade700 : const Color(0xFF1E5AA8);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 15, color: error ? color : Colors.black87)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = _entry;
    final canNext = !_listening &&
        (_dukaanBand || (e != null && e.kind != EntryKind.unknown));
    return Scaffold(
      appBar: AppBar(
        title: Text(_isVoice ? 'Speak' : 'Photo'),
        actions: [if (_isVoice) _languageButton()],
      ),
      bottomNavigationBar: _ctx == null && _error == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: BigButton(
                  label: 'NEXT',
                  icon: Icons.arrow_forward_rounded,
                  onPressed: canNext ? _next : null,
                ),
              ),
            ),
      body: SafeArea(
        child: _ctx == null && _error == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_isVoice) _voiceControls() else _photoControls(),
                  if (_reading)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (_notice != null) _messageBox(_notice!, error: false),
                  if (_error != null) _messageBox(_error!, error: true),
                  if (_isVoice &&
                      _spokenLanguage != 'en' &&
                      (VoiceReplyService.urduVoiceMissing ||
                          _micLanguageMissing))
                    UrduVoiceHelp(
                      language: _spokenLanguage,
                      micMissing: _micLanguageMissing,
                      reply: _reply,
                      onChanged: () {
                        if (mounted) setState(() {});
                      },
                    ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _text,
                    minLines: 2,
                    maxLines: 8,
                    readOnly: _listening,
                    style: const TextStyle(fontSize: 18),
                    decoration: InputDecoration(
                      labelText: _isVoice ? 'What I heard' : 'What I read',
                      helperText: 'You can correct the words here',
                      prefixIcon: Icon(_isVoice
                          ? Icons.record_voice_over_rounded
                          : Icons.text_snippet_rounded),
                    ),
                    onChanged: (_) {
                      _notice = null;
                      _understand(fromInput: false);
                    },
                  ),
                  const SizedBox(height: 16),
                  if (_dukaanBand)
                    Card(
                      elevation: 2,
                      shadowColor: Colors.black12,
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFF263238),
                          child: Icon(Icons.storefront_rounded,
                              color: Colors.white),
                        ),
                        title: const Text('Day Summary',
                            style: TextStyle(
                                fontSize: 19, fontWeight: FontWeight.bold)),
                        subtitle: const Text(
                            'Close the day: NEXT shows the summary',
                            style: TextStyle(fontSize: 15)),
                      ),
                    ),
                  if (e != null)
                    UnderstoodCard(
                      entry: e,
                      language: _spokenLanguage,
                      onSpeak: () => _reply.speak(e, _spokenLanguage),
                    ),
                ],
              ),
      ),
    );
  }
}
