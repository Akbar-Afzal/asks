// ASKS — A sale filled in by voice / photo (Step 7), opened in New Sale
// by EDIT on the AI Verification screen (Step 8) for the shopkeeper to
// correct and save. Missing values stay empty.

class SaleDraftItem {
  final String name;
  final double quantity;
  final String unit;
  final int? unitPricePaisa;

  const SaleDraftItem({
    required this.name,
    required this.quantity,
    required this.unit,
    this.unitPricePaisa,
  });
}

class SaleDraft {
  final String? customerName;
  final List<SaleDraftItem> items;

  /// Method -> paisa ('cash', 'easypaisa', 'jazzcash', 'bank', 'udhaar').
  final Map<String, int> payments;

  const SaleDraft({
    this.customerName,
    this.items = const [],
    this.payments = const {},
  });
}
