import 'package:flutter/material.dart';

import 'package:asks/features/reports/models/financials.dart';

/// Today | Last 7 days | This month, for Reports and the Formal Financial
/// View.
class PeriodChips extends StatelessWidget {
  const PeriodChips(
      {super.key, required this.selected, required this.onSelected});

  final String selected; // ReportPeriod.label
  final ValueChanged<ReportPeriod> onSelected;

  static List<ReportPeriod> periods() =>
      [ReportPeriod.today(), ReportPeriod.week(), ReportPeriod.month()];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final p in periods())
          ChoiceChip(
            label: Text(p.label, style: const TextStyle(fontSize: 16)),
            selected: p.label == selected,
            onSelected: (_) => onSelected(p),
          ),
      ],
    );
  }
}
