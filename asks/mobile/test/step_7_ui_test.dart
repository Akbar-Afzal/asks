// Paper Step 7 through the real screens (360 x 780, desktop SQLite):
// Dashboard Speak / Photo -> text -> "I understood" -> NEXT -> AI
// Verification (Step 8) -> EDIT -> filled form -> Save. The PC has no microphone, camera or speech engine, so the
// screens show their "not available" message and the text is typed into
// "What I heard" / "What I read", the same box STT and OCR fill on a phone.
//   flutter test test/step_7_ui_test.dart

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
        Directory.systemTemp.createTempSync('asks_step7_').path);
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

  testWidgets('Step 7: Speak and Photo fill the forms', (tester) async {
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

    Future<String> fieldText(String label) async {
      final f = find.widgetWithText(TextField, label);
      if (f.evaluate().isEmpty) {
        await tester.dragUntilVisible(
            f, find.byType(ListView).last, const Offset(0, -150));
        await tester.pump();
      }
      return tester.widget<TextField>(f).controller!.text;
    }

    await tester.pumpWidget(const AsksApp());
    await settle();
    await type('Shop Name', 'Ali Kiryana');
    await type('PIN', '1234');
    await tap(find.text('Login'));

    // ---- Dashboard: Speak and Photo on (DUKAAN BAND on since Step 10) ----
    expect(find.text('TODAY'), findsOneWidget);
    ElevatedButton button(String label) => tester.widget<ElevatedButton>(find
        .ancestor(of: find.text(label), matching: find.byType(ElevatedButton)));
    expect(button('Speak').onPressed, isNotNull);
    expect(button('Photo').onPressed, isNotNull);
    expect(button('DAY SUMMARY').onPressed, isNotNull);

    // ---- Speak: paper example -> New Sale filled -> Save ----
    await tap(find.text('Speak'));
    expect(find.textContaining('Voice is not available'), findsOneWidget);
    expect(button('NEXT').onPressed, isNull, reason: 'nothing understood yet');
    await type('What I heard', 'Aslam ko teen kilo cheeni udhaar di');
    await settle();
    expect(find.text('I understood:'), findsOneWidget);
    // The card: quantity, rate per kg and the total.
    expect(find.text('3 kg'), findsOneWidget);
    expect(find.text('Rs. 130 / kg'), findsOneWidget);
    expect(find.text('Udhaar'), findsWidgets);
    expect(find.textContaining('Maine samjha: Aslam ko sale.'), findsOneWidget);
    await tap(find.text('NEXT'));
    expect(find.text('AI Verification'), findsOneWidget);
    await tap(find.text('EDIT'));

    expect(find.text('New Sale'), findsOneWidget);
    expect(await fieldText('Customer'), 'Aslam');
    expect(await fieldText('Item'), 'Sugar');
    expect(await fieldText('Qty'), '3');
    expect(await fieldText('Price each'), '130');
    expect(await fieldText('Udhaar'), '390');
    await tester.dragUntilVisible(find.text('Remaining: Rs. 0'),
        find.byType(ListView).last, const Offset(0, -150));
    await tap(find.text('Save Sale'));

    expect(find.text('TODAY'), findsOneWidget, reason: 'back on Dashboard');
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Rs. 390'), findsWidgets); // Sales and Udhaar

    // ---- Photo: no camera on the PC -> type what a receipt says ----
    await tap(find.text('Photo'));
    expect(find.textContaining('Could not read the photo'), findsOneWidget);
    await type('What I read', 'Bijli ka bill Rs. 2,000');
    await settle();
    expect(find.text('Electricity'), findsOneWidget);
    await tap(find.text('NEXT'));
    await tap(find.text('EDIT'));
    expect(find.text('Add Expense'), findsOneWidget);
    expect(await fieldText('Amount (Rs.)'), '2000');
    await tap(find.text('Save Expense'));
    expect(find.text('TODAY'), findsOneWidget);

    // ---- Speak: Aslam pays back -> Record Payment filled ----
    await tap(find.text('Speak'));
    await type('What I heard', 'Aslam ne 200 rupay diye');
    await settle();
    expect(find.text('Udhaar payment received'), findsOneWidget);
    await tap(find.text('NEXT'));
    await tap(find.text('EDIT'));
    expect(find.text('Record Payment'), findsOneWidget);
    expect(await fieldText('Amount received (Rs.)'), '200');
    expect(find.text('Udhaar balance: Rs. 390'), findsOneWidget);
    await tap(find.text('Save Payment'));
    expect(find.text('TODAY'), findsOneWidget);

    // ---- Not understood: NEXT stays off ----
    await tap(find.text('Speak'));
    await type('What I heard', 'hello kya haal hai');
    await settle();
    expect(find.textContaining('samajh nahi aaya'), findsOneWidget);
    expect(button('NEXT').onPressed, isNull);

    // Database: Aslam owes 390 - 200 = 190.
    final db = await tester.runAsync(() => DbHelper.instance.database);
    final rows = await tester.runAsync(() => db!
        .rawQuery("SELECT current_balance FROM customer WHERE name = 'Aslam'"));
    expect(rows!.first['current_balance'], 19000);
  });
}
