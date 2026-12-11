// ASKS — Round speaker button: reads a card out loud (paper Requirement 4
// "shows/speaks", Requirement 18 "voice assistance").
// Every green HeroCard has one, and the dashboard's TODAY card. It speaks in
// the app's language (Settings > Language): English labels as they are,
// Urdu labels from the app's Urdu text. A tap always speaks, even when
// Settings > Speak replies is off: the shopkeeper asked for it.

import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/features/ai/services/voice_reply_service.dart';

/// One line of a card: its English label and the value on screen.
typedef SpokenLine = (String label, String value);

/// "Rs. 1,250" -> "1,250 rupees" / "1,250 روپے" / "1,250 rupay", so the
/// voice does not spell out "R S".
String spokenValue(String value, String language) {
  final word = switch (language) {
    'ur' => 'روپے',
    'roman_ur' => 'rupay',
    _ => 'rupees',
  };
  return value.replaceAllMapped(
    RegExp(r'(-?)Rs\.\s?([\d,]+(?:\.\d+)?)'),
    (m) => '${m[1]!.isEmpty ? '' : (language == 'ur' ? 'منفی ' : 'minus ')}'
        '${m[2]} $word',
  );
}

/// The card as one sentence in [language] ('en' | 'roman_ur' | 'ur').
String spokenCard(List<SpokenLine> lines, String language) {
  final ur = language == 'ur';
  return lines
      .where((l) => l.$1.trim().isNotEmpty || l.$2.trim().isNotEmpty)
      .map((l) {
    final label = ur ? (urduText[l.$1] ?? l.$1) : l.$1;
    final value = spokenValue(l.$2, language);
    if (label.trim().isEmpty) return value;
    if (value.trim().isEmpty) return label;
    return '$label: $value';
  }).join(ur ? '۔ ' : '. ');
}

class SpeakButton extends StatefulWidget {
  /// Built when tapped, so the newest numbers are said.
  final List<SpokenLine> Function() lines;

  /// White icon on a green card; the theme's colour elsewhere.
  final bool onDark;

  /// Smaller (36 px), for a row that must not grow taller.
  final bool compact;

  const SpeakButton(
      {super.key,
      required this.lines,
      this.onDark = true,
      this.compact = false});

  @override
  State<SpeakButton> createState() => _SpeakButtonState();
}

class _SpeakButtonState extends State<SpeakButton> {
  final _reply = VoiceReplyService();
  bool _spoke = false;

  @override
  void dispose() {
    // Leaving the screen ends what this button started.
    if (_spoke) _reply.stop();
    super.dispose();
  }

  void _speak() {
    _spoke = true;
    final lines = widget.lines();
    _reply.say((lang) => spokenCard(lines, lang), AppLang.code, force: true);
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.onDark
        ? Colors.white
        : Theme.of(context).colorScheme.primary;
    return Material(
      color: color.withValues(alpha: widget.onDark ? 0.18 : 0.12),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: 'Read aloud'.tr,
        icon: Icon(Icons.volume_up_rounded,
            color: color, size: widget.compact ? 20 : 26),
        constraints: widget.compact
            ? const BoxConstraints.tightFor(width: 36, height: 36)
            : null,
        padding: widget.compact ? EdgeInsets.zero : null,
        onPressed: _speak,
      ),
    );
  }
}
