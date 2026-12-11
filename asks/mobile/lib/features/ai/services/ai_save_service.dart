// ASKS — Saving an AI entry after the shopkeeper confirms it (paper Step 8,
// section 7.1: "Only after Confirm, the transaction is saved to the phone").
// It calls the same services as the manual forms, so a confirmed voice sale
// is saved exactly like a typed one (stock, Udhaar balance, cash book).

import '../../../core/utils/money.dart';
import '../../customers/models/credit_check.dart';
import '../../customers/services/credit_service.dart';
import '../../customers/services/customer_service.dart';
import '../../expenses/services/expense_service.dart';
import '../../payments/services/payment_service.dart';
import '../../transactions/models/sale_draft.dart';
import '../../transactions/models/sale_item_input.dart';
import '../../transactions/services/sale_service.dart';
import '../models/parsed_entry.dart';

class AiSaveService {
  /// Method -> paisa for a sale: the spoken split, else one method for the
  /// whole total, else empty (method not said).
  static Map<String, int> salePayments(ParsedEntry e) {
    if (e.split.isNotEmpty) return e.split;
    final total = e.saleTotalPaisa;
    if (e.method != null && total != null) return {e.method!: total};
    return const {};
  }

  /// The sale as a New Sale draft (EDIT).
  static SaleDraft saleDraft(ParsedEntry e) => SaleDraft(
        customerName: e.customerName,
        items: [
          for (final i in e.items)
            SaleDraftItem(
              name: i.name,
              quantity: i.quantity,
              unit: i.unit,
              unitPricePaisa: i.unitPricePaisa,
            ),
        ],
        payments: salePayments(e),
      );

  /// Why [e] cannot be saved as it is (CONFIRM off), or null when it can.
  /// Pure: the same rules the services check, said in shop words.
  static String? missing(ParsedEntry e) {
    switch (e.kind) {
      case EntryKind.sale:
        if (e.items.isEmpty) {
          return 'No item was said. Tap EDIT to add the items.';
        }
        for (final i in e.items) {
          final price = i.unitPricePaisa;
          if (price == null || price <= 0) {
            return 'Price of ${i.name} not known. Tap EDIT to fill it in.';
          }
        }
        final total = e.itemsTotalPaisa!;
        final payments = salePayments(e);
        if (payments.isEmpty) {
          return 'Payment method not said. Tap EDIT to choose it.';
        }
        final paid = payments.values.fold<int>(0, (s, p) => s + p);
        if (paid != total) {
          return 'Payments add up to ${formatRupees(paid)} but the total is '
              '${formatRupees(total)}. Tap EDIT to fix it.';
        }
        if ((payments['udhaar'] ?? 0) > 0 &&
            (e.customerName ?? '').trim().isEmpty) {
          return 'Udhaar needs a customer name. Tap EDIT to add it.';
        }
        return null;
      case EntryKind.payment:
        if (!e.customerKnown) {
          return '${e.customerName} is not in the Khata. '
              'Tap EDIT to choose the customer.';
        }
        if ((e.amountPaisa ?? 0) <= 0) return 'Amount not known. Tap EDIT.';
        return null;
      case EntryKind.expense:
        if ((e.amountPaisa ?? 0) <= 0) return 'Amount not known. Tap EDIT.';
        return null;
      case EntryKind.unknown:
        return 'Not understood. Tap REJECT and try again.';
    }
  }

  /// Step 9: the credit check for a sale's Udhaar part, or null when the
  /// entry gives no Udhaar to a named customer.
  Future<CreditCheck?> creditCheck(ParsedEntry e) async {
    if (e.kind != EntryKind.sale) return null;
    final udhaar = salePayments(e)['udhaar'] ?? 0;
    final name = (e.customerName ?? '').trim();
    if (udhaar <= 0 || name.isEmpty) return null;
    return CreditService().check(customerName: name, newUdhaarPaisa: udhaar);
  }

  /// The Khata customer with this name (ignoring case), or null.
  Future<String?> customerIdFor(String? name) async {
    if (name == null) return null;
    final lower = name.toLowerCase();
    final customers = await CustomerService().listCustomers();
    final match = customers.where((c) => c.name.toLowerCase() == lower);
    return match.isEmpty ? null : match.first.id;
  }

  /// Saves a confirmed entry. Throws a readable error (ArgumentError,
  /// PaymentException, ExpenseException) when a rule stops it, for example
  /// a payment above the customer's balance, or CreditBlockedException
  /// when the Udhaar is above the limit and [creditOverride] is null.
  Future<void> save(
    ParsedEntry e, {
    required String shopId,
    required String userId,
    CreditOverride? creditOverride,
  }) async {
    final why = missing(e);
    if (why != null) throw ArgumentError(why);
    switch (e.kind) {
      case EntryKind.sale:
        await SaleService().saveSale(
          shopId: shopId,
          userId: userId,
          customerName: e.customerName,
          items: [
            for (final i in e.items)
              SaleItemInput(
                name: i.name,
                quantity: i.quantity,
                unit: i.unit,
                unitPricePaisa: i.unitPricePaisa!,
              ),
          ],
          payments: salePayments(e),
          creditOverride: creditOverride,
        );
      case EntryKind.payment:
        final customerId = await customerIdFor(e.customerName);
        if (customerId == null) {
          throw ArgumentError('${e.customerName} is not in the Khata.');
        }
        await PaymentService().recordCustomerPayment(
          customerId: customerId,
          amountPaisa: e.amountPaisa!,
          method: e.method ?? 'cash',
          userId: userId,
        );
      case EntryKind.expense:
        await ExpenseService().addExpense(
          category: e.expenseCategory!,
          amountPaisa: e.amountPaisa!,
          userId: userId,
        );
      case EntryKind.unknown:
        break;
    }
  }
}
