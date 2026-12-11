import 'package:asks/features/customers/models/customer_transaction.dart'
    show parseDbTimestamp;

/// Ways a customer can pay back Udhaar (paper Requirement 6, without Udhaar
/// itself: paying Udhaar with Udhaar makes no sense).
const receiveMethods = ['cash', 'easypaisa', 'jazzcash', 'bank'];

String paymentMethodLabel(String method) {
  switch (method) {
    case 'cash':
      return 'Cash';
    case 'easypaisa':
      return 'Easypaisa';
    case 'jazzcash':
      return 'JazzCash';
    case 'bank':
      return 'Bank';
    case 'udhaar':
      return 'Udhaar';
    default:
      return method;
  }
}

/// Paper Screen 9: today's money, split by method. Amounts in paisa.
class PaymentsOverview {
  /// Money received today (sales + Udhaar payments), per method:
  /// cash | easypaisa | jazzcash | bank.
  final Map<String, int> receivedByMethod;

  /// New Udhaar (credit) given on today's sales.
  final int udhaarGiven;

  /// Udhaar paid back by customers today.
  final int udhaarRecovered;

  final List<PaymentEntry> entries;

  const PaymentsOverview({
    required this.receivedByMethod,
    required this.udhaarGiven,
    required this.udhaarRecovered,
    required this.entries,
  });

  int received(String method) => receivedByMethod[method] ?? 0;
}

/// One PAYMENT row of today, with its transaction and customer.
class PaymentEntry {
  /// sale | payment
  final String type;
  final String? transactionId; // for Owner reversal (Step 12)
  final String? customerName;
  final String method;
  final int amountPaisa;
  final DateTime time;

  /// active | reversed (Step 12). Payment history shows reversed rows too.
  final String status;

  const PaymentEntry({
    required this.type,
    this.transactionId,
    required this.customerName,
    required this.method,
    required this.amountPaisa,
    required this.time,
    this.status = 'active',
  });

  factory PaymentEntry.fromMap(Map<String, Object?> map) {
    return PaymentEntry(
      type: map['type'] as String,
      transactionId: map['transaction_id'] as String?,
      customerName: map['customer_name'] as String?,
      method: map['method'] as String,
      amountPaisa: (map['amount'] as num).toInt(),
      time: parseDbTimestamp(map['timestamp'] as String),
      status: map['status'] as String? ?? 'active',
    );
  }

  String get typeLabel => type == 'payment' ? 'Udhaar payment' : 'Sale';

  bool get isReversed => status == 'reversed';
}

/// Payment history: entries (newest first) for a period / filter, with the
/// totals of the active ones.
class PaymentHistory {
  final List<PaymentEntry> entries;

  const PaymentHistory(this.entries);

  Iterable<PaymentEntry> get _active => entries.where((e) => !e.isReversed);

  /// Money received (everything except Udhaar), active entries only.
  int get receivedPaisa => _active
      .where((e) => e.method != 'udhaar')
      .fold(0, (s, e) => s + e.amountPaisa);

  /// Udhaar given on sales.
  int get udhaarPaisa => _active
      .where((e) => e.method == 'udhaar')
      .fold(0, (s, e) => s + e.amountPaisa);

  /// Udhaar paid back by customers.
  int get recoveredPaisa => _active
      .where((e) => e.type == 'payment')
      .fold(0, (s, e) => s + e.amountPaisa);

  int byMethod(String method) => _active
      .where((e) => e.method == method)
      .fold(0, (s, e) => s + e.amountPaisa);
}
