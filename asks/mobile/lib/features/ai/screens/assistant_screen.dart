// ASKS — Screen 12: AI Business Assistant "ASK ASKS" (paper Step 13,
// Requirement 22). Mic, photo or "Type your question"; the paper's example
// questions are tappable. The answer is shown and spoken in the shop's
// language, worked out on the phone from the shop's own records.
//
// Smarter Ask:
//   * follow-ups ("aur kal?", "aur Bilal ka?") and several questions in
//     one sentence ("aaj ki sale aur kharcha")
//   * suggestion chips for the next question after every answer
//   * speaker on / off, "Say again" on every answer
//   * Hands-free: after speaking the answer it listens again; "bas" /
//     "stop" / "shukriya" (or silence) ends it
//   * photo: a written question is answered; a parchi / bill is read and
//     checked (items, total, does it add up, the named party's balance)
//   * language button (English / Roman Urdu / Urdu): what the mic hears,
//     what is written and what is spoken all follow it. Urdu: Urdu script,
//     right to left, Urdu voice. Roman Urdu: Latin letters, Urdu voice.
//     English: English everywhere. Saved in Settings too.
//   * every answer is spoken (unless the speaker is off), and written on
//     screen word by word while it is spoken

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/i18n/tr.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../nlu/business_answer.dart';
import '../nlu/business_question.dart';
import '../services/assistant_service.dart';
import '../services/ocr_service.dart';
import '../services/speech_service.dart';
import '../services/voice_reply_service.dart';
import 'urdu_voice_help.dart';

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _Turn {
  final String question;
  final bool fromPhoto;

  /// The answer in any language (for "Say again" with the phone's voice).
  final String Function(String lang) answer;
  final List<String> next;
  const _Turn(this.question, this.answer,
      {this.next = const [], this.fromPhoto = false});
}

/// Words that end Hands-free.
final _stopWords = RegExp(
    r'^\s*(bas|stop|band karo|ruk jao|shukriya|thank you|thanks|بس|شکریہ|رک جاؤ)\b',
    caseSensitive: false);

class _AssistantScreenState extends State<AssistantScreen> {
  // Kept while the app runs, so a muted shopkeeper stays muted.
  static bool _muted = false;

  final _service = AssistantService();
  final _speech = SpeechService();
  final _reply = VoiceReplyService();
  // Made on first use: ML Kit is only started when a photo is taken.
  OcrService? _ocr;
  final _text = TextEditingController();
  final _scroll = ScrollController();

  String _language = 'en';
  BusinessQuestionParser? _parser;

  /// The answer being spoken now (index in [_turns]) and how much of it
  /// is written so far (0..1).
  int? _speakingTurn;
  double _written = 1;
  Timer? _writer;
  DateTime _speakStart = DateTime.now();
  double _spoken = 0;

  /// The phone's recognizer has no model for the chosen language.
  bool _micLanguageMissing = false;
  ShopNames? _names;
  BusinessQuestion? _previous;
  List<String> _examples = exampleQuestions('en');
  final _turns = <_Turn>[];
  bool? _speechReady;
  bool _listening = false;
  bool _answering = false;
  bool _reading = false;
  bool _handsFree = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reply.onStart = _onSpeakStart;
    _reply.onProgress = (done) => _spoken = done.clamp(0, 1).toDouble();
    _reply.onDone = _onSpeakDone;
    _load();
  }

  @override
  void dispose() {
    _writer?.cancel();
    _reply.onStart = null;
    _reply.onProgress = null;
    _reply.onDone = null;
    _handsFree = false;
    _speech.cancel().catchError((_) {});
    _reply.stop();
    _ocr?.dispose().catchError((_) {});
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final language =
          AppSettings.instance.assistantLanguage ?? await _service.language();
      final names = await _service.names();
      final parser = await _service.parser(names);
      if (!mounted) return;
      setState(() {
        _language = language;
        _names = names;
        _parser = parser;
        // The paper's "Aslam ka kitna Udhaar hai?" with a real Khata name.
        _examples = names.customers.isEmpty
            ? exampleQuestions(language)
            : exampleQuestions(language, customer: names.customers.first);
      });
      // Show the "Install Urdu voice" help before the first answer.
      if (language != 'en') {
        await _reply.hasUrduVoice();
        if (mounted) setState(() {});
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load the shop: $e');
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  // ---- writing the answer while it is spoken

  /// About how long the phone takes to say [text] at rate 0.45.
  static Duration _estimate(String text) =>
      Duration(milliseconds: 600 + text.length * 75);

  void _onSpeakStart() {
    _speakStart = DateTime.now();
  }

  void _onSpeakDone() {
    _writer?.cancel();
    _writer = null;
    if (!mounted) return;
    if (_speakingTurn != null || _written < 1) {
      setState(() {
        _speakingTurn = null;
        _written = 1;
      });
    }
  }

  /// Starts writing turn [i] word by word: real progress from the voice
  /// when the phone reports it, else an estimate from the time spoken.
  void _startWriting(int i) {
    _writer?.cancel();
    final text = _turns[i].answer(_language);
    final total = _estimate(text).inMilliseconds;
    _speakStart = DateTime.now();
    _spoken = 0;
    setState(() {
      _speakingTurn = i;
      _written = 0;
    });
    _writer = Timer.periodic(const Duration(milliseconds: 80), (t) {
      if (!mounted) return t.cancel();
      final byTime =
          DateTime.now().difference(_speakStart).inMilliseconds / total;
      final next = [_written, _spoken, byTime.clamp(0.0, 1.0)]
          .reduce((a, b) => a > b ? a : b);
      if (next >= 1) {
        // Fully written; the voice may still be finishing.
        t.cancel();
      }
      setState(() => _written = next.clamp(0.0, 1.0));
    });
  }

  /// Speaks turn [i] (always, unless the speaker is off) and writes it on
  /// screen while speaking. Hands-free waits for the end.
  Future<void> _speakTurn(int i, {bool wait = false}) async {
    if (i < 0 || i >= _turns.length) return;
    final turn = _turns[i];
    _startWriting(i);
    if (wait) {
      await _reply.sayAndWait(turn.answer, _language, force: true);
    } else {
      await _reply.say(turn.answer, _language, force: true);
    }
  }

  Future<void> _stopSpeaking() async {
    await _reply.stop();
    _onSpeakDone();
  }

  /// Shows the turn and speaks it; in Hands-free, listens again after.
  Future<void> _addTurn(_Turn turn) async {
    setState(() {
      _turns.add(turn);
      _text.clear();
    });
    _scrollDown();
    if (_muted) {
      if (_handsFree) _listenAgain();
      return;
    }
    final i = _turns.length - 1;
    if (_handsFree) {
      await _speakTurn(i, wait: true);
      _listenAgain();
    } else {
      _speakTurn(i);
    }
  }

  // ---- language

  static const _languageShort = {'en': 'EN', 'roman_ur': 'RU', 'ur': 'اردو'};

  Future<void> _setLanguage(String code) async {
    if (code == _language) return;
    await _stopSpeaking();
    if (_listening) await _speech.cancel();
    await AppSettings.instance.setAssistantLanguage(code);
    if (!mounted) return;
    final names = _names;
    setState(() {
      _language = code;
      _listening = false;
      _micLanguageMissing = false;
      _examples = names == null || names.customers.isEmpty
          ? exampleQuestions(code)
          : exampleQuestions(code, customer: names.customers.first);
    });
    // Say it in the new language, so the shopkeeper hears the voice.
    if (!_muted) {
      _reply.say(
          (l) => l == 'ur'
              ? 'اب میں اردو میں بات کروں گا۔'
              : l == 'roman_ur'
                  ? 'Ab main Roman Urdu mein baat karunga.'
                  : 'I will now speak English.',
          code,
          force: true);
    }
  }

  String get _hint => switch (_language) {
        'ur' => 'اپنا سوال لکھیں',
        'roman_ur' => 'Apna sawal likhein',
        _ => 'Type your question',
      };

  String get _listeningText => switch (_language) {
        'ur' => _handsFree
            ? 'سن رہا ہوں... روکنے کے لیے "بس" کہیں'
            : 'سن رہا ہوں... اب بولیں',
        'roman_ur' => _handsFree
            ? 'Sun raha hoon... rokne ke liye "bas" kahein'
            : 'Sun raha hoon... ab bolein',
        _ => _handsFree
            ? 'Listening... say "bas" to stop'
            : 'Listening... speak now',
      };

  String get _speakingText => switch (_language) {
        'ur' => 'بول رہا ہوں...',
        'roman_ur' => 'Bol raha hoon...',
        _ => 'Speaking...',
      };

  void _listenAgain() {
    if (mounted && _handsFree && !_listening) _mic();
  }

  Future<void> _ask(String question) async {
    final text = question.trim();
    if (text.isEmpty || _answering) return;
    if (_handsFree && _stopWords.hasMatch(text)) {
      setState(() {
        _handsFree = false;
        _text.clear();
      });
      _reply.say(
          (l) => l == 'ur'
              ? 'ٹھیک ہے۔'
              : l == 'roman_ur'
                  ? 'Theek hai.'
                  : 'Okay.',
          _language);
      return;
    }
    setState(() {
      _answering = true;
      _error = null;
    });
    try {
      final answers =
          await _service.answerAll(text, parser: _parser, previous: _previous);
      if (!mounted) return;
      _previous = answers.last.question;
      await _addTurn(_Turn(
        text,
        (lang) => answers.map((a) => answerSentence(a, lang)).join(' '),
        next: followUps(answers.last.question, _language),
      ));
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not answer: $e');
    } finally {
      if (mounted) setState(() => _answering = false);
    }
  }

  Future<void> _photo() async {
    if (_reading || _answering) return;
    final fromCamera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Photo of a parchi, bill or a written question',
                  style: TextStyle(fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Gallery'),
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (fromCamera == null || !mounted) return;
    await _stopSpeaking();
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final text =
          await (_ocr ??= OcrService()).pickAndRead(fromCamera: fromCamera);
      if (!mounted || text == null) return;
      if (text.trim().isEmpty) {
        setState(() => _error = 'No writing was found in the photo. '
            'Take a clear, straight photo in good light.');
        return;
      }
      final a =
          await _service.answerPhoto(text, parser: _parser, names: _names);
      if (!mounted) return;
      if (a.answers.isNotEmpty && a.receipt == null) {
        _previous = a.answers.last.question;
      }
      final firstLines =
          text.split('\n').where((l) => l.trim().isNotEmpty).take(3).join('\n');
      await _addTurn(_Turn(firstLines, a.sentence,
          fromPhoto: true,
          next: a.answers.isEmpty
              ? const []
              : followUps(a.answers.last.question, _language)));
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not read the photo: $e');
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _mic() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    await _stopSpeaking();
    _speechReady ??= await _speech.init(
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() => _listening = false);
        }
      },
      onError: (error) {
        if (!mounted) return;
        final silent =
            error == 'error_no_match' || error == 'error_speech_timeout';
        if (SpeechService.isLanguageError(error)) {
          // The mic really has no Urdu: the help box says how to add it.
          setState(() {
            _listening = false;
            _handsFree = false;
            _micLanguageMissing = true;
            _error = null;
          });
          return;
        }
        setState(() {
          _listening = false;
          // Silence ends Hands-free quietly.
          if (silent && _handsFree) {
            _handsFree = false;
            _error = null;
          } else {
            _error = silent
                ? 'Nothing was heard. Tap the mic and ask again.'
                : 'Voice error: $error';
          }
        });
      },
    ).catchError((_) => false);
    if (!mounted) return;
    if (_speechReady != true) {
      setState(() {
        _handsFree = false;
        _error = 'Voice is not available on this phone (or the '
            'mic is not allowed). Type your question.';
      });
      return;
    }
    setState(() {
      _listening = true;
      _error = null;
      _text.clear();
    });
    try {
      final hasLanguage = await _speech.listen(
        language: _language,
        onWords: (words, isFinal) {
          if (!mounted) return;
          setState(() => _text.text = words);
          if (isFinal) {
            setState(() => _listening = false);
            _ask(words);
          }
        },
      );
      if (mounted && _micLanguageMissing != !hasLanguage) {
        setState(() => _micLanguageMissing = !hasLanguage);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _listening = false;
          _handsFree = false;
          _error = 'Could not start listening: $e';
        });
      }
    }
  }

  void _toggleHandsFree() {
    setState(() => _handsFree = !_handsFree);
    if (_handsFree) {
      if (_muted) setState(() => _muted = false);
      _listenAgain();
    } else if (_listening) {
      _speech.stop();
    }
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    if (_muted) {
      _stopSpeaking();
    } else if (_turns.isNotEmpty) {
      _speakTurn(_turns.length - 1);
    }
  }

  /// The answer text, with the part not spoken yet faded out.
  Widget _answerText(String text, double written) {
    final dir = _language == 'ur' ? TextDirection.rtl : TextDirection.ltr;
    const style = TextStyle(fontSize: 18);
    if (written >= 1) {
      return Text(text, style: style, textDirection: dir);
    }
    // Cut at a word end so words appear whole.
    var cut = (text.length * written).round().clamp(0, text.length);
    final space = text.indexOf(' ', cut);
    cut = space == -1 ? text.length : space;
    final ink = Theme.of(context).colorScheme.onSurface;
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: text.substring(0, cut)),
        TextSpan(
            text: text.substring(cut),
            style: TextStyle(color: ink.withValues(alpha: 0.12))),
      ]),
      style: style,
      textDirection: dir,
    );
  }

  Widget _languageButton() {
    return PopupMenuButton<String>(
      tooltip: 'Language',
      initialValue: _language,
      onSelected: _setLanguage,
      itemBuilder: (_) => [
        for (final e in AppSettings.assistantLanguages.entries)
          CheckedPopupMenuItem(
            value: e.key,
            checked: e.key == _language,
            child: Text(e.value, style: const TextStyle(fontSize: 17)),
          ),
      ],
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.translate_rounded, size: 18, color: Colors.white),
          const SizedBox(width: 4),
          Text(_languageShort[_language] ?? 'EN',
              key: const Key('askLanguage'),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }

  /// How to fix a missing Urdu voice / recognizer on the phone, with an
  /// "Install Urdu voice" button.
  Widget? _voiceHelp() {
    if (_language == 'en') return null;
    if (!VoiceReplyService.urduVoiceMissing && !_micLanguageMissing) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: UrduVoiceHelp(
        language: _language,
        micMissing: _micLanguageMissing,
        reply: _reply,
        onChanged: () {
          if (mounted) setState(() {});
        },
      ),
    );
  }

  Widget _bubble(String text,
      {required bool mine,
      bool photo = false,
      VoidCallback? replay,
      double written = 1,
      bool speaking = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: EdgeInsets.fromLTRB(12, 12, replay == null ? 12 : 4, 12),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color:
              mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (photo)
              const Padding(
                padding: EdgeInsets.only(right: 6, top: 2),
                child: Icon(Icons.photo_camera_rounded, size: 20),
              ),
            Flexible(
              child: mine
                  ? Text(text,
                      style: const TextStyle(fontSize: 18),
                      textDirection:
                          _language == 'ur' ? TextDirection.rtl : null)
                  : _answerText(text, written),
            ),
            if (replay != null)
              IconButton(
                tooltip: speaking ? 'Stop speaking' : 'Say again',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                    speaking
                        ? Icons.stop_circle_rounded
                        : Icons.volume_up_rounded,
                    color: AppColors.seed),
                onPressed: replay,
              ),
          ],
        ),
      ),
    );
  }

  Widget _welcome() => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: AppColors.brandGradient,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 26,
              backgroundColor: Colors.white,
              child: Icon(Icons.auto_awesome_rounded,
                  color: AppColors.seed, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                  switch (_language) {
                    'ur' =>
                      'فروخت، ادھار، خرچے، نقد، اسٹاک یا سپلائرز کے بارے میں '
                          'پوچھیں۔ بولیں، لکھیں یا تصویر دکھائیں۔',
                    'roman_ur' => 'Sale, Udhaar, kharche, cash, stock ya '
                        'suppliers ke baare mein poochein. Bolein, likhein ya '
                        'photo dikhayein.',
                    _ => 'Ask about sales, Udhaar, expenses, cash, '
                        'stock or suppliers. Speak, type or show a photo.',
                  },
                  textDirection: _language == 'ur' ? TextDirection.rtl : null,
                  style: const TextStyle(
                      fontSize: 17,
                      color: Colors.white,
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final busy = _answering || _reading;
    final last = _turns.isEmpty ? null : _turns.last;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ASK ASKS'),
        actions: [
          IconButton(
            tooltip: 'What can I ask?',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: busy || _parser == null ? null : () => _ask('help'),
          ),
          IconButton(
            tooltip: _handsFree ? 'Hands-free on' : 'Hands-free off',
            icon: Icon(_handsFree
                ? Icons.record_voice_over_rounded
                : Icons.voice_over_off_rounded),
            onPressed: _parser == null ? null : _toggleHandsFree,
          ),
          _languageButton(),
          IconButton(
            tooltip: _muted ? 'Answers muted' : 'Answers spoken',
            icon: Icon(
                _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
            onPressed: _toggleMute,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  if (_turns.isEmpty) ...[
                    _welcome(),
                    const SizedBox(height: 16),
                    for (final (i, ex) in _examples.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ActionChip(
                            avatar: Icon(
                              const [
                                Icons.trending_up_rounded,
                                Icons.menu_book_rounded,
                                Icons.receipt_long_rounded,
                              ][i % 3],
                              color: AppColors.seed,
                            ),
                            label:
                                Text(ex, style: const TextStyle(fontSize: 17)),
                            onPressed: _parser == null ? null : () => _ask(ex),
                          ),
                        ),
                      ),
                  ],
                  for (final (i, t) in _turns.indexed) ...[
                    _bubble(t.question, mine: true, photo: t.fromPhoto),
                    _bubble(t.answer(_language),
                        mine: false,
                        speaking: _speakingTurn == i,
                        written: _speakingTurn == i ? _written : 1,
                        replay: () => _speakingTurn == i
                            ? _stopSpeaking()
                            : _speakTurn(i)),
                  ],
                  if (busy)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(),
                          if (_reading)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text('Reading the photo...',
                                  style: TextStyle(fontSize: 16)),
                            ),
                        ],
                      ),
                    ),
                  if (!busy && last != null && last.next.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in last.next)
                            ActionChip(
                              avatar: const Icon(Icons.lightbulb_outline,
                                  color: AppColors.seed, size: 20),
                              label:
                                  Text(s, style: const TextStyle(fontSize: 16)),
                              onPressed: () => _ask(s),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (_voiceHelp() != null) _voiceHelp()!,
            if (_speakingTurn != null && !_listening)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Icon(Icons.record_voice_over_rounded,
                        color: AppColors.seed),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_speakingText,
                          style: const TextStyle(fontSize: 16)),
                    ),
                    TextButton.icon(
                      onPressed: _stopSpeaking,
                      icon: const Icon(Icons.stop_rounded),
                      label: Text('Stop speaking'.tr),
                    ),
                  ],
                ),
              ),
            if (_listening)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Icon(Icons.graphic_eq_rounded, color: AppColors.seed),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_listeningText,
                          textDirection:
                              _language == 'ur' ? TextDirection.rtl : null,
                          style: const TextStyle(fontSize: 16)),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red, fontSize: 16)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: Row(
                children: [
                  IconButton.filled(
                    tooltip: _listening ? 'Stop' : 'Speak your question',
                    iconSize: 30,
                    icon: Icon(_listening ? Icons.stop : Icons.mic),
                    onPressed: _mic,
                  ),
                  IconButton(
                    tooltip: 'Ask from a photo',
                    iconSize: 28,
                    color: AppColors.seed,
                    icon: const Icon(Icons.document_scanner_rounded),
                    onPressed: busy || _parser == null ? null : _photo,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      style: const TextStyle(fontSize: 18),
                      textInputAction: TextInputAction.send,
                      textDirection: _language == 'ur'
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      onSubmitted: _ask,
                      decoration: InputDecoration(
                        hintText: _hint,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ask',
                    iconSize: 30,
                    color: AppColors.seed,
                    icon: const Icon(Icons.send_rounded),
                    onPressed: (busy || _parser == null)
                        ? null
                        : () => _ask(_text.text),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
