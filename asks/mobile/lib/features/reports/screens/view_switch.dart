import 'package:flutter/material.dart';

/// "Simple view | Financial view" at the top of Reports and the Formal
/// Financial View; picking the other one replaces the screen.
class ViewSwitch extends StatelessWidget implements PreferredSizeWidget {
  const ViewSwitch(
      {super.key, required this.financial, required this.onSwitch});

  final bool financial;
  final ValueChanged<bool> onSwitch;

  @override
  Size get preferredSize => const Size.fromHeight(58);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected)
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.12)),
          foregroundColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected)
                  ? Theme.of(context).colorScheme.primary
                  : Colors.white),
          side: const WidgetStatePropertyAll(BorderSide(color: Colors.white54)),
          textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        segments: const [
          ButtonSegment(
              value: false,
              icon: Icon(Icons.bar_chart_rounded),
              label: Text('Simple view')),
          ButtonSegment(
              value: true,
              icon: Icon(Icons.account_balance_rounded),
              label: Text('Financial view')),
        ],
        selected: {financial},
        onSelectionChanged: (s) {
          if (s.first != financial) onSwitch(s.first);
        },
      ),
    );
  }
}
