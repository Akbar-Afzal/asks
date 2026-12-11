// ASKS — Credit engine rule (paper Step 9, Requirements 8 and 9, section
// 7.2): new Udhaar is added to the customer's balance and compared with the
// credit limit. Pure Dart, integer paisa only, so it can be tested:
//   flutter test test/step_9_credit_test.dart
//
// INTERPRETATION (the paper gives no thresholds; same as the risk badge):
//   no limit set (0)          -> allowed, with a note
//   new balance < 50% limit   -> allowed
//   50% .. 100% of the limit  -> warning, still allowed
//   above the limit           -> blocked; an Owner / Shopkeeper can override

import '../../../core/utils/money.dart';

enum CreditDecision { allowed, noLimit, warning, blocked }

class CreditCheck {
  final String customerName;
  final bool knownCustomer;
  final int balancePaisa;
  final int limitPaisa;
  final int newUdhaarPaisa;

  const CreditCheck({
    required this.customerName,
    required this.knownCustomer,
    required this.balancePaisa,
    required this.limitPaisa,
    required this.newUdhaarPaisa,
  });

  int get newBalancePaisa => balancePaisa + newUdhaarPaisa;

  /// How much the new balance is above the limit (0 when within it).
  int get overByPaisa => limitPaisa > 0 && newBalancePaisa > limitPaisa
      ? newBalancePaisa - limitPaisa
      : 0;

  /// New balance as a percent of the limit; null when no limit is set.
  int? get usedPercent =>
      limitPaisa <= 0 ? null : (newBalancePaisa * 100 / limitPaisa).round();

  CreditDecision get decision {
    if (limitPaisa <= 0) return CreditDecision.noLimit;
    if (newBalancePaisa > limitPaisa) return CreditDecision.blocked;
    if (newBalancePaisa * 2 >= limitPaisa) return CreditDecision.warning;
    return CreditDecision.allowed;
  }

  bool get isBlocked => decision == CreditDecision.blocked;

  /// Paper contribution 3: "credit decision support with explanation".
  String get explanation {
    final name = customerName;
    final owes = formatRupees(balancePaisa);
    final udhaar = formatRupees(newUdhaarPaisa);
    final total = formatRupees(newBalancePaisa);
    final limit = formatRupees(limitPaisa);
    switch (decision) {
      case CreditDecision.noLimit:
        return knownCustomer
            ? 'No credit limit set for $name. Udhaar will be $total.'
            : '$name is new: no credit limit set. Udhaar will be $total.';
      case CreditDecision.allowed:
        return 'Within limit: $name owes $owes + $udhaar = $total '
            'of the $limit limit (${usedPercent!}%).';
      case CreditDecision.warning:
        return 'Warning: $name owes $owes + $udhaar = $total. '
            'That is ${usedPercent!}% of the $limit limit.';
      case CreditDecision.blocked:
        return 'Blocked: $name owes $owes + $udhaar = $total. '
            'That is ${formatRupees(overByPaisa)} over the $limit limit. '
            'New Udhaar needs an Owner / Shopkeeper override.';
    }
  }
}

/// Who allowed Udhaar above the limit, and why (saved in AUDIT_LOG).
class CreditOverride {
  final String userId;
  final String? reason;
  const CreditOverride({required this.userId, this.reason});
}

/// Thrown by SaleService when new Udhaar is above the limit and no
/// override was given.
class CreditBlockedException implements Exception {
  final CreditCheck check;
  const CreditBlockedException(this.check);

  @override
  String toString() => check.explanation;
}
