// ASKS — "Urdu voice / mic missing" help, shared by Ask and Speak (Step 7).
// Shows how to fix it and, for the voice, an "Install Urdu voice" button
// that opens Google's voice-data screen (Android does not allow a silent
// install). When the shopkeeper comes back to the app it checks the phone
// again; once Urdu is there it says so in Urdu and the box goes away.

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../services/voice_reply_service.dart';

class UrduVoiceHelp extends StatefulWidget {
  /// 'ur' writes the help in Urdu script, anything else in English.
  final String language;

  /// The phone's mic has no Urdu recognizer.
  final bool micMissing;

  /// Speaks the "Urdu voice is ready" sentence.
  final VoiceReplyService reply;

  /// Called after the phone was checked again (the screen redraws).
  final VoidCallback onChanged;

  const UrduVoiceHelp({
    super.key,
    required this.language,
    required this.reply,
    required this.onChanged,
    this.micMissing = false,
  });

  @override
  State<UrduVoiceHelp> createState() => _UrduVoiceHelpState();
}

class _UrduVoiceHelpState extends State<UrduVoiceHelp>
    with WidgetsBindingObserver {
  /// True after the install screen was opened: check again on return.
  bool _waiting = false;
  bool _failed = false;

  bool get _ur => widget.language == 'ur';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back in the app after the install screen: ask the phone again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waiting) _recheck();
  }

  Future<void> _recheck() async {
    _waiting = false;
    final ok = await widget.reply.hasUrduVoice(fresh: true);
    widget.onChanged();
    if (ok) {
      widget.reply.say((_) => 'اردو آواز تیار ہے۔', 'ur', force: true);
    }
  }

  Future<void> _install() async {
    final opened = await VoiceReplyService.openUrduVoiceInstall();
    if (!mounted) return;
    setState(() {
      _waiting = opened;
      _failed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) {
    final voice = VoiceReplyService.urduVoiceMissing;
    final lines = [
      if (voice)
        _ur
            ? 'اس فون پر اردو آواز انسٹال نہیں، اس لیے جواب رومن اردو میں بولا جا رہا ہے۔ نیچے والا بٹن دبائیں، پھر Urdu (Pakistan) کو ڈاؤن لوڈ کریں اور ایپ میں واپس آئیں۔'
            : 'Urdu voice is not installed on this phone, so answers are spoken in Roman Urdu. Tap the button, download Urdu (Pakistan), then come back to the app.',
      if (voice && _failed)
        _ur
            ? 'یہ اسکرین نہیں کھل سکی۔ فون کی Settings > Text-to-speech > Google > Install voice data > Urdu سے انسٹال کریں۔'
            : 'Could not open it. Install by hand: phone Settings > Text-to-speech > Google > Install voice data > Urdu.',
      if (widget.micMissing)
        _ur
            ? 'فون کا مائیک اردو نہیں پہچان رہا۔ فون کی Settings میں Voice input کو Google رکھیں، اور Google ایپ > Settings > Voice > Languages میں اردو (پاکستان) شامل کریں۔ انٹرنیٹ چلتا ہو۔'
            : 'The phone\'s mic does not have Urdu. Set phone Settings > Voice input to Google, and add Urdu (Pakistan) in Google app > Settings > Voice > Languages. Keep the internet on.',
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.udhaar.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.udhaar.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.udhaar),
          const SizedBox(width: 8),
          Expanded(
            child: Text(lines.join('\n'),
                textDirection: _ur ? TextDirection.rtl : null,
                style: const TextStyle(fontSize: 14)),
          ),
        ]),
        if (voice) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('installUrduVoice'),
            onPressed: _install,
            icon: const Icon(Icons.download_rounded),
            label: Text(_ur ? 'اردو آواز انسٹال کریں' : 'Install Urdu voice',
                style: const TextStyle(fontSize: 15)),
          ),
        ],
      ]),
    );
  }
}
