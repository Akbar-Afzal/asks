// Drives the real app screens like a shopkeeper would, on a small phone-sized
// screen (360 x 780), using desktop SQLite instead of the phone's sqflite.
// Any exception or layout overflow fails the test.
//   flutter test test/app_ui_flow_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/main.dart';

/// Real Android font from the Flutter SDK, so text widths (and overflows)
/// match a phone instead of the test font where every letter is a square.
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
    await databaseFactory
        .setDatabasesPath(Directory.systemTemp.createTempSync('asks_ui_').path);
    await databaseFactory
        .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
  });

  testWidgets('Steps 1-6: full shopkeeper flow through the screens',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // Lets real database work finish, then draws the result.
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
      // Let page transitions (300 ms) fully finish.
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> show(Finder f) async {
      await tester.scrollUntilVisible(f, 150,
          scrollable: find.byType(Scrollable).last);
      await tester.pump();
    }

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await settle();
    }

    Future<void> type(String label, String text, {int at = 0}) async {
      final f = find.widgetWithText(TextField, label).at(at);
      if (find.widgetWithText(TextField, label).evaluate().length <= at) {
        await show(f);
      }
      await tester.ensureVisible(f);
      await tester.enterText(f, text);
      await tester.pump();
    }

    Future<void> back() async {
      await tester.pageBack();
      await settle();
    }

    // ---- Step 3: Screen 1, shop setup ----
    await tester.pumpWidget(const AsksApp());
    await settle();
    expect(find.text('Register'), findsOneWidget);
    await type('Shop Name', 'Ali Kiryana');
    await type('Owner Name', 'Ali');
    await tap(find.text('Roman Urdu'));
    await type('Set 4-digit PIN', '1234');
    await type('Confirm PIN', '1234');
    await tap(find.text('Register'));

    // ---- Login ----
    expect(find.text('Login'), findsOneWidget);
    await type('Shop Name', 'ali kiryana');
    await type('PIN', '0000');
    await tap(find.text('Login'));
    expect(find.text('TODAY'), findsNothing,
        reason: 'wrong PIN must not log in');
    await type('PIN', '1234');
    await tap(find.text('Login'));

    // ---- Screen 2: Dashboard ----
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('Rs. 0'), findsWidgets);

    // ---- Screen 3: New Sale, Rs. 1,000 = 400 cash + 300 Easypaisa + 300 Udhaar
    await tap(find.text('Add Sale'));
    await type('Customer', 'Aslam');
    await type('Item', 'Sugar');
    await type('Qty', '3');
    await type('Price each', '130');
    await tap(find.text('Add item'));
    final second = find.byType(Card).last;
    for (final (label, text) in [
      ('Item', 'Oil'),
      ('Qty', '1'),
      ('Price each', '610')
    ]) {
      final f = find.descendant(
          of: second, matching: find.widgetWithText(TextField, label));
      await tester.ensureVisible(f);
      await tester.enterText(f, text);
      await tester.pump();
    }
    await type('Cash', '400');
    await type('Easypaisa', '300');
    await type('Udhaar', '300');
    await show(find.text('Remaining: Rs. 0'));
    await tap(find.text('Save Sale'));
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('Rs. 1,000'), findsOneWidget);

    // ---- Step 4: Screens 5 and 6, Khata ----
    await tap(find.text('Khata'));
    expect(find.text('Aslam'), findsOneWidget);
    // Total Udhaar card + Aslam's card.
    expect(find.text('Total Udhaar'), findsOneWidget);
    expect(find.text('Rs. 300'), findsNWidgets(2));
    await tap(find.text('Aslam'));
    expect(find.text('ASLAM'), findsOneWidget);

    // ---- Step 4: New Sale from Customer Detail (name filled, read-only) ----
    await tap(find.text('New Sale'));
    final customerField =
        tester.widget<TextField>(find.widgetWithText(TextField, 'Customer'));
    expect(customerField.controller!.text, 'Aslam');
    expect(customerField.readOnly, isTrue);
    await type('Item', 'Sugar');
    await type('Qty', '1');
    await type('Price each', '100');
    await type('Easypaisa', '100');
    await tap(find.text('Save Sale'));
    expect(find.text('ASLAM'), findsOneWidget,
        reason: 'must come back to the customer');
    expect(find.text('Sale saved'), findsOneWidget);

    // ---- Step 6: Record Payment from Customer Detail ----
    await tap(find.text('Record Payment'));
    await type('Amount received (Rs.)', '500');
    await tap(find.text('Save Payment'));
    expect(find.text('Balance is only Rs. 300.'), findsOneWidget);
    await type('Amount received (Rs.)', '200');
    await tap(find.text('Save Payment'));
    expect(find.text('ASLAM'), findsOneWidget);
    expect(find.text('Rs. 100'), findsOneWidget);
    await back(); // Khata
    await back(); // Dashboard

    // ---- Step 5A: Screen 7, Inventory ----
    await tap(find.text('Inventory'));
    for (final t in ['Stock', 'Low Stock', 'Damaged / Expired', 'Products']) {
      await tap(find.text(t));
    }
    expect(find.text('Sugar'), findsOneWidget);
    await tap(find.text('+ Add Product'));
    await back();
    await back();

    // ---- Step 5B: Screen 8, Suppliers ----
    await tap(find.text('Suppliers'));
    for (final t in ['Purchases', 'Payments', 'Payables']) {
      await tap(find.text(t));
    }
    await back();

    // ---- Step 6: Screen 9, Payments ----
    await tap(find.text('Payment'));
    expect(find.text('Payments'), findsOneWidget);
    expect(find.text('Rs. 600'), findsOneWidget); // cash 400 sale + 200 payment
    expect(find.text('Udhaar recovered'), findsOneWidget);

    // Expenses
    await tap(find.text('Expenses'));
    expect(find.text('No expenses this month.'), findsOneWidget);
    await tap(find.text('+ Add Expense'));
    await tap(find.text('Save Expense'));
    expect(
        find.text('Please choose what the expense was for.'), findsOneWidget);
    await tap(find.text('Rent'));
    await type('Amount (Rs.)', '150');
    await type('Note (optional)', 'October');
    await tap(find.text('Save Expense'));
    expect(find.text('- Rs. 150'), findsOneWidget);
    expect(find.text('October'), findsOneWidget);
    expect(find.text('Where the money went'), findsOneWidget);
    await back();

    // Payment History: this week's payments, filter by method.
    await tap(find.text('History'));
    expect(find.text('Payment History'), findsOneWidget);
    expect(find.textContaining('Udhaar payment'), findsWidgets);
    await tap(find.widgetWithText(ChoiceChip, 'Easypaisa'));
    // 300 on the sale + 100 Udhaar paid back by Easypaisa.
    expect(find.text('Received (7 days)'), findsOneWidget);
    expect(find.text('Rs. 400'), findsWidgets);
    expect(find.widgetWithText(Pill, 'Cash'), findsNothing);
    await tap(find.widgetWithText(ChoiceChip, 'JazzCash'));
    expect(find.text('No payments found.'), findsOneWidget);
    await back();

    // Cash Book: opening 500 + in 600 - out 150 = 950
    await tap(find.text('Cash Book'));
    expect(find.text('Not entered'), findsOneWidget);
    await tap(find.byIcon(Icons.edit));
    await tester.enterText(find.byType(TextField).last, '500');
    await tap(find.text('Save'));
    expect(find.text('Rs. 500'), findsOneWidget);
    // Back to the top, where the expected cash card is.
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 400));
    await settle();
    expect(find.text('Rs. 950'), findsOneWidget);
    await back();

    // Record Payment from Payments: pick the customer from the list
    await tap(find.text('Record Payment'));
    await tap(find.byType(DropdownButtonFormField<String>));
    await tap(find.text('Aslam  (Rs. 100)').last);
    await type('Amount received (Rs.)', '100');
    await tap(find.text('Bank'));
    await tap(find.text('Save Payment'));
    expect(find.text('Payments'), findsOneWidget);
    expect(find.text('Rs. 300'), findsWidgets); // recovered 200 + 100
    await back();

    // ---- Dukaan Band is on since Step 10 (tested in step_10_ui_test) ----
    await show(find.text('DAY SUMMARY'));
    final band = tester.widget<ElevatedButton>(find.ancestor(
        of: find.text('DAY SUMMARY'), matching: find.byType(ElevatedButton)));
    expect(band.onPressed, isNotNull);
  });
}
