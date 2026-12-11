// Smarter ASK ASKS (Screen 12): keyword scoring, spelling slips, more
// periods, follow-ups, several questions in one sentence, suggestion chips,
// reading a photographed receipt, and the new answers on the real schema.
//   flutter test test/ask_smart_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/session/session.dart';
import 'package:asks/features/ai/nlu/ask_keywords.dart';
import 'package:asks/features/ai/nlu/business_answer.dart';
import 'package:asks/features/ai/nlu/business_question.dart';
import 'package:asks/features/ai/nlu/receipt_reader.dart';
import 'package:asks/features/ai/services/assistant_service.dart';
import 'package:asks/features/auth/models/user_model.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/services/cash_service.dart';
import 'package:asks/features/staff/services/staff_service.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

const _sugar = Product(
    id: 's',
    name: 'Sugar',
    unit: 'kg',
    pricePaisa: 13000,
    stockQuantity: 7,
    lowStockLimit: 0);
const _rice = Product(
    id: 'r',
    name: 'Chawal',
    unit: 'kg',
    pricePaisa: 30000,
    stockQuantity: 4,
    lowStockLimit: 0);

void main() {
  final parser = BusinessQuestionParser(
    customerNames: ['Aslam', 'Bilal Ahmed'],
    supplierNames: ['ABC Wholesale'],
    products: const [_sugar, _rice],
  );

  void expectQ(BusinessQuestion q, QuestionTopic topic,
      {QuestionPeriod period = QuestionPeriod.today,
      String? name,
      int days = 0,
      String? reason}) {
    expect(q.topic, topic, reason: reason);
    expect(q.period, period, reason: reason);
    expect(q.name, name, reason: reason);
    expect(q.days, days, reason: reason);
  }

  void q(String text, QuestionTopic topic,
          {QuestionPeriod period = QuestionPeriod.today,
          String? name,
          int days = 0}) =>
      expectQ(parser.parse(text), topic,
          period: period, name: name, days: days, reason: text);

  group('keyword engine', () {
    test('forgiving words', () {
      expect(normalizeWord('udhaar'), 'udhar');
      expect(sameWord('kharchaa', 'kharcha'), isTrue);
      expect(sameWord('munaffa', 'munafa'), isTrue);
      expect(sameWord('recoverd', 'recovered'), isTrue);
      expect(sameWord('bachi', 'bechi'), isFalse,
          reason: 'short words are not guessed');
      expect(editDistance('aslam', 'aslum'), 1);
    });

    test('spelling slips from phone STT', () {
      q('is mahine ka kharchaa kitna', QuestionTopic.expenses,
          period: QuestionPeriod.month);
      q('aaj ka munaffa', QuestionTopic.profit);
      q('aslum ka udhar', QuestionTopic.customerUdhaar, name: 'Aslam');
      q('bilal ahmad ka udhaar', QuestionTopic.customerUdhaar,
          name: 'Bilal Ahmed');
    });

    test('new topics', () {
      q('aaj kitni cheeni biki', QuestionTopic.productSales, name: 'Sugar');
      q('is mahine chawal kitne bike', QuestionTopic.productSales,
          period: QuestionPeriod.month, name: 'Chawal');
      q('sabse zyada kya bika', QuestionTopic.topProducts);
      q('top selling items this week', QuestionTopic.topProducts,
          period: QuestionPeriod.week);
      q('sabse zyada udhaar kis par hai', QuestionTopic.topDebtors);
      q('who owes the most', QuestionTopic.topDebtors);
      q('is mahine kitna maal khareeda', QuestionTopic.purchases,
          period: QuestionPeriod.month);
      q('easypaisa mein kitna aya', QuestionTopic.methodReceived,
          name: 'easypaisa');
      q('jazz cash se kitne paise aaye', QuestionTopic.methodReceived,
          name: 'jazzcash');
      q('aaj ka hisaab', QuestionTopic.summary);
      q('is mahine bijli ka kharcha', QuestionTopic.expenses,
          period: QuestionPeriod.month, name: 'electricity');
      q('kiraya kitna diya', QuestionTopic.expenses, name: 'rent');
      q('madad', QuestionTopic.help);
      q('dal kitni bachi hai', QuestionTopic.stock, name: 'Daal');
    });

    test('more periods', () {
      q('parson ki sale', QuestionTopic.sales,
          period: QuestionPeriod.dayBefore);
      q('pichle mahine ka munafa', QuestionTopic.profit,
          period: QuestionPeriod.lastMonth);
      q('is saal ki sale', QuestionTopic.sales, period: QuestionPeriod.year);
      q('last year sales', QuestionTopic.sales,
          period: QuestionPeriod.lastYear);
      q('15 din ka kharcha', QuestionTopic.expenses,
          period: QuestionPeriod.days, days: 15);
      q('pandrah din ki sale', QuestionTopic.sales,
          period: QuestionPeriod.days, days: 15);
      q('last 30 days profit', QuestionTopic.profit,
          period: QuestionPeriod.days, days: 30);
    });

    test('follow-ups keep the topic', () {
      final first = parser.parse('aaj kitni sale hui');
      expectQ(parser.parse('aur kal?', previous: first), QuestionTopic.sales,
          period: QuestionPeriod.yesterday);
      final aslam = parser.parse('Aslam ka udhaar');
      expectQ(parser.parse('aur bilal ahmed ka?', previous: aslam),
          QuestionTopic.customerUdhaar,
          name: 'Bilal Ahmed');
      final sugar = parser.parse('is mahine kitni cheeni biki');
      expectQ(parser.parse('aur chawal?', previous: sugar),
          QuestionTopic.productSales,
          period: QuestionPeriod.month, name: 'Chawal');
      final month = parser.parse('is mahine ki sale');
      expectQ(
          parser.parse('aur kharcha?', previous: month), QuestionTopic.expenses,
          period: QuestionPeriod.month);
      expectQ(
          parser.parse('kya haal hai', previous: month), QuestionTopic.unknown);
    });

    test('several questions in one sentence', () {
      final qs = parser.parseAll('is mahine ki sale aur kharcha kitna hai');
      expect(qs.length, 2);
      expectQ(qs[0], QuestionTopic.sales, period: QuestionPeriod.month);
      expectQ(qs[1], QuestionTopic.expenses, period: QuestionPeriod.month);
      final two = parser.parseAll('Aslam aur Bilal Ahmed ka udhaar');
      expect([for (final x in two) x.name], ['Aslam', 'Bilal Ahmed']);
      expect(parser.parseAll('Aaj kitni sale hui?').length, 1);
    });

    test('every suggestion chip is understood', () {
      for (final lang in ['en', 'roman_ur', 'ur']) {
        for (final t in QuestionTopic.values) {
          for (final p in [
            QuestionPeriod.today,
            QuestionPeriod.yesterday,
            QuestionPeriod.week,
            QuestionPeriod.month,
            QuestionPeriod.lastMonth,
            QuestionPeriod.year,
          ]) {
            final s = suggestionText(t, p, lang);
            if (s == null) continue;
            expect(parser.parse(s).topic, t, reason: '$lang: $s');
          }
        }
      }
      final next = followUps(
          const BusinessQuestion(QuestionTopic.sales, QuestionPeriod.today),
          'roman_ur');
      expect(next,
          ['Kal ki sale?', 'Aaj ka munafa?', 'Aaj sabse zyada kya bika?']);
    });
  });

  group('new answers', () {
    test('sentences', () {
      expect(
          answerSentence(
              const BusinessAnswer(
                  BusinessQuestion(
                      QuestionTopic.productSales, QuestionPeriod.today,
                      name: 'Sugar'),
                  quantity: 3,
                  unit: 'kg',
                  paisa: 39000),
              'roman_ur'),
          'Aaj 3 kilo Sugar bika, 390 rupay ka.');
      expect(
          answerSentence(
              const BusinessAnswer(
                  BusinessQuestion(
                      QuestionTopic.topDebtors, QuestionPeriod.today),
                  ranked: [MapEntry('Aslam', 41000), MapEntry('Bilal', 5000)]),
              'en'),
          'Most Udhaar: Aslam Rs. 410, Bilal Rs. 50.');
      expect(
          answerSentence(
              const BusinessAnswer(
                  BusinessQuestion(QuestionTopic.expenses, QuestionPeriod.month,
                      name: 'electricity'),
                  paisa: 200000),
              'roman_ur'),
          'Is mahine bijli ka kharcha 2,000 rupay hai.');
      expect(
          answerSentence(
              const BusinessAnswer(BusinessQuestion(
                  QuestionTopic.sales, QuestionPeriod.days,
                  days: 15)),
              'en'),
          'In the last 15 days there were no sales.');
      expect(helpSentence('roman_ur'), startsWith('Aap ye pooch sakte hain'));
    });
  });

  group('receipt photo', () {
    test('items, total, and it adds up', () {
      final r = readReceipt(
        'ABC Wholesale\n'
        'Date 05/11/2026  10:42\n'
        'Tel 0300-1234567\n'
        'Item Qty Rate Amount\n'
        'Cheeni 10kg 1000\n'
        'Oil 2 x 305 610\n'
        'Sub Total 1610\n'
        'Grand Total Rs. 1,610\n'
        'Cash 2000\n'
        'Change 390\n',
        supplierNames: ['ABC Wholesale'],
        products: const [_sugar],
      );
      expect([for (final l in r.items) l.label], ['Sugar', 'Oil']);
      expect(r.itemsTotalPaisa, 161000);
      expect(r.statedTotalPaisa, 161000);
      expect(r.differencePaisa, 0);
      expect(r.supplier, 'ABC Wholesale');
      expect(
          receiptSentence(r, 'roman_ur'),
          'Parchi parh li: 2 cheezen, jor 1,610 rupay. Sugar 1,000 rupay, '
          'Oil 610 rupay. Total 1,610 rupay, jor theek hai.');
    });

    test('a wrong total is caught', () {
      final r = readReceipt('Sugar 390\nTea 250.50\nTotal 700');
      expect(r.itemsTotalPaisa, 64050);
      expect(r.differencePaisa, -5950);
      expect(
          receiptSentence(r, 'en'),
          endsWith('The receipt says Rs. 700: a difference of Rs. 59.5. '
              'Please check it again.'));
    });

    test('price column read apart from names', () {
      final r = readReceipt('Sugar\nOil\n390\n610\n1000');
      expect(r.statedTotalPaisa, 100000);
      expect(r.items.length, 2);
      expect(r.differencePaisa, 0);
    });

    test('nothing readable', () {
      final r = readReceipt('Thank you for shopping');
      expect(r.isEmpty, isTrue);
      expect(receiptSentence(r, 'roman_ur'), startsWith('Is photo mein'));
    });
  });

  group('service on the real schema', () {
    late UserModel owner;
    late UserModel staff;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_asksmart_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      final shop = await AuthService().registerShop(
          shopName: 'Ali Kiryana',
          ownerName: 'Ali',
          language: 'roman_ur',
          pin: '1234');
      owner =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '1234'))!;
      Session.current = owner;
      final inv = InventoryService();
      final sugar = await inv.addProduct(
          name: 'Sugar', unit: 'kg', pricePaisa: 13000, openingStock: 20);
      await inv.addProduct(
          name: 'Oil', unit: 'bottle', pricePaisa: 61000, openingStock: 5);
      await CustomerService().addCustomer(name: 'Aslam', creditLimitPaisa: 0);
      await CustomerService().addCustomer(name: 'Bilal', creditLimitPaisa: 0);
      final sup = SupplierService();
      final abc = await sup.addSupplier(name: 'ABC Wholesale');
      await sup.addPurchase(supplierId: abc, lines: [
        PurchaseLineInput(productId: sugar, quantity: 10, unitCostPaisa: 10000),
      ]);
      await CashService().setOpeningCash(50000);
      Future<void> sale(
              String? who, SaleItemInput item, Map<String, int> pay) =>
          SaleService().saveSale(
              shopId: shop.shopId,
              userId: owner.userId,
              customerName: who,
              items: [item],
              payments: pay);
      await sale(
          null,
          const SaleItemInput(
              name: 'Sugar', quantity: 3, unit: 'kg', unitPricePaisa: 13000),
          const {'cash': 26000, 'easypaisa': 13000});
      await sale(
          'Aslam',
          const SaleItemInput(
              name: 'Oil', quantity: 1, unit: 'bottle', unitPricePaisa: 61000),
          const {'udhaar': 61000});
      await sale(
          'Bilal',
          const SaleItemInput(
              name: 'Sugar', quantity: 1, unit: 'kg', unitPricePaisa: 13000),
          const {'udhaar': 13000});
      await ExpenseService().addExpense(
          category: 'electricity', amountPaisa: 15000, userId: owner.userId);
      await StaffService()
          .add(by: owner, name: 'Kashif', role: 'staff', pin: '5555');
      staff = (await AuthService().userWithPin('5555'))!;
    });

    Future<String> ask(String text,
        {UserModel? as, BusinessQuestion? previous}) async {
      Session.current = as ?? owner;
      final a = await AssistantService().answerAll(text, previous: previous);
      return a.map((x) => answerSentence(x, 'roman_ur')).join(' ');
    }

    test('new topics from the records', () async {
      expect(await ask('aaj kitni cheeni biki'),
          'Aaj 4 kilo Sugar bika, 520 rupay ka.');
      expect(await ask('sabse zyada kya bika'),
          'Aaj sabse zyada bikne wali cheezen: Oil 610 rupay, Sugar 520 rupay.');
      expect(await ask('sabse zyada udhaar kis par hai'),
          'Sabse zyada Udhaar: Aslam 610 rupay, Bilal 130 rupay.');
      expect(await ask('easypaisa mein kitna aya'),
          'Aaj Easypaisa mein 130 rupay aaye.');
      expect(await ask('aaj bijli ka kharcha'),
          'Aaj bijli ka kharcha 150 rupay hai.');
      expect(await ask('is mahine kitna maal khareeda'),
          'Is mahine 1,000 rupay ka maal khareeda gaya. Suppliers ko 0 rupay diye.');
      expect(
          await ask('aaj ka hisaab'),
          startsWith('Aaj: sale 1,130 rupay (3 sale), kharcha 150 rupay, '
              'naya Udhaar 740 rupay, Udhaar wapas 0 rupay, munafa'));
    });

    test('two questions, a follow-up, staff limits', () async {
      expect(
          await ask('aaj ki sale aur kharcha'),
          'Aaj 1,130 rupay ki sale hui, 3 sale. Cash 260 rupay, Easypaisa '
          '130 rupay, Udhaar 740 rupay. Aaj ka kharcha 150 rupay hai.');
      final p = AssistantService();
      final first = (await p.answerAll('aaj ki sale')).last.question;
      expect(await ask('aur kal?', previous: first), 'Kal koi sale nahi hui.');
      // Staff: today's sales yes, the kharcha part no.
      expect(await ask('aaj ki sale aur kharcha', as: staff),
          endsWith('Ye maloomat aap ke liye band hai. Owner se poochein.'));
      expect(await ask('sabse zyada udhaar kis par hai', as: staff),
          'Ye maloomat aap ke liye band hai. Owner se poochein.');
    });

    test('photo: a supplier bill gets the supplier balance', () async {
      Session.current = owner;
      final a = await AssistantService()
          .answerPhoto('ABC Wholesale\nCheeni 10 kg 1000\nTotal 1000');
      expect(
          a.sentence('roman_ur'),
          'Parchi parh li: 1 cheezen, jor 1,000 rupay. Sugar 1,000 rupay. '
          'Total 1,000 rupay, jor theek hai. '
          'Aap ne ABC Wholesale ko 1,000 rupay dene hain.');
      final question = await AssistantService().answerPhoto('Aslam ka udhaar?');
      expect(question.receipt, isNull);
      expect(question.sentence('roman_ur'), 'Aslam ka 610 rupay Udhaar hai.');
    });
  });
}
