/// Risk level of a customer, shown as green / yellow / red (paper, Screen 5/6).
///
/// INTERPRETATION (the paper does not give the thresholds):
///   noLimit : credit limit is 0 (not set yet)   -> grey
///   low     : balance < 50% of limit            -> green
///   medium  : 50% <= balance < 100% of limit    -> yellow
///   high    : balance >= limit (limit reached)  -> red
enum RiskLevel { noLimit, low, medium, high }

/// Pure function (integer math only, no rounding problems) so it can be tested.
RiskLevel riskLevelFor({
  required int balancePaisa,
  required int creditLimitPaisa,
}) {
  if (creditLimitPaisa <= 0) return RiskLevel.noLimit;
  if (balancePaisa * 2 < creditLimitPaisa) return RiskLevel.low;
  if (balancePaisa < creditLimitPaisa) return RiskLevel.medium;
  return RiskLevel.high;
}

class Customer {
  final String id;
  final String name;
  final String? phone;

  /// Money is always integer paisa (Rs. 1 = 100).
  final int creditLimitPaisa;
  final int balancePaisa;

  /// Auto reminder: send every this many days while the customer owes
  /// money. 0 = off.
  final int autoReminderDays;

  /// When the last reminder was sent (local time), null = never.
  final DateTime? lastReminderAt;

  /// Removed from the Khata list, history kept (DB version 6).
  final bool archived;

  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.creditLimitPaisa,
    required this.balancePaisa,
    this.autoReminderDays = 0,
    this.lastReminderAt,
    this.archived = false,
  });

  factory Customer.fromMap(Map<String, Object?> map) {
    return Customer(
      id: map['customer_id'] as String,
      name: map['name'] as String,
      phone: map['phone'] as String?,
      creditLimitPaisa: map['credit_limit'] as int,
      balancePaisa: map['current_balance'] as int,
      autoReminderDays: (map['auto_reminder_days'] as num?)?.toInt() ?? 0,
      lastReminderAt: map['last_reminder_at'] == null
          ? null
          : DateTime.parse(
                  '${(map['last_reminder_at'] as String).replaceFirst(' ', 'T')}Z')
              .toLocal(),
      archived: (map['archived'] as num?)?.toInt() == 1,
    );
  }

  RiskLevel get risk => riskLevelFor(
        balancePaisa: balancePaisa,
        creditLimitPaisa: creditLimitPaisa,
      );

  /// How much of the limit is used, in percent. Null when no limit is set.
  int? get usedPercent {
    if (creditLimitPaisa <= 0) return null;
    return (balancePaisa * 100 / creditLimitPaisa).round();
  }
}
