// ASKS — Shared building blocks for the card-style screens (Customer,
// Inventory, Suppliers, Reports, Dukaan Band). One look everywhere:
// gradient hero card on top, white rounded section cards, coloured pills.

import 'package:flutter/material.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/widgets/speak_button.dart';

/// Green gradient card with a big number and up to 3 small stats, and a
/// round speaker that reads all of it out loud ([speakable]: false when
/// the screen has its own speaker).
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.label,
    required this.value,
    this.stats = const [],
    this.trailing,
    this.gradient = AppColors.brandGradient,
    this.margin = const EdgeInsets.fromLTRB(16, 16, 16, 8),
    this.speakable = true,
  });

  final bool speakable;

  final String label;
  final String value;
  final List<HeroStat> stats;
  final Widget? trailing;
  final Gradient gradient;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
              color: AppColors.seed.withValues(alpha: 0.25),
              blurRadius: 16,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 14)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            if (speakable)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: SpeakButton(
                  lines: () => [
                    (label, value),
                    for (final s in stats) (s.label, s.value),
                  ],
                ),
              ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ]),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(children: [
              for (final s in stats)
                Expanded(
                  child: Column(children: [
                    Icon(s.icon, color: Colors.white70, size: 20),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(s.value,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)),
                    ),
                    Text(s.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                  ]),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}

class HeroStat {
  const HeroStat(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;
}

/// White rounded card with a coloured icon + title, then [children].
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.color = AppColors.seed,
    this.trailing,
    this.margin = const EdgeInsets.only(top: 12),
  });

  final String title;
  final IconData icon;
  final List<Widget> children;
  final Color color;
  final Widget? trailing;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: margin,
      elevation: 1,
      shadowColor: Colors.black12,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              IconCircle(icon: icon, color: color, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Soft coloured circle with an icon.
class IconCircle extends StatelessWidget {
  const IconCircle(
      {super.key, required this.icon, required this.color, this.size = 44});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: size * 0.55),
    );
  }
}

/// Label on the left, value on the right.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow(this.label, this.value,
      {super.key, this.bold = false, this.color, this.indent = false});

  final String label;
  final String value;
  final bool bold;
  final Color? color;
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 16 : 15,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      color: color ?? (indent ? AppColors.muted : AppColors.ink),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(indent ? 12 : 0, 4, 0, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          // Wraps instead of overflowing with large text (Settings).
          Flexible(child: Text(value, style: style, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}

/// Small rounded coloured tag.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: color, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}

/// "Today" / "Yesterday" / "5 Nov 2026" heading between history cards.
class DayHeader extends StatelessWidget {
  const DayHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Text(text.toUpperCase(),
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
              letterSpacing: 1)),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_rounded});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(36),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 60, color: Colors.grey.shade400),
        const SizedBox(height: 10),
        Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: AppColors.muted)),
      ]),
    );
  }
}

/// A history / list card with a coloured stripe on the left.
class StripeCard extends StatelessWidget {
  const StripeCard({
    super.key,
    required this.color,
    required this.child,
    this.onTap,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 10),
  });

  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: margin,
      elevation: 1.5,
      shadowColor: Colors.black26,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal row of filter chips.
class FilterChips<T> extends StatelessWidget {
  const FilterChips({
    super.key,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<T> values;
  final Map<T, String> labels;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        children: [
          for (final v in values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(labels[v]!),
                selected: selected == v,
                onSelected: (_) => onSelected(v),
              ),
            ),
        ],
      ),
    );
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today" / "Yesterday" / "5 Nov 2026".
String dayLabel(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  if (_sameDay(d, n)) return 'Today';
  if (_sameDay(d, n.subtract(const Duration(days: 1)))) return 'Yesterday';
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// "3:05 PM"
String clockText(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "5 Nov"
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// [items] newest first -> day headers + cards.
List<Widget> groupedByDay<T>(
    List<T> items, DateTime Function(T) timeOf, Widget Function(T) card) {
  final out = <Widget>[];
  String? day;
  for (final i in items) {
    final label = dayLabel(timeOf(i));
    if (label != day) {
      day = label;
      out.add(DayHeader(label));
    }
    out.add(card(i));
  }
  return out;
}
