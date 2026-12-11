// Paper Step 7: the on-device NLU (text -> transaction). Pure Dart, no
// phone needed: flutter test test/step_7_nlu_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:asks/features/ai/models/parsed_entry.dart';
import 'package:asks/features/ai/nlu/transaction_parser.dart';
import 'package:asks/features/inventory/models/product_model.dart';

Product _p(String id, String name, String unit, int rupees) => Product(
      id: id,
      name: name,
      unit: unit,
      pricePaisa: rupees * 100,
      stockQuantity: 10,
      lowStockLimit: 0,
    );

void main() {
  final parser = TransactionParser(
    customerNames: ['Aslam', 'Kamran', 'Ali Raza'],
    products: [
      _p('p1', 'Sugar', 'kg', 130),
      _p('p2', 'Oil', 'bottle', 610),
      _p('p3', 'Milk', 'pack', 0), // no price set
    ],
  );

  test('paper example: Aslam ko teen kilo cheeni udhaar di', () {
    final e = parser.parse('Aslam ko teen kilo cheeni udhaar di.');
    expect(e.kind, EntryKind.sale);
    expect(e.customerName, 'Aslam');
    expect(e.customerKnown, isTrue);
    expect(e.items, hasLength(1));
    expect(e.items.first.name, 'Sugar');
    expect(e.items.first.productId, 'p1');
    expect(e.items.first.quantity, 3);
    expect(e.items.first.unit, 'kg');
    expect(e.items.first.unitPricePaisa, 13000);
    expect(e.saleTotalPaisa, 39000);
    expect(e.method, 'udhaar');
    expect(e.notes, isEmpty);
  });

  test('Urdu script: اسلم کو تین کلو چینی ادھار دی', () {
    final e = parser.parse('اسلم کو تین کلو چینی ادھار دی');
    expect(e.kind, EntryKind.sale);
    // The Khata has "Aslam" in English letters: the Urdu name finds it.
    expect(e.customerName, 'Aslam');
    expect(e.customerKnown, isTrue);
    expect(e.items.first.name, 'Sugar');
    expect(e.items.first.quantity, 3);
    expect(e.method, 'udhaar');
  });

  test('digits from STT and quantity after the item', () {
    final e = parser.parse('Kamran cheeni 2 kg aur tel 1 botal cash');
    expect(e.kind, EntryKind.sale);
    expect(e.customerName, 'Kamran');
    expect(e.items.map((i) => i.name), ['Sugar', 'Oil']);
    expect(e.items.map((i) => i.quantity), [2, 1]);
    expect(e.items.map((i) => i.unit), ['kg', 'bottle']);
    expect(e.saleTotalPaisa, 26000 + 61000);
    expect(e.method, 'cash');
  });

  test('paper Screen 3 sale with split payment', () {
    final e = parser.parse('Aslam, cheeni teen kilo 390, tel ek botal 610, '
        'cash 400 easypaisa 300 udhaar 300');
    expect(e.kind, EntryKind.sale);
    expect(e.items.map((i) => i.lineTotalPaisa), [39000, 61000]);
    expect(e.saleTotalPaisa, 100000);
    expect(e.split, {'cash': 40000, 'easypaisa': 30000, 'udhaar': 30000});
    expect(e.method, isNull);
  });

  test('split said amount-first: 400 cash 300 easypaisa 300 udhaar', () {
    final e = parser.parse(
        'Aslam ko 3 kilo cheeni aur 1 botal tel, 400 cash 300 easypaisa 300 udhaar');
    expect(e.split, {'cash': 40000, 'easypaisa': 30000, 'udhaar': 30000});
    expect(e.saleTotalPaisa, 100000);
  });

  test('printed receipt from OCR', () {
    final e = parser.parse('Sugar 3kg 390\nOil 1 610\nTotal Rs. 1,000');
    expect(e.kind, EntryKind.sale);
    expect(e.items.map((i) => i.quantity), [3, 1]);
    expect(e.items.map((i) => i.unitPricePaisa), [13000, 61000]);
    expect(e.amountPaisa, 100000);
    expect(e.notes, isNot(contains(startsWith('Said total'))));
  });

  test('spoken price differs from shop price -> note, spoken wins', () {
    final e = parser.parse('Aslam ko 3 kilo cheeni 450 rupay udhaar');
    expect(e.items.first.unitPricePaisa, 15000);
    expect(e.notes, contains(startsWith('Sugar: said price differs')));
  });

  test('unknown item with a spoken amount gets that price', () {
    final e = parser.parse('Kamran ko 2 kilo chawal 300 rupay naqad');
    expect(e.items.first.name, 'Rice');
    expect(e.items.first.productId, isNull);
    expect(e.items.first.unitPricePaisa, 15000);
    expect(e.method, 'cash');
  });

  test('product without price -> note', () {
    final e = parser.parse('ek dabba doodh cash');
    expect(e.items.first.name, 'Milk');
    expect(e.items.first.unit, 'pack');
    expect(e.items.first.unitPricePaisa, isNull);
    expect(e.notes, contains('Price of Milk not known.'));
  });

  test('"de do" is not the number 2; paanch sau = 500', () {
    final e = parser.parse('Kamran ko paanch sau ka udhaar likh do');
    expect(e.kind, EntryKind.sale);
    expect(e.amountPaisa, 50000);
    expect(e.split, isEmpty);
    expect(e.method, 'udhaar');
    expect(e.notes, contains('No item was said: please add the items.'));
  });

  test('paper example: Rs. 500 Udhaar to Kamran (English)', () {
    final e = parser.parse('Add Rs. 500 udhaar to Kamran');
    expect(e.kind, EntryKind.sale);
    expect(e.customerName, 'Kamran');
    expect(e.amountPaisa, 50000);
    expect(e.method, 'udhaar');
  });

  test('customer pays back: Aslam ne 500 diye', () {
    final e = parser.parse('Aslam ne 500 rupay diye easypaisa se');
    expect(e.kind, EntryKind.payment);
    expect(e.customerName, 'Aslam');
    expect(e.amountPaisa, 50000);
    expect(e.method, 'easypaisa');
  });

  test('payment without method -> cash with a note', () {
    final e = parser.parse('Ali Raza ne do hazar paanch sau jama karwaye');
    expect(e.kind, EntryKind.payment);
    expect(e.customerName, 'Ali Raza');
    expect(e.amountPaisa, 250000);
    expect(e.method, 'cash');
    expect(e.notes, contains('Method not said: Cash chosen.'));
  });

  test('new customer name is title-cased and flagged', () {
    final e = parser.parse('bilal ne 200 wapas kiye');
    expect(e.kind, EntryKind.payment);
    expect(e.customerName, 'Bilal');
    expect(e.customerKnown, isFalse);
    expect(e.notes, contains('Bilal is not in the Khata.'));
  });

  test('expenses: bijli, rickshaw ka kiraya, tankhwah', () {
    final a = parser.parse('bijli ka bill 2000 rupay');
    expect(a.kind, EntryKind.expense);
    expect(a.expenseCategory, 'electricity');
    expect(a.amountPaisa, 200000);

    final b = parser.parse('rickshaw ka kiraya 150');
    expect(b.expenseCategory, 'transport');

    final c = parser.parse('دکان کا کرایہ ۵۰۰۰ روپے');
    expect(c.kind, EntryKind.expense);
    expect(c.expenseCategory, 'rent');
    expect(c.amountPaisa, 500000);
  });

  test('nonsense and empty text -> unknown', () {
    expect(parser.parse('hello kya haal hai').kind, EntryKind.unknown);
    expect(parser.parse('   ').kind, EntryKind.unknown);
  });

  test('udhaar without a customer -> note', () {
    final e = parser.parse('teen kilo cheeni udhaar');
    expect(e.notes, contains('Udhaar needs a customer name.'));
  });

  // ---- Rate per unit and Urdu-script names (Speak made flexible) ----

  test('quantity after the product: Aslam ko cheeni 5 kilo udhar di', () {
    final e = parser.parse('Aslam ko cheeni 5 kilo udhar di');
    expect(e.customerName, 'Aslam');
    expect(e.items.single.quantity, 5);
    expect(e.items.single.unitPricePaisa, 13000, reason: 'shop rate');
    expect(e.saleTotalPaisa, 65000);
    expect(e.method, 'udhaar');
  });

  for (final s in [
    'Aslam ko 5 kilo cheeni 140 rupay kilo udhar di',
    'Aslam ko 5 kilo cheeni 140 ka kilo udhar di',
    'Aslam ko 5 kilo cheeni 140 per kg udhar',
    'اسلم کو 5 کلو چینی 140 روپے فی کلو ادھار دی',
  ]) {
    test('a spoken rate is per kilo, not the total: $s', () {
      final e = parser.parse(s);
      expect(e.items.single.unitPricePaisa, 14000);
      expect(e.saleTotalPaisa, 70000);
    });
  }

  test('a spoken total is still the total: 5 kilo cheeni 700 rupay', () {
    final e = parser.parse('Aslam ko 5 kilo cheeni 700 rupay udhar di');
    expect(e.items.single.unitPricePaisa, 14000);
    expect(e.saleTotalPaisa, 70000);
  });

  test('"5 kilo" right after a number is still a quantity', () {
    final e = parser.parse('Aslam ko cheeni 5 kilo udhar');
    expect(e.items.single.quantity, 5);
  });

  test('Urdu script name finds the Khata name in English letters', () {
    final e = parser.parse('اسلم کو پانچ کلو چینی ادھار دی');
    expect(e.customerName, 'Aslam');
    expect(e.customerKnown, isTrue);
    expect(e.notes, isEmpty, reason: 'no "new customer" note');
    final two = parser.parse('علی رضا کو دو کلو چینی ادھار دی');
    expect(two.customerName, 'Ali Raza');
  });

  test('an unknown Urdu name stays a new customer', () {
    final e = parser.parse('زبیر کو دو کلو چینی ادھار دی');
    expect(e.customerKnown, isFalse);
  });
}
