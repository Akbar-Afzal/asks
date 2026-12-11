// Paper Step 8: the pure rules behind the AI Verification screen (spoken
// answer, when CONFIRM is allowed, the question). No phone needed:
//   flutter test test/step_8_verify_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:asks/features/ai/nlu/summary.dart';
import 'package:asks/features/ai/nlu/transaction_parser.dart';
import 'package:asks/features/ai/nlu/verify_answer.dart';
import 'package:asks/features/ai/services/ai_save_service.dart';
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
    customerNames: ['Aslam', 'Kamran'],
    products: [
      _p('p1', 'Sugar', 'kg', 130),
      _p('p2', 'Oil', 'bottle', 610),
      _p('p3', 'Milk', 'pack', 0), // no price set
    ],
  );

  group('spoken answer (paper: "Haan" or "Nahi")', () {
    test('yes words -> confirm', () {
      for (final t in [
        'Haan',
        'haan ji',
        'han',
        'Ji',
        'theek hai',
        'yes',
        'OK',
        'sahi hai',
        'ہاں',
        'جی ہاں',
        'ٹھیک ہے'
      ]) {
        expect(parseVerifyAnswer(t), VerifyAnswer.confirm, reason: t);
      }
    });

    test('no words -> reject, and "no" wins over "yes"', () {
      for (final t in [
        'Nahi',
        'nahin',
        'no',
        'ghalat hai',
        'ji nahi',
        'theek nahi hai',
        'save mat karo',
        'نہیں',
        'غلط'
      ]) {
        expect(parseVerifyAnswer(t), VerifyAnswer.reject, reason: t);
      }
    });

    test('change words -> edit, and they win over "nahi"', () {
      for (final t in ['badlo', 'edit', 'nahi, badlo', 'تبدیل کرو']) {
        expect(parseVerifyAnswer(t), VerifyAnswer.edit, reason: t);
      }
    });

    test('anything else -> unclear (never saves)', () {
      for (final t in ['', 'hmm', 'Aslam', 'kitne ka hai']) {
        expect(parseVerifyAnswer(t), VerifyAnswer.unclear, reason: t);
      }
    });
  });

  group('CONFIRM allowed only when complete', () {
    test('paper Screen 4: Aslam, Sugar 3 kg, Rs. 390, Udhaar -> savable', () {
      final e = parser.parse('Aslam ko teen kilo cheeni udhaar di');
      expect(AiSaveService.missing(e), isNull);
      expect(AiSaveService.salePayments(e), {'udhaar': 39000});
    });

    test('paper split example adds up -> savable', () {
      final e = parser.parse('Aslam ko 3 kilo cheeni aur 1 bottle oil, '
          'cash 400 easypaisa 300 udhaar 300');
      expect(AiSaveService.missing(e), isNull);
    });

    test('no items (Rs. 500 Udhaar to Kamran) -> EDIT', () {
      final e = parser.parse('Add Rs. 500 udhaar to Kamran');
      expect(AiSaveService.missing(e), contains('No item was said'));
    });

    test('no price -> EDIT', () {
      final e = parser.parse('2 pack milk cash');
      expect(AiSaveService.missing(e), contains('Price of Milk'));
    });

    test('no payment method -> EDIT', () {
      final e = parser.parse('Aslam ko 2 kilo cheeni');
      expect(AiSaveService.missing(e), contains('Payment method not said'));
    });

    test('split does not add up to the total -> EDIT', () {
      final e = parser.parse('Aslam ko 3 kilo cheeni, cash 100 udhaar 100');
      expect(AiSaveService.missing(e), contains('Payments add up to'));
    });

    test('Udhaar without a customer -> EDIT', () {
      final e = parser.parse('3 kilo cheeni udhaar');
      expect(AiSaveService.missing(e), contains('customer name'));
    });

    test('payment from a Khata customer -> savable; unknown name -> EDIT', () {
      expect(AiSaveService.missing(parser.parse('Aslam ne 500 rupay diye')),
          isNull);
      expect(AiSaveService.missing(parser.parse('Bilal ne 500 rupay diye')),
          contains('not in the Khata'));
    });

    test('expense -> savable', () {
      expect(AiSaveService.missing(parser.parse('bijli ka bill 2000')), isNull);
    });
  });

  test('question in the shop language', () {
    expect(verifyQuestion('roman_ur', complete: true),
        'Kya yeh theek hai? Haan ya Nahi bolein.');
    expect(
        verifyQuestion('en', complete: true), startsWith('Is this correct?'));
    expect(verifyQuestion('ur', complete: true), startsWith('کیا یہ درست ہے؟'));
    expect(verifyQuestion('en', complete: false), contains('EDIT'));
  });
}
