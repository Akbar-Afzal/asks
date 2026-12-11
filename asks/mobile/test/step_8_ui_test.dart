// Paper Step 8 through the real screens (360 x 780, desktop SQLite):
// Speak / Photo -> NEXT -> AI Verification (Screen 4) -> CONFIRM saves,
// REJECT saves nothing, CONFIRM stays off while something is missing.
// The PC has no microphone or speech engine, so the text is typed into
// "What I heard" / "What I read" and the buttons are tapped.
//   flutter test test/step_8_ui_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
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
        Directory.systemTemp.createTempSync('asks_step8_').path);
    await databaseFactory
        .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
    await AuthService().registerShop(
      shopName: 'Ali Kiryana',
      ownerName: 'Ali',
      language: 'roman_ur',
      pin: '1234',
    );
    await InventoryService().addProduct(
        name: 'Sugar', unit: 'kg', pricePaisa: 13000, openingStock: 20);
    await CustomerService()
        .addCustomer(name: 'Aslam', creditLimitPaisa: 200000);
  });

  testWidgets('Step 8: Confirm / Edit / Reject before saving', (tester) async {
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

    Future<void> tap(Finder f) async {
      if (f.evaluate().isEmpty) {
        await tester.dragUntilVisible(
            f, find.byType(ListView).last, const Offset(0, -150));
        await tester.pump();
      }
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await settle();
    }

    Future<void> type(String label, String text) async {
      final f = find.widgetWithText(TextField, label);
      await tester.ensureVisible(f);
      await tester.enterText(f, text);
      await tester.pump();
    }

    ElevatedButton button(String label) => tester.widget<ElevatedButton>(find
        .ancestor(of: find.text(label), matching: find.byType(ElevatedButton)));

    Future<Map<String, Object?>> query(String sql) async {
      final db = await tester.runAsync(() => DbHelper.instance.database);
      final rows = await tester.runAsync(() => db!.rawQuery(sql));
      return rows!.first;
    }

    Future<int> count(String table) async =>
        (await query('SELECT COUNT(*) AS n FROM "$table"'))['n'] as int;

    await tester.pumpWidget(const AsksApp());
    await settle();
    await type('Shop Name', 'Ali Kiryana');
    await type('PIN', '1234');
    await tap(find.text('Login'));
    expect(find.text('TODAY'), findsOneWidget);

    // ---- Paper Screen 4: "I understood ... Is this correct?" ----
    await tap(find.text('Speak'));
    await type('What I heard', 'Aslam ko teen kilo cheeni udhaar di');
    await settle();
    await tap(find.text('NEXT'));
    expect(find.text('AI Verification'), findsOneWidget);
    expect(find.text('I understood:'), findsOneWidget);
    expect(find.text('Aslam'), findsOneWidget);
    // The card: quantity, rate per kg and the total.
    expect(find.text('3 kg'), findsOneWidget);
    expect(find.text('Rs. 130 / kg'), findsOneWidget);
    expect(find.text('Rs. 390'), findsOneWidget);
    expect(find.text('Udhaar'), findsOneWidget);
    expect(find.text('Is this correct?'), findsOneWidget);
    expect(button('CONFIRM').onPressed, isNotNull);
    expect(button('EDIT').onPressed, isNotNull);
    expect(button('REJECT').onPressed, isNotNull);
    expect(await count('transaction'), 0, reason: 'nothing saved yet');

    // ---- REJECT: nothing saved, back on Speak, ready to try again ----
    await tap(find.text('REJECT'));
    expect(find.text('Speak'), findsOneWidget);
    expect(find.textContaining('Rejected: nothing was saved'), findsOneWidget);
    expect(find.text('I understood:'), findsNothing);
    expect(await count('transaction'), 0);

    // ---- CONFIRM: saved like a typed sale (stock, Udhaar, items) ----
    await type('What I heard', 'Aslam ko teen kilo cheeni udhaar di');
    await settle();
    await tap(find.text('NEXT'));
    await tap(find.text('CONFIRM'));
    expect(find.text('TODAY'), findsOneWidget, reason: 'back on Dashboard');
    expect(find.text('Saved'), findsOneWidget);
    expect(await count('transaction'), 1);
    expect(await count('transaction_item'), 1);
    expect(
        (await query(
                "SELECT current_balance FROM customer WHERE name = 'Aslam'"))[
            'current_balance'],
        39000);
    expect(
        (await query(
                "SELECT stock_quantity FROM product WHERE name = 'Sugar'"))[
            'stock_quantity'],
        17);
    expect((await query('SELECT method, amount FROM payment')),
        {'method': 'udhaar', 'amount': 39000});

    // ---- Missing items: CONFIRM off, the reason shown, EDIT on ----
    await tap(find.text('Speak'));
    await type('What I heard', 'Aslam ko paanch sau ka udhaar likh do');
    await settle();
    await tap(find.text('NEXT'));
    expect(button('CONFIRM').onPressed, isNull);
    expect(find.textContaining('No item was said'), findsWidgets);
    expect(button('EDIT').onPressed, isNotNull);
    await tap(find.text('EDIT'));
    expect(find.text('New Sale'), findsOneWidget);
    await tester.pageBack();
    await settle();
    expect(find.text('AI Verification'), findsOneWidget,
        reason: 'back from the form without saving');
    await tap(find.text('REJECT'));
    await tester.pageBack();
    await settle();
    expect(await count('transaction'), 1);

    // ---- Payment above the balance: the service's rule is shown ----
    await tap(find.text('Speak'));
    await type('What I heard', 'Aslam ne 500 rupay diye');
    await settle();
    await tap(find.text('NEXT'));
    await tap(find.text('CONFIRM'));
    expect(find.text('Balance is only Rs. 390.'), findsOneWidget);
    expect(find.text('AI Verification'), findsOneWidget);
    await tap(find.text('REJECT'));

    // ---- Payment confirmed ----
    await type('What I heard', 'Aslam ne 200 rupay diye');
    await settle();
    await tap(find.text('NEXT'));
    await tap(find.text('CONFIRM'));
    expect(find.text('TODAY'), findsOneWidget);
    expect(
        (await query(
                "SELECT current_balance FROM customer WHERE name = 'Aslam'"))[
            'current_balance'],
        19000);

    // ---- Photo -> expense confirmed (paper Req. 3: asks for confirmation) ----
    await tap(find.text('Photo'));
    await type('What I read', 'Bijli ka bill Rs. 2,000');
    await settle();
    await tap(find.text('NEXT'));
    expect(find.text('Electricity'), findsOneWidget);
    await tap(find.text('CONFIRM'));
    expect(find.text('TODAY'), findsOneWidget);
    expect((await query('SELECT category, amount FROM expense')),
        {'category': 'electricity', 'amount': 200000});
  });
}
