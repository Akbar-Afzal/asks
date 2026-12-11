import 'package:flutter/material.dart';

import 'package:asks/features/customers/models/customer_model.dart';

Color riskColor(RiskLevel risk) {
  switch (risk) {
    case RiskLevel.low:
      return Colors.green.shade700;
    case RiskLevel.medium:
      return Colors.amber.shade700;
    case RiskLevel.high:
      return Colors.red.shade700;
    case RiskLevel.noLimit:
      return Colors.grey.shade600;
  }
}

String riskLabel(RiskLevel risk) {
  switch (risk) {
    case RiskLevel.low:
      return 'LOW';
    case RiskLevel.medium:
      return 'MEDIUM';
    case RiskLevel.high:
      return 'HIGH';
    case RiskLevel.noLimit:
      return 'NO LIMIT SET';
  }
}

/// Colour dot (paper Screen 5) with an optional text label (paper Screen 6).
/// The label is also available to screen readers, so colour is never the only signal.
class RiskBadge extends StatelessWidget {
  const RiskBadge({super.key, required this.risk, this.showLabel = false});

  final RiskLevel risk;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(color: riskColor(risk), shape: BoxShape.circle),
    );

    return Semantics(
      label: 'Risk ${riskLabel(risk)}',
      child: showLabel
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                dot,
                const SizedBox(width: 8),
                Text(
                  riskLabel(risk),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            )
          : dot,
    );
  }
}
