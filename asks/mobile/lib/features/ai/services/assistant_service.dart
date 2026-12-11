// ASKS — AI Business Assistant (paper Step 13, Requirement 22): answers a
// typed, spoken or photographed question from the shop's own records, on
// the phone.
//
// Step 12 roles apply to answers too: a question shows only what the
// person may already open.
//   today's sales             everyone (the Dashboard shows them anyway)
//   other periods' sales, profit, products sold, summary   Reports
//   any Udhaar question       Khata
//   expenses, drawer cash, Easypaisa / JazzCash / Bank     Payments
//   stock, low stock          Inventory
//   suppliers, purchases      Suppliers

import '../../../core/database/db_helper.dart';
import '../../../core/session/session.dart';
import '../../auth/models/permissions.dart';
import '../../customers/services/customer_service.dart';
import '../../inventory/models/product_model.dart';
import '../../inventory/services/inventory_service.dart';
import '../../payments/services/cash_service.dart';
import '../../reports/models/financials.dart';
import '../../reports/services/report_service.dart';
import '../../suppliers/services/supplier_service.dart';
import '../nlu/business_answer.dart';
import '../nlu/business_question.dart';
import '../nlu/receipt_reader.dart';

/// The shop's names, for the parser and the receipt reader.
class ShopNames {
  final List<String> customers;
  final List<String> suppliers;
  final List<Product> products;
  const ShopNames(this.customers, this.suppliers, this.products);
}

/// What Ask says about a photo.
class PhotoAnswer {
  /// The receipt reading, or null when the photo was a written question.
  final ReceiptReading? receipt;

  /// Answers to a written question, or the balance of a customer /
  /// supplier named on the receipt.
  final List<BusinessAnswer> answers;

  const PhotoAnswer({this.receipt, this.answers = const []});

  String sentence(String lang) => [
        if (receipt != null) receiptSentence(receipt!, lang),
        for (final a in answers) answerSentence(a, lang),
      ].join(' ');
}

class AssistantService {
  static const _languageSql = 'SELECT language FROM shop LIMIT 1';

  /// The shop's language: 'en' | 'roman_ur' | 'ur'.
  Future<String> language() async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_languageSql);
    return rows.isEmpty ? 'en' : (rows.first['language'] as String? ?? 'en');
  }

  Future<ShopNames> names() async {
    final customers = await CustomerService().listCustomers();
    final suppliers = await SupplierService().listSuppliers();
    final products = await InventoryService().listProducts();
    return ShopNames([for (final c in customers) c.name],
        [for (final s in suppliers) s.name], products);
  }

  /// A parser that knows this shop's customers, suppliers and products.
  Future<BusinessQuestionParser> parser([ShopNames? n]) async {
    final names = n ?? await this.names();
    return BusinessQuestionParser(
      customerNames: names.customers,
      supplierNames: names.suppliers,
      products: names.products,
    );
  }

  /// Permission needed for [q], or null when anyone may ask.
  static String? permissionFor(BusinessQuestion q) => switch (q.topic) {
        QuestionTopic.sales =>
          q.period == QuestionPeriod.today ? null : Permission.reports,
        QuestionTopic.profit ||
        QuestionTopic.productSales ||
        QuestionTopic.topProducts ||
        QuestionTopic.summary =>
          Permission.reports,
        QuestionTopic.customerUdhaar ||
        QuestionTopic.totalUdhaar ||
        QuestionTopic.udhaarGiven ||
        QuestionTopic.udhaarRecovered ||
        QuestionTopic.topDebtors =>
          Permission.khata,
        QuestionTopic.expenses ||
        QuestionTopic.cash ||
        QuestionTopic.methodReceived =>
          Permission.payments,
        QuestionTopic.stock || QuestionTopic.lowStock => Permission.inventory,
        QuestionTopic.supplierOwed ||
        QuestionTopic.totalPayable ||
        QuestionTopic.purchases =>
          Permission.suppliers,
        QuestionTopic.help || QuestionTopic.unknown => null,
      };

  static ReportPeriod periodFor(BusinessQuestion q, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final d = DateTime(n.year, n.month, n.day);
    DateTime day(int back) => DateTime(d.year, d.month, d.day - back);
    return switch (q.period) {
      QuestionPeriod.today => ReportPeriod.today(n),
      QuestionPeriod.yesterday => ReportPeriod('Yesterday', day(1), day(1)),
      QuestionPeriod.dayBefore =>
        ReportPeriod('Day before yesterday', day(2), day(2)),
      QuestionPeriod.week => ReportPeriod.week(n),
      QuestionPeriod.month => ReportPeriod.month(n),
      QuestionPeriod.lastMonth => ReportPeriod('Last month',
          DateTime(d.year, d.month - 1, 1), DateTime(d.year, d.month, 0)),
      QuestionPeriod.year =>
        ReportPeriod('This year', DateTime(d.year, 1, 1), d),
      QuestionPeriod.lastYear => ReportPeriod('Last year',
          DateTime(d.year - 1, 1, 1), DateTime(d.year - 1, 12, 31)),
      QuestionPeriod.days => ReportPeriod(
          'Last ${q.days} days', day((q.days < 1 ? 1 : q.days) - 1), d),
    };
  }

  /// The first question in [text] (see [answerAll]).
  Future<BusinessAnswer> answer(String text,
      {BusinessQuestionParser? parser, BusinessQuestion? previous}) async {
    final q = (parser ?? await this.parser()).parse(text, previous: previous);
    return answerFor(q);
  }

  /// Every question in [text] ("aaj ki sale aur kharcha" is two), each
  /// answered on its own (and with its own permission). [previous] lets
  /// follow-ups like "aur kal?" work.
  Future<List<BusinessAnswer>> answerAll(String text,
      {BusinessQuestionParser? parser, BusinessQuestion? previous}) async {
    final qs =
        (parser ?? await this.parser()).parseAll(text, previous: previous);
    return [for (final q in qs) await answerFor(q)];
  }

  /// Text read from a photo: a written question is answered; anything
  /// else is read as a receipt (items, total, does it add up), plus the
  /// balance of a customer / supplier named on it.
  Future<PhotoAnswer> answerPhoto(String text,
      {BusinessQuestionParser? parser, ShopNames? names}) async {
    final n = names ?? await this.names();
    final p = parser ?? await this.parser(n);
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.length <= 2) {
      final qs = p.parseAll(text);
      if (qs.every((q) => q.topic != QuestionTopic.unknown)) {
        return PhotoAnswer(answers: [for (final q in qs) await answerFor(q)]);
      }
    }
    final r = readReceipt(text,
        customerNames: n.customers,
        supplierNames: n.suppliers,
        products: n.products);
    final extra = <BusinessAnswer>[];
    if (r.supplier != null) {
      final a = await answerFor(BusinessQuestion(
          QuestionTopic.supplierOwed, QuestionPeriod.today,
          name: r.supplier));
      if (a.status == AnswerStatus.ok) extra.add(a);
    }
    if (r.customer != null) {
      final a = await answerFor(BusinessQuestion(
          QuestionTopic.customerUdhaar, QuestionPeriod.today,
          name: r.customer));
      if (a.status == AnswerStatus.ok) extra.add(a);
    }
    return PhotoAnswer(receipt: r, answers: extra);
  }

  Future<BusinessAnswer> answerFor(BusinessQuestion q) async {
    final needed = permissionFor(q);
    if (needed != null && !Session.can(needed)) {
      return BusinessAnswer.notAllowed(q);
    }

    Future<ReportData> report() => ReportService().forPeriod(periodFor(q));

    switch (q.topic) {
      case QuestionTopic.sales:
        final r = await report();
        return BusinessAnswer(q,
            paisa: r.salesPaisa, count: r.saleCount, byMethod: r.salesByMethod);

      case QuestionTopic.udhaarGiven:
        return BusinessAnswer(q, paisa: (await report()).udhaarGivenPaisa);

      case QuestionTopic.udhaarRecovered:
        return BusinessAnswer(q, paisa: (await report()).udhaarRecoveredPaisa);

      case QuestionTopic.expenses:
        final r = await report();
        return BusinessAnswer(q,
            paisa: q.name == null
                ? r.expensesPaisa
                : (r.expensesByCategory[q.name] ?? 0));

      case QuestionTopic.profit:
        final r = await report();
        return BusinessAnswer(q,
            paisa: r.netProfitPaisa,
            upperBound: r.cost.revenueWithoutCostPaisa > 0);

      case QuestionTopic.cash:
        // The drawer is "now", whatever day was asked.
        return BusinessAnswer(q,
            paisa: (await CashService().today()).expectedPaisa);

      case QuestionTopic.customerUdhaar:
        final name = q.name!.toLowerCase();
        final all = await CustomerService().listCustomers();
        final c = all.where((c) => c.name.toLowerCase() == name);
        if (c.isEmpty) {
          return BusinessAnswer(q, status: AnswerStatus.notFound);
        }
        return BusinessAnswer(q, paisa: c.first.balancePaisa);

      case QuestionTopic.totalUdhaar:
        final owing = (await CustomerService().listCustomers())
            .where((c) => c.balancePaisa > 0)
            .toList();
        return BusinessAnswer(q,
            paisa: owing.fold(0, (s, c) => s + c.balancePaisa),
            count: owing.length);

      case QuestionTopic.topDebtors:
        final owing = (await CustomerService().listCustomers())
            .where((c) => c.balancePaisa > 0)
            .toList()
          ..sort((a, b) => b.balancePaisa.compareTo(a.balancePaisa));
        return BusinessAnswer(q, ranked: [
          for (final c in owing.take(3)) MapEntry(c.name, c.balancePaisa),
        ]);

      case QuestionTopic.stock:
        final name = q.name!.toLowerCase();
        final p = (await InventoryService().listProducts())
            .where((p) => p.name.toLowerCase() == name);
        if (p.isEmpty) return BusinessAnswer(q, status: AnswerStatus.notFound);
        return BusinessAnswer(q,
            quantity: p.first.stockQuantity, unit: p.first.unit);

      case QuestionTopic.lowStock:
        final low = await InventoryService().lowStockProducts();
        return BusinessAnswer(q, names: [for (final p in low) p.name]);

      case QuestionTopic.productSales:
        final name = q.name!.toLowerCase();
        final known = (await InventoryService().listProducts())
            .where((p) => p.name.toLowerCase() == name);
        final sold = (await report())
            .productsSold
            .where((s) => s.name.toLowerCase() == name);
        if (known.isEmpty && sold.isEmpty) {
          return BusinessAnswer(q, status: AnswerStatus.notFound);
        }
        return BusinessAnswer(q,
            quantity: sold.fold<double>(0, (s, l) => s + l.quantity),
            paisa: sold.fold(0, (s, l) => s + l.amountPaisa),
            unit: sold.isNotEmpty ? sold.first.unit : known.first.unit);

      case QuestionTopic.topProducts:
        final sold = (await report()).productsSold;
        return BusinessAnswer(q, ranked: [
          for (final s in sold.take(3)) MapEntry(s.name, s.amountPaisa),
        ]);

      case QuestionTopic.purchases:
        final r = await report();
        return BusinessAnswer(q,
            paisa: r.purchasedPaisa, figures: {'paid': r.paidToSuppliersPaisa});

      case QuestionTopic.methodReceived:
        final r = await report();
        return BusinessAnswer(q, paisa: r.receivedByMethod[q.name] ?? 0);

      case QuestionTopic.summary:
        final r = await report();
        return BusinessAnswer(q,
            paisa: r.salesPaisa,
            count: r.saleCount,
            upperBound: r.cost.revenueWithoutCostPaisa > 0,
            figures: {
              'expenses': r.expensesPaisa,
              'given': r.udhaarGivenPaisa,
              'recovered': r.udhaarRecoveredPaisa,
              'profit': r.netProfitPaisa,
            });

      case QuestionTopic.supplierOwed:
        final name = q.name!.toLowerCase();
        final s = (await SupplierService().listSuppliers())
            .where((s) => s.name.toLowerCase() == name);
        if (s.isEmpty) return BusinessAnswer(q, status: AnswerStatus.notFound);
        return BusinessAnswer(q, paisa: s.first.balancePaisa);

      case QuestionTopic.totalPayable:
        final owed = (await SupplierService().listSuppliers())
            .where((s) => s.isPayable)
            .toList();
        return BusinessAnswer(q,
            paisa: owed.fold(0, (s, x) => s + x.balancePaisa),
            count: owed.length);

      case QuestionTopic.help:
      case QuestionTopic.unknown:
        return BusinessAnswer(q);
    }
  }
}
