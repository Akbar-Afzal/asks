// ASKS — Removing a customer, product or supplier (DB version 6).
//
// A row with no history is deleted for good. A row with history (sales,
// payments, purchases, stock movements) is ARCHIVED instead: hidden from
// the lists and pickers, its history and reports stay correct, and it can
// be restored. Removing is refused while money is still open (Udhaar /
// supplier balance) or, for a product, while stock is left.

enum RemoveResult { deleted, archived }

extension RemoveResultText on RemoveResult {
  /// "Aslam deleted" / "Aslam archived (history kept)".
  String message(String name) => this == RemoveResult.deleted
      ? '$name deleted'
      : '$name archived (history kept)';
}
