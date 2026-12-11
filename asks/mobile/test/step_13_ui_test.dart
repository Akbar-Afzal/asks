// Paper Step 13 through the real screens (360 x 780, desktop SQLite):
// Dashboard "Ask" tile -> Screen 12 "ASK ASKS" -> tap the paper's example
// "Aaj kitni sale hui?" -> answer from the records -> type a Khata
// question -> answer; Staff (Sales only) is told to ask the Owner.
//   flutter test test/step_13_ui_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/staff/services/staff_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';
import 'package:asks/main.dart';

Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final f in [
    'roboto-regular.ttf',
    'roboto-bold.ttf',
    'roboto-medium.ttf'
  ]) {
    final bytes = File('$dir/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
  // The app's own font (pubspec: assets/fonts).
  final poppins = FontLoader('Poppins');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = File('assets/fonts/Poppins-$w.ttf').readAsBytesSync();
    poppins.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await poppins.load();
}

void main() {
  setUpAll(() async {
    await _loadRoboto();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Own folder: test files run in parallel and must not share asks.db.
    await databaseFactory.setDatabasesPath(
        Directory.systemTemp.createTempSync('asks_step13ui_').path);
    await databaseFactory
        .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
    final shop = await AuthService().registerShop(
      shopName: 'Ali Kiryana',
      ownerName: 'Ali',
      language: 'roman_ur',
      pin: '1234',
    );
    final owner =
        (await AuthService().login(shopName: 'Ali Kiryana', pin: '1234'))!;
    await CustomerService().addCustomer(name: 'Aslam', creditLimitPaisa: 0);
    await SaleService().saveSale(
      shopId: shop.shopId,
      userId: owner.userId,
      customerName: 'Aslam',
      items: const [
        SaleItemInput(
            name: 'Sugar', quantity: 2, unit: 'kg', unitPricePaisa: 13000)
      ],
      payments: const {'cash': 6000, 'udhaar': 20000},
    );
    await StaffService()
        .add(by: owner, name: 'Bilal', role: 'staff', pin: '5555');
  });

  testWidgets('Step 13: ASK ASKS answers from the records', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      // On a busy PC the database may still be working. The app has ONE
      // connection that answers in order: send "SELECT 1" and keep pumping
      // (so open transactions can go on) until it comes back; then every
      // query sent before it is done. Three rounds, for screens that load
      // again after a save.
      for (var round = 0; round < 3; round++) {
        var done = false;
        await tester.runAsync(() async {
          DbHelper.instance.database
              .then((db) => db.rawQuery('SELECT 1'))
              .catchError((_) => const <Map<String, Object?>>[])
              .whenComplete(() => done = true);
        });
        for (var i = 0; i < 250 && !done; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> reveal(Finder f) async {
      if (f.evaluate().isEmpty) {
        await tester.dragUntilVisible(
            f, find.byType(ListView).last, const Offset(0, -150));
        await tester.pump();
      }
    }

    Future<void> tap(Finder f) async {
      await reveal(f);
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await settle();
    }

    Future<void> type(String label, String text) async {
      final f = find.widgetWithText(TextField, label);
      await reveal(f);
      await tester.ensureVisible(f);
      await tester.enterText(f, text);
      await tester.pump();
    }

    Future<VoidCallback?> pressed(String label) async {
      await reveal(find.text(label));
      final b = find.ancestor(
          of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());
      return tester.widget<ButtonStyleButton>(b.first).onPressed;
    }

    Future<void> seen(String text) async {
      await reveal(find.textContaining(text));
      expect(find.textContaining(text), findsWidgets, reason: text);
    }

    Future<void> login(String pin) async {
      await type('Shop Name', 'Ali Kiryana');
      await type('PIN', pin);
      await tap(find.text('Login'));
    }

    Future<void> logout() async {
      await tap(find.byTooltip('Logout'));
      expect(find.text('Login'), findsOneWidget);
    }

    Future<void> back() async {
      await tester.pageBack();
      await settle();
    }

    Future<void> ask(String question) async {
      await tester.enterText(
          find.widgetWithText(TextField, 'Apna sawal likhein'), question);
      await tester.pump();
      await tap(find.byTooltip('Ask'));
    }

    await tester.pumpWidget(const AsksApp());
    await settle();
    await login('1234');
    // Ask is a Dashboard tile; today's figures still fit the screen.
    expect(await pressed('Ask'), isNotNull);
    expect(await pressed('DAY SUMMARY'), isNotNull);
    expect(find.text('TODAY'), findsOneWidget);

    await tap(find.text('Ask'));
    expect(find.text('ASK ASKS'), findsOneWidget);
    // The paper's three examples, with a real Khata name.
    expect(find.text('Aaj kitni sale hui?'), findsOneWidget);
    expect(find.text('Aslam ka kitna Udhaar hai?'), findsOneWidget);
    expect(find.text('Is mahine ka kharcha kitna hai?'), findsOneWidget);

    await tap(find.text('Aaj kitni sale hui?'));
    await seen(
        'Aaj 260 rupay ki sale hui, 1 sale. Cash 60 rupay, Udhaar 200 rupay.');

    // Smarter Ask: next-question chips, a follow-up, help, speak controls.
    expect(find.text('Aaj ka munafa?'), findsOneWidget);
    expect(find.byTooltip('Say again'), findsWidgets);
    expect(find.byTooltip('Ask from a photo'), findsOneWidget);
    expect(find.byTooltip('Hands-free off'), findsOneWidget);
    await tap(find.byTooltip('Answers spoken'));
    expect(find.byTooltip('Answers muted'), findsOneWidget);
    await tap(find.byTooltip('Answers muted'));
    await ask('aur kal?');
    await seen('Kal koi sale nahi hui.');
    await tap(find.byTooltip('What can I ask?'));
    await seen('Aap ye pooch sakte hain');

    await ask('aslam ka udhaar kitna hai');
    await seen('Aslam ka 200 rupay Udhaar hai.');
    await ask('kya haal hai');
    await seen('Main ye sawal nahi samjha.');

    await back();
    await logout();

    // Staff Bilal: sales yes, Udhaar no.
    await login('5555');
    await tap(find.text('Ask'));
    await ask('Aaj kitni sale hui?');
    await seen('Aaj 260 rupay ki sale hui');
    await ask('Aslam ka kitna Udhaar hai?');
    await seen('Ye maloomat aap ke liye band hai. Owner se poochein.');
  });
}
