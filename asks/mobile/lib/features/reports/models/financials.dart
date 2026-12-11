// ASKS — Report figures (paper Step 10, Requirement 17 "Reports",
// Requirement 19 / Screen 10 "Formal Financial View"). Pure Dart, integer
// paisa only: flutter test test/step_10_reports_test.dart
//
// INTERPRETATION (the paper gives no accounting method):
//   * Cost of a product = its LATEST purchase unit cost (PURCHASE_ITEM).
//   * Cost of Sales = quantity sold x that cost. A product never bought
//     from a supplier has no known cost: its sales are listed apart
//     ("sales without a known cost") and are not given a made-up cost,
//     so profit is shown as an upper bound when they exist.
//   * Stock value = stock x cost; a product without a cost is valued at
//     its sale price and counted, so the report can say so.
//   * Receivables = customers' Udhaar; Payables = what the shop owes
//     suppliers (supplier balance above zero).

/// A report period: local days [from] .. [to], both included.
class ReportPeriod {
  final String label;
  final DateTime from;
  final DateTime to;

  const ReportPeriod(this.label, this.from, this.to);

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  factory ReportPeriod.today([DateTime? now]) {
    final d = _day(now ?? DateTime.now());
    return ReportPeriod('Today', d, d);
  }

  /// The last 7 days, today included.
  factory ReportPeriod.week([DateTime? now]) {
    final d = _day(now ?? DateTime.now());
    return ReportPeriod('Last 7 days', DateTime(d.year, d.month, d.day - 6), d);
  }

  factory ReportPeriod.month([DateTime? now]) {
    final d = _day(now ?? DateTime.now());
    return ReportPeriod('This month', DateTime(d.year, d.month, 1), d);
  }

  /// 'YYYY-MM-DD', the form SQLite's date(..., 'localtime') gives.
  static String sqlDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String get fromSql => sqlDate(from);
  String get toSql => sqlDate(to);

  String get range =>
      from == to ? sqlDate(from) : '${sqlDate(from)} to ${sqlDate(to)}';
}

/// One line of a sale (TRANSACTION_ITEM) for the cost of sales.
class SoldLine {
  final String productId;
  final double quantity;
  final int lineTotalPaisa;
  const SoldLine(this.productId, this.quantity, this.lineTotalPaisa);
}

/// One product for the stock value.
class StockLine {
  final String productId;
  final double quantity;
  final int pricePaisa;
  const StockLine(this.productId, this.quantity, this.pricePaisa);
}

class CostOfSales {
  /// Known cost of the lines whose product has a purchase cost.
  final int costPaisa;

  /// Revenue of the lines whose product has NO purchase cost.
  final int revenueWithoutCostPaisa;

  const CostOfSales(this.costPaisa, this.revenueWithoutCostPaisa);
}

CostOfSales costOfSales(List<SoldLine> lines, Map<String, int> unitCost) {
  var cost = 0;
  var withoutCost = 0;
  for (final l in lines) {
    final c = unitCost[l.productId];
    if (c == null) {
      withoutCost += l.lineTotalPaisa;
    } else {
      cost += (l.quantity * c).round();
    }
  }
  return CostOfSales(cost, withoutCost);
}

class StockValue {
  final int valuePaisa;

  /// Products with stock that had no purchase cost (valued at sale price).
  final int atSalePriceCount;

  const StockValue(this.valuePaisa, this.atSalePriceCount);
}

StockValue stockValue(List<StockLine> lines, Map<String, int> unitCost) {
  var value = 0;
  var atPrice = 0;
  for (final l in lines) {
    if (l.quantity <= 0) continue;
    final c = unitCost[l.productId];
    if (c == null) atPrice++;
    value += (l.quantity * (c ?? l.pricePaisa)).round();
  }
  return StockValue(value, atPrice);
}

/// One bar of the sales trend chart: an hour (Today) or a day.
class TrendPoint {
  final String label;
  final int salesPaisa;
  const TrendPoint(this.label, this.salesPaisa);
}

/// Sales of one product in the period.
class ProductSale {
  final String name;
  final String unit;
  final double quantity;
  final int amountPaisa;
  const ProductSale(this.name, this.unit, this.quantity, this.amountPaisa);
}

/// One product and what is left of it now.
class StockItem {
  final String name;
  final String unit;
  final double quantity;
  final double lowLimit;
  const StockItem(this.name, this.unit, this.quantity, this.lowLimit);

  bool get isLow => lowLimit > 0 && quantity <= lowLimit;
  bool get isOut => quantity <= 0;
}

/// Damaged / expired stock in the period, with its reason.
class LossLine {
  final String name;
  final String unit;
  final double quantity;
  final String reason; // damaged | expired
  final String? note;
  const LossLine(this.name, this.unit, this.quantity, this.reason, this.note);
}

/// Everything the Reports screen, the Formal Financial View and Dukaan Band
/// show for one period. Balances (receivables, payables, stock) are "now".
class ReportData {
  final ReportPeriod period;

  final int salesPaisa;
  final int saleCount;

  /// Sales split by how they were paid: cash | easypaisa | jazzcash | bank
  /// | udhaar.
  final Map<String, int> salesByMethod;

  /// Money received on sales AND Udhaar payments, per method (no udhaar).
  final Map<String, int> receivedByMethod;

  final int udhaarGivenPaisa;
  final int udhaarRecoveredPaisa;

  final int expensesPaisa;
  final Map<String, int> expensesByCategory;

  /// CASH_LEDGER in / out in the period (the drawer only).
  final int cashInPaisa;
  final int cashOutPaisa;

  final CostOfSales cost;

  final int receivablesPaisa;
  final int payablesPaisa;
  final StockValue stock;
  final int lowStockCount;

  /// Top names with amounts (largest first), for the credit / payable
  /// reports.
  final List<MapEntry<String, int>> topCustomers;
  final List<MapEntry<String, int>> topSuppliers;

  /// Sales per hour (one day) or per day (longer periods), for the chart.
  final List<TrendPoint> trend;

  /// Products sold in the period, largest amount first.
  final List<ProductSale> productsSold;

  /// Every product with the stock left now.
  final List<StockItem> stockItems;

  /// Damaged / expired in the period.
  final List<LossLine> losses;

  /// Supplier activity in the period.
  final int purchasedPaisa;
  final int paidToSuppliersPaisa;
  final int receivedFromSuppliersPaisa;

  // ---- Balance sheet (now) ----

  /// Cash in the drawer now: today's opening cash (or the last closing's
  /// counted cash) + cash in - cash out today.
  final int cashInHandPaisa;

  /// Easypaisa + JazzCash + Bank received to date, less what was paid to
  /// suppliers from them (plus what suppliers sent to them).
  final int digitalBalancePaisa;

  /// Suppliers who owe the shop (supplier balance below zero).
  final int supplierAdvancesPaisa;

  const ReportData({
    required this.period,
    required this.salesPaisa,
    required this.saleCount,
    required this.salesByMethod,
    required this.receivedByMethod,
    required this.udhaarGivenPaisa,
    required this.udhaarRecoveredPaisa,
    required this.expensesPaisa,
    required this.expensesByCategory,
    required this.cashInPaisa,
    required this.cashOutPaisa,
    required this.cost,
    required this.receivablesPaisa,
    required this.payablesPaisa,
    required this.stock,
    required this.lowStockCount,
    required this.topCustomers,
    required this.topSuppliers,
    this.trend = const [],
    this.productsSold = const [],
    this.stockItems = const [],
    this.losses = const [],
    this.purchasedPaisa = 0,
    this.paidToSuppliersPaisa = 0,
    this.receivedFromSuppliersPaisa = 0,
    this.cashInHandPaisa = 0,
    this.digitalBalancePaisa = 0,
    this.supplierAdvancesPaisa = 0,
  });

  int get grossProfitPaisa => salesPaisa - cost.costPaisa;
  int get netProfitPaisa => grossProfitPaisa - expensesPaisa;

  int get totalAssetsPaisa =>
      cashInHandPaisa +
      digitalBalancePaisa +
      receivablesPaisa +
      supplierAdvancesPaisa +
      stock.valuePaisa;

  int get totalLiabilitiesPaisa => payablesPaisa;

  /// Owner's capital (equity) = what the business owns - what it owes.
  int get ownersCapitalPaisa => totalAssetsPaisa - totalLiabilitiesPaisa;

  /// Net profit as a percent of sales; null without sales.
  double? get netMarginPercent =>
      salesPaisa == 0 ? null : netProfitPaisa * 100 / salesPaisa;

  double get itemsSoldCount =>
      productsSold.fold<double>(0, (s, p) => s + p.quantity);

  /// Easypaisa + JazzCash + Bank received (sales and Udhaar payments).
  int get digitalReceivedPaisa =>
      (receivedByMethod['easypaisa'] ?? 0) +
      (receivedByMethod['jazzcash'] ?? 0) +
      (receivedByMethod['bank'] ?? 0);
}
