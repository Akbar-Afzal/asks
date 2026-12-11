// Paper Step 13: AI Business Assistant (Requirement 22, Screen 12).
// The pure parts (question -> topic + period, answer sentences in English,
// Roman Urdu and Urdu) and the service on the real schema (figures from the
// shop's own records; Step 12 permissions on answers).
// Desktop SQLite, no phone needed:
//   flutter test test/step_13_assistant_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/session/session.dart';
import 'package:asks/features/ai/nlu/business_answer.dart';
import 'package:asks/features/ai/nlu/business_question.dart';
import 'package:asks/features/ai/services/assistant_service.dart';
import 'package:asks/features/auth/models/user_model.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/expenses/services/expense_service.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/payments/services/cash_service.dart';
import 'package:asks/features/payments/services/payment_service.dart';
import 'package:asks/features/staff/services/staff_service.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

void main() {
  group('questions', () {
    final parser = BusinessQuestionParser(
      customerNames: ['Aslam', 'Bilal Ahmed', 'اسلم'],
      supplierNames: ['ABC Wholesale'],
      products: const [
        Product(
            id: 's',
            name: 'Sugar',
            unit: 'kg',
            pricePaisa: 13000,
            stockQuantity: 7,
            lowStockLimit: 0),
      ],
    );

    void expectQ(String text, QuestionTopic topic,
        {QuestionPeriod period = QuestionPeriod.today, String? name}) {
      final q = parser.parse(text);
      expect(q.topic, topic, reason: text);
      expect(q.period, period, reason: text);
      expect(q.name, name, reason: text);
    }

    test("the paper's three examples (Req. 22, Screen 12)", () {
      expectQ('Aaj kitni sale hui?', QuestionTopic.sales);
      expectQ('Aslam ka kitna Udhaar hai?', QuestionTopic.customerUdhaar,
          name: 'Aslam');
      expectQ('Is mahine ka kharcha kitna hai?', QuestionTopic.expenses,
          period: QuestionPeriod.month);
    });

    test('Urdu script and English', () {
      expectQ('آج کتنی سیل ہوئی؟', QuestionTopic.sales);
      expectQ('اسلم کا کتنا ادھار ہے؟', QuestionTopic.customerUdhaar,
          name: 'اسلم');
      expectQ('اس مہینے کا خرچہ؟', QuestionTopic.expenses,
          period: QuestionPeriod.month);
      expectQ('How much did we sell today?', QuestionTopic.sales);
      expectQ('How much does bilal ahmed owe?', QuestionTopic.customerUdhaar,
          name: 'Bilal Ahmed');
    });

    test('periods', () {
      expectQ('kal ki sale kitni thi', QuestionTopic.sales,
          period: QuestionPeriod.yesterday);
      expectQ('pichle hafte ki sale', QuestionTopic.sales,
          period: QuestionPeriod.week);
      expectQ('saat din ki sale', QuestionTopic.sales,
          period: QuestionPeriod.week);
      expectQ('sales this month', QuestionTopic.sales,
          period: QuestionPeriod.month);
    });

    test('other figures the app keeps', () {
      expectQ('is mahine ka munafa kitna hai', QuestionTopic.profit,
          period: QuestionPeriod.month);
      expectQ('kul udhaar kitna hai', QuestionTopic.totalUdhaar);
      expectQ('aaj kitna udhaar wapas mila', QuestionTopic.udhaarRecovered);
      expectQ('aaj kitna udhaar diya', QuestionTopic.udhaarGiven);
      expectQ('galle mein kitna cash hai', QuestionTopic.cash);
      expectQ('cheeni kitni bachi hai', QuestionTopic.stock, name: 'Sugar');
      expectQ('kaun si cheezen kam hain', QuestionTopic.lowStock);
      expectQ('ABC Wholesale ko kitna dena hai', QuestionTopic.supplierOwed,
          name: 'ABC Wholesale');
      expectQ('suppliers ko kitna dena hai', QuestionTopic.totalPayable);
      expectQ('hello', QuestionTopic.unknown);
    });
  });

  group('answers', () {
    const today = BusinessQuestion(QuestionTopic.sales, QuestionPeriod.today);

    test('sales in three languages, split by method', () {
      const a = BusinessAnswer(today,
          paisa: 100000, count: 2, byMethod: {'cash': 40000, 'udhaar': 60000});
      expect(answerSentence(a, 'roman_ur'),
          'Aaj 1,000 rupay ki sale hui, 2 sale. Cash 400 rupay, Udhaar 600 rupay.');
      expect(answerSentence(a, 'en'),
          'Today sales were Rs. 1,000 from 2 sales. Cash Rs. 400, Udhaar Rs. 600.');
      expect(answerSentence(a, 'ur'),
          'آج 1,000 روپے کی سیل ہوئی، 2 سیل۔ نقد 400 روپے، ادھار 600 روپے۔');
      expect(answerSentence(const BusinessAnswer(today), 'roman_ur'),
          'Aaj koi sale nahi hui.');
    });

    test('Udhaar, expenses, profit, stock, supplier, not allowed', () {
      const aslam = BusinessQuestion(
          QuestionTopic.customerUdhaar, QuestionPeriod.today,
          name: 'Aslam');
      expect(
          answerSentence(const BusinessAnswer(aslam, paisa: 61000), 'roman_ur'),
          'Aslam ka 610 rupay Udhaar hai.');
      expect(answerSentence(const BusinessAnswer(aslam), 'en'),
          'Aslam owes nothing.');
      expect(
          answerSentence(
              const BusinessAnswer(
                  BusinessQuestion(
                      QuestionTopic.expenses, QuestionPeriod.month),
                  paisa: 1500000),
              'roman_ur'),
          'Is mahine ka kharcha 15,000 rupay hai.');
      expect(
          answerSentence(
              const BusinessAnswer(
                  BusinessQuestion(QuestionTopic.profit, QuestionPeriod.today),
                  paisa: -5000),
              'en'),
          'Today the net loss after expenses is Rs. 50.');
      expect(
          answerSentence(
              const BusinessAnswer(
                  BusinessQuestion(QuestionTopic.stock, QuestionPeriod.today,
                      name: 'Sugar'),
                  quantity: 7.5,
                  unit: 'kg'),
              'roman_ur'),
          'Sugar ka stock 7.5 kilo hai.');
      expect(
          answerSentence(
              const BusinessAnswer(
                  BusinessQuestion(
                      QuestionTopic.supplierOwed, QuestionPeriod.today,
                      name: 'ABC'),
                  paisa: 100000),
              'en'),
          'You owe ABC Rs. 1,000.');
      expect(answerSentence(const BusinessAnswer.notAllowed(aslam), 'roman_ur'),
          'Ye maloomat aap ke liye band hai. Owner se poochein.');
      expect(
          answerSentence(
              const BusinessAnswer(BusinessQuestion(
                  QuestionTopic.unknown, QuestionPeriod.today)),
              'roman_ur'),
          startsWith(
              'Main ye sawal nahi samjha. Aise poochein: Aaj kitni sale hui?'));
    });

    test('permissions per topic (Step 12)', () {
      String? p(QuestionTopic t, [QuestionPeriod d = QuestionPeriod.today]) =>
          AssistantService.permissionFor(BusinessQuestion(t, d));
      expect(p(QuestionTopic.sales), isNull, reason: 'on the Dashboard');
      expect(p(QuestionTopic.sales, QuestionPeriod.month), 'reports');
      expect(p(QuestionTopic.customerUdhaar), 'khata');
      expect(p(QuestionTopic.expenses), 'payments');
      expect(p(QuestionTopic.stock), 'inventory');
      expect(p(QuestionTopic.totalPayable), 'suppliers');
      expect(p(QuestionTopic.profit), 'reports');
    });
  });

  group('service on the real schema', () {
    late UserModel owner;
    late UserModel staff;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_step13_').path);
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
          name: 'Sugar',
          unit: 'kg',
          pricePaisa: 13000,
          openingStock: 20,
          lowStockLimit: 30);
      await inv.addProduct(
          name: 'Oil', unit: 'bottle', pricePaisa: 61000, openingStock: 5);
      final aslam = await CustomerService()
          .addCustomer(name: 'Aslam', creditLimitPaisa: 0);
      final sup = SupplierService();
      final abc = await sup.addSupplier(name: 'ABC Wholesale');
      await sup.addPurchase(supplierId: abc, lines: [
        PurchaseLineInput(productId: sugar, quantity: 10, unitCostPaisa: 10000),
      ]);
      await CashService().setOpeningCash(50000);
      await SaleService().saveSale(
        shopId: shop.shopId,
        userId: owner.userId,
        items: const [
          SaleItemInput(
              name: 'Sugar', quantity: 3, unit: 'kg', unitPricePaisa: 13000)
        ],
        payments: const {'cash': 39000},
      );
      await SaleService().saveSale(
        shopId: shop.shopId,
        userId: owner.userId,
        customerName: 'Aslam',
        items: const [
          SaleItemInput(
              name: 'Oil', quantity: 1, unit: 'bottle', unitPricePaisa: 61000)
        ],
        payments: const {'udhaar': 61000},
      );
      await PaymentService().recordCustomerPayment(
          customerId: aslam,
          amountPaisa: 20000,
          method: 'cash',
          userId: owner.userId);
      await ExpenseService().addExpense(
          category: 'rent', amountPaisa: 15000, userId: owner.userId);
      await StaffService()
          .add(by: owner, name: 'Bilal', role: 'staff', pin: '5555');
      staff = (await AuthService().userWithPin('5555'))!;
    });

    Future<String> ask(String text, {UserModel? as}) async {
      Session.current = as ?? owner;
      final a = await AssistantService().answer(text);
      return answerSentence(a, 'roman_ur');
    }

    test("the paper's three questions answered from the records", () async {
      expect(await ask('Aaj kitni sale hui?'),
          'Aaj 1,000 rupay ki sale hui, 2 sale. Cash 390 rupay, Udhaar 610 rupay.');
      expect(await ask('Aslam ka kitna Udhaar hai?'),
          'Aslam ka 410 rupay Udhaar hai.');
      expect(await ask('Is mahine ka kharcha kitna hai?'),
          'Is mahine ka kharcha 150 rupay hai.');
    });

    test('the other figures', () async {
      expect(await ask('kal ki sale'), 'Kal koi sale nahi hui.');
      expect(await ask('kul udhaar kitna hai'),
          'Kul Udhaar 410 rupay hai, 1 customers par.');
      expect(await ask('aaj kitna udhaar wapas mila'),
          'Aaj 200 rupay Udhaar wapas mila.');
      expect(await ask('galle mein kitna cash hai'),
          'Galle mein 940 rupay cash hona chahiye.',
          reason: '500 opening + 390 sale + 200 payment - 150 rent');
      // Profit: 1,000 sales - 300 sugar cost - 150 rent; oil has no
      // purchase cost, so it is an upper bound.
      expect(await ask('aaj ka munafa'),
          startsWith('Aaj kharche ke baad 550 rupay munafa hai. Kuch cheezon'));
      expect(
          await ask('cheeni kitni bachi hai'), 'Sugar ka stock 27 kilo hai.');
      expect(
          await ask('kaun si cheezen kam hain'), 'Ye cheezen kam hain: Sugar.');
      expect(await ask('ABC Wholesale ko kitna dena hai'),
          'Aap ne ABC Wholesale ko 1,000 rupay dene hain.');
    });

    test('Staff (Sales only) gets only what they may open', () async {
      expect(await ask('Aaj kitni sale hui?', as: staff),
          startsWith('Aaj 1,000 rupay ki sale hui'));
      for (final q in [
        'Aslam ka kitna Udhaar hai?',
        'Is mahine ka kharcha kitna hai?',
        'is mahine ki sale',
        'cheeni kitni bachi hai',
        'aaj ka munafa',
      ]) {
        expect(await ask(q, as: staff),
            'Ye maloomat aap ke liye band hai. Owner se poochein.',
            reason: q);
      }
    });
  });
}
