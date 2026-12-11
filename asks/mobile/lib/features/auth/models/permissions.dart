// ASKS — Who may open what (paper Step 12, Requirement 25, section 8).
// Pure Dart: flutter test test/step_12_roles_test.dart
//
// Paper section 8:
//   Owner      : full access -- reports, staff roles, credit override,
//                Formal Financial View, audit trail
//   Shopkeeper : daily sales, Khata, payments, inventory, suppliers,
//                Dukaan Band
//   Staff      : limited access -- only what the Owner allows
// Paper 7.2: credit override by "Owner/Shopkeeper WITH PERMISSION", so it
// is a tick the Owner gives, not part of the Shopkeeper's default set.
//
// INTERPRETATION: a Staff member starts with Sales only. Never grantable
// (Owner only): staff accounts, Formal Financial View, Audit Trail,
// reopening a closed day, transaction reversal.

class Permission {
  static const sales = 'sales'; // Add Sale, Speak, Photo
  static const khata = 'khata'; // customers
  static const payments = 'payments'; // Udhaar payments, cash book, expenses
  static const inventory = 'inventory';
  static const suppliers = 'suppliers';
  static const dukaanBand = 'dukaan_band';
  static const reports = 'reports';
  static const creditOverride = 'credit_override'; // also sets credit limits

  /// The ticks on the Staff screen, in screen order.
  static const labels = {
    sales: 'Sales (Add Sale, Speak, Photo)',
    khata: 'Khata (customers)',
    payments: 'Payments, Cash Book, Expenses',
    inventory: 'Inventory',
    suppliers: 'Suppliers',
    dukaanBand: 'Day Summary (close the day)',
    reports: 'Reports',
    creditOverride: 'Credit override and credit limits',
  };

  static const roles = ['owner', 'shopkeeper', 'staff'];

  static const roleLabels = {
    'owner': 'Owner',
    'shopkeeper': 'Shopkeeper',
    'staff': 'Staff',
  };

  static Set<String> defaultsFor(String role) {
    switch (role) {
      case 'owner':
        return labels.keys.toSet();
      case 'shopkeeper':
        return {sales, khata, payments, inventory, suppliers, dukaanBand};
      default:
        return {sales};
    }
  }

  /// Column user.permissions: comma list; NULL = the role's defaults.
  static Set<String> parse(String? stored, String role) {
    if (role == 'owner') return defaultsFor('owner');
    if (stored == null) return defaultsFor(role);
    return stored
        .split(',')
        .map((p) => p.trim())
        .where(labels.containsKey)
        .toSet();
  }

  /// Stored in screen order so the same set always gives the same text.
  static String serialize(Set<String> permissions) =>
      labels.keys.where(permissions.contains).join(',');
}
