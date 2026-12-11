// Paper Step 10 through the real screens (360 x 780, desktop SQLite):
// say "Dukaan Band" -> Screen 11 summary -> actual cash -> shortage ->
// VIEW FULL DAY -> CONFIRM & CLOSE -> day locked (Add Sale refused) ->
// Reports (Req. 17) -> Formal Financial View (Screen 10) -> Owner reopen.
//   flutter test test/step_10_ui_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/auth/services/auth_service.dart';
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
        Directory.systemTemp.createTempSync('asks_step10ui_').path);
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
  });

  testWidgets('Step 10: Dukaan Band, Reports, Formal Financial View',
      (tester) async {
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
    expect(await pressed('DAY SUMMARY'), isNotNull);
    expect(await pressed('Reports'), isNotNull);

    // A cash sale of Rs. 390.
    await tap(find.text('Add Sale'));
    await type('Item', 'Sugar');
    await type('Qty', '3');
    await type('Price each', '130');
    await type('Cash', '390');
    await tap(find.text('Save Sale'));
    expect(find.text('TODAY'), findsOneWidget);

    // ---- Say "Dukaan Band" (Req. 20) -> Screen 11 ----
    await tap(find.text('Speak'));
    await type('What I heard', 'Dukaan band karo');
    await settle();
    expect(find.text('Day Summary'), findsOneWidget);
    await tap(find.text('NEXT'));
    expect(find.textContaining('Date: Today'), findsOneWidget);
    expect(find.text('Rs. 390'), findsWidgets); // Sales tile, cash received
    await seen('Not entered (Rs. 0)');
    // Not counted yet: the button asks for the count instead of closing.
    await tap(find.text('CONFIRM & CLOSE'));
    expect(find.text('Close the day?'), findsNothing);
    await seen('Count the cash in the drawer and enter it first.');

    await type('Actual cash (counted in the drawer)', '350');
    await settle();
    await seen('Shortage Rs. 40');
    await seen('Stock value');

    await tap(find.text('VIEW FULL DAY'));
    expect(find.text('Full Day'), findsOneWidget);
    // Opens on Summary (the day in simple words); entries are one tab on.
    expect(find.text('In simple words'), findsOneWidget);
    await tap(find.text('Entries'));
    expect(find.text('Sale'), findsOneWidget);
    await tester.pageBack();
    await settle();

    await tap(find.text('CONFIRM & CLOSE'));
    expect(find.text('Close the day?'), findsOneWidget);
    await tap(find.text('CLOSE DAY'));
    expect(find.text('TODAY'), findsOneWidget, reason: 'back on Dashboard');
    expect(find.text('Day Summary: today is closed'), findsOneWidget);
    expect(find.text('Day closed'), findsOneWidget, reason: 'not "Saved"');
    expect(find.text('Cash Shortage Rs. 40'), findsOneWidget);
    expect(
        (await one('SELECT actual_cash, difference, confirmed FROM closing')),
        {'actual_cash': 35000, 'difference': -4000, 'confirmed': 1});

    // ---- Locked: Add Sale is refused ----
    await tap(find.text('Add Sale'));
    expect(find.text('New Sale'), findsNothing);
    // Back to the top of the Dashboard, where the closed banner is.
    await tester.drag(find.byType(ListView).first, const Offset(0, 1500));
    await settle();
    expect(find.textContaining('today is closed'), findsWidgets);
    // Snackbars away (they queue; each 4 s timer starts after it slid in).
    for (var i = 0;
        i < 30 && find.byType(SnackBar).evaluate().isNotEmpty;
        i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await settle();
    expect(find.byType(SnackBar), findsNothing);

    // ---- Reports (Req. 17) ----
    await tap(find.text('Reports'));
    expect(find.text('Total sales (1)'), findsOneWidget);
    await seen('Last Day Summary closings');
    await seen('Shortage Rs. 40');
    await seen('Profit summary');

    // ---- Formal Financial View (Screen 10, Owner) ----
    // The view switch replaces Reports with the Financial view.
    await tap(find.text('Financial view'));
    expect(find.text('Formal Financial View'), findsOneWidget);
    expect(find.text('Ali Kiryana'), findsOneWidget);
    await seen('Trial balance: balanced');
    await seen('Balance sheet: balanced');
    await tap(find.widgetWithText(Tab, 'Journal'));
    await seen('Opening balances brought forward');
    await tap(find.widgetWithText(Tab, 'Trial balance'));
    await seen('Sales revenue');
    await tap(find.widgetWithText(Tab, 'Statements'));
    await seen('Net profit');
    await seen('Cash flow statement');
    await seen('not automatically accepted by any bank');
    expect(await pressed('Export PDF'), isNotNull);
    expect(await pressed('Export CSV'), isNotNull);
    // ...and back to the Simple view.
    await tap(find.text('Simple view'));
    expect(find.text('Reports'), findsOneWidget);
    await tester.pageBack();
    await settle();

    // ---- Owner reopens the day ----
    await tap(find.text('DAY SUMMARY'));
    expect(find.text('Today is closed'), findsOneWidget);
    await tap(find.text('Reopen day (Owner PIN)'));
    await tester.enterText(find.widgetWithText(TextField, 'Owner PIN'), '0000');
    await tap(find.text('REOPEN'));
    expect(find.textContaining('2 tries left'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Owner PIN'), '1234');
    await tap(find.text('REOPEN'));
    await reveal(find.text('CONFIRM & CLOSE'));
    expect(find.text('CONFIRM & CLOSE'), findsOneWidget,
        reason: 'open again, can be closed again');
    expect((await one('SELECT confirmed FROM closing'))['confirmed'], 0);
    expect(
        (await one(
                "SELECT COUNT(*) n FROM audit_log WHERE action = 'day_reopen'"))[
            'n'],
        1);
  });
}
