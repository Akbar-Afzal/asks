// Paper Step 9 through the real screens (360 x 780, desktop SQLite):
// New Sale and AI Verification show the credit warning / block with its
// explanation; a blocked Udhaar is saved only after an Owner / Shopkeeper
// PIN override, which lands in AUDIT_LOG.
//   flutter test test/step_9_ui_test.dart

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
        Directory.systemTemp.createTempSync('asks_step9ui_').path);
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
    // Small limit so the paper example (Rs. 390) is a warning.
    await CustomerService().addCustomer(name: 'Aslam', creditLimitPaisa: 50000);
  });

  testWidgets('Step 9: credit warning, block and override', (tester) async {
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
      if (f.evaluate().isEmpty) {
        await tester.dragUntilVisible(
            f, find.byType(ListView).last, const Offset(0, -150));
        await tester.pump();
      }
      await tester.ensureVisible(f);
      await tester.enterText(f, text);
      await tester.pump();
    }

    Future<VoidCallback?> pressed(String label) async {
      if (find.text(label).evaluate().isEmpty) {
        await tester.dragUntilVisible(find.text(label),
            find.byType(ListView).last, const Offset(0, -150));
        await tester.pump();
      }
      final b = find.ancestor(
          of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());
      return tester.widget<ButtonStyleButton>(b.first).onPressed;
    }

    Future<Map<String, Object?>> one(String sql) async {
      final db = await tester.runAsync(() => DbHelper.instance.database);
      final rows = await tester.runAsync(() => db!.rawQuery(sql));
      return rows!.first;
    }

    await tester.pumpWidget(const AsksApp());
    await settle();
    await type('Shop Name', 'Ali Kiryana');
    await type('PIN', '1234');
    await tap(find.text('Login'));

    // ---- AI: Rs. 390 of a Rs. 500 limit -> warning, CONFIRM still on ----
    await tap(find.text('Speak'));
    await type('What I heard', 'Aslam ko teen kilo cheeni udhaar di');
    await settle();
    await tap(find.text('NEXT'));
    expect(find.textContaining('Warning: Aslam owes Rs. 0 + Rs. 390'),
        findsOneWidget);
    expect(find.textContaining('78% of the Rs. 500 limit'), findsOneWidget);
    expect(await pressed('CONFIRM'), isNotNull);
    expect(find.text('OVERRIDE (Owner PIN)'), findsNothing);
    await tap(find.text('CONFIRM'));
    expect(find.text('TODAY'), findsOneWidget);

    // ---- AI: 2 kg more = Rs. 650 -> blocked, CONFIRM off, OVERRIDE ----
    await tap(find.text('Speak'));
    await type('What I heard', 'Aslam ko do kilo cheeni udhaar di');
    await settle();
    await tap(find.text('NEXT'));
    expect(find.textContaining('Blocked: Aslam owes Rs. 390 + Rs. 260'),
        findsOneWidget);
    expect(
        find.textContaining('Rs. 150 over the Rs. 500 limit'), findsOneWidget);
    expect(await pressed('CONFIRM'), isNull);
    expect(await pressed('OVERRIDE (Owner PIN)'), isNotNull);
    await tap(find.text('OVERRIDE (Owner PIN)'));
    expect(find.text('Credit override'), findsOneWidget);
    await tap(find.text('Cancel'));
    expect(find.text('AI Verification'), findsOneWidget,
        reason: 'cancel saves nothing');
    await tap(find.text('REJECT'));
    await tester.pageBack();
    await settle();
    expect((await one('SELECT COUNT(*) n FROM "transaction"'))['n'], 1);

    // ---- New Sale: same block, Save off, Override & Save with PIN ----
    await tap(find.text('Add Sale'));
    await type('Customer', 'Aslam');
    await type('Item', 'Sugar');
    await type('Qty', '2');
    await type('Price each', '130');
    await type('Udhaar', '260');
    await settle();
    expect(
        find.textContaining('Rs. 150 over the Rs. 500 limit'), findsOneWidget);
    expect(await pressed('Save Sale'), isNull);
    await tap(find.text('Override & Save'));

    await tester.enterText(
        find.widgetWithText(TextField, 'Owner / Shopkeeper PIN'), '0000');
    await tap(find.text('OVERRIDE'));
    expect(find.textContaining('Wrong PIN'), findsOneWidget);
    expect(find.textContaining('2 tries left'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'Owner / Shopkeeper PIN'), '1234');
    await tester.enterText(
        find.widgetWithText(TextField, 'Reason (optional)'), 'Pays on Friday');
    await tap(find.text('OVERRIDE'));
    expect(find.text('TODAY'), findsOneWidget, reason: 'saved, on Dashboard');

    expect((await one("SELECT current_balance b FROM customer"))['b'], 65000);
    final audit = await one('SELECT action, reason FROM audit_log');
    expect(audit['action'], 'credit_override');
    expect(audit['reason'], startsWith('Pays on Friday | Blocked: Aslam'));

    // ---- Customer Detail: limit reached line ----
    await tap(find.text('Khata'));
    await tap(find.text('Aslam'));
    expect(find.textContaining('Limit reached: new Udhaar is blocked'),
        findsOneWidget);
  });
}
