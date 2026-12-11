// ASKS — One Audit Trail row (paper Step 12, Req. 24 "Audit Log").
// Pure Dart: flutter test test/step_12_roles_test.dart

class AuditAction {
  static const creditOverride = 'credit_override';
  static const creditLimitChange = 'credit_limit_change';
  static const dayClose = 'day_close';
  static const dayReopen = 'day_reopen';
  static const transactionReversal = 'transaction_reversal';
  static const stockAdjustment = 'stock_adjustment';
  static const openingCashChange = 'opening_cash_change';
  static const permissionChange = 'permission_change';
  static const pinReset = 'pin_reset';
  static const customerEdit = 'customer_edit';
  static const recordEdit = 'record_edit';
  static const recordDelete = 'record_delete';
  static const recordArchive = 'record_archive';
  static const recordRestore = 'record_restore';

  static const labels = {
    creditOverride: 'Credit override',
    creditLimitChange: 'Credit limit changed',
    dayClose: 'Day Summary (day closed)',
    dayReopen: 'Day reopened',
    transactionReversal: 'Transaction reversed',
    stockAdjustment: 'Stock adjustment',
    openingCashChange: 'Opening cash changed',
    permissionChange: 'Staff / permission change',
    pinReset: 'PIN reset',
    customerEdit: 'Customer details changed',
    recordEdit: 'Details changed',
    recordDelete: 'Deleted',
    recordArchive: 'Archived',
    recordRestore: 'Restored',
  };

  static String label(String action) => labels[action] ?? action;
}

class AuditEntry {
  final String id;
  final String action;
  final String? entityType;
  final String? entityId;
  final String? reason;
  final String? userName; // null when the person was removed
  final DateTime time; // local

  const AuditEntry({
    required this.id,
    required this.action,
    this.entityType,
    this.entityId,
    this.reason,
    this.userName,
    required this.time,
  });

  String get actionLabel => AuditAction.label(action);

  /// audit_log.timestamp is SQLite datetime('now'), i.e. UTC.
  factory AuditEntry.fromMap(Map<String, Object?> m) => AuditEntry(
        id: m['audit_id'] as String,
        action: m['action'] as String,
        entityType: m['entity_type'] as String?,
        entityId: m['entity_id'] as String?,
        reason: m['reason'] as String?,
        userName: m['user_name'] as String?,
        time: DateTime.parse(
                '${(m['timestamp'] as String).replaceFirst(' ', 'T')}Z')
            .toLocal(),
      );
}
