// Paper Step 12 through the real screens (360 x 780, desktop SQLite):
// (Staff and Audit Trail are in the Dashboard's Owner menu.)
// Owner adds Staff "Bilal" with his own PIN -> Logout -> Bilal sees only
// the Sales buttons -> Owner gives Khata -> Audit Trail shows it -> Owner
// reverses a sale with the Owner PIN -> Bilal sees Khata, no Reverse.
//   flutter test test/step_12_ui_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/services/customer_service.dart';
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
  late String saleId;

  setUpAll(() async {
    await _loadRoboto();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Own folder: test files run in parallel and must not share asks.db.
    await databaseFactory.setDatabasesPath(
        Directory.systemTemp.createTempSync('asks_step12ui_').path);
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
    saleId = await SaleService().saveSale(
      shopId: shop.shopId,
      userId: owner.userId,
      customerName: 'Aslam',
      items: const [
        SaleItemInput(
            name: 'Sugar', quantity: 2, unit: 'kg', unitPricePaisa: 13000)
      ],
      payments: const {'udhaar': 26000},
    );
  });

  testWidgets('Step 12: staff, permissions, Audit Trail, reversal',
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

    Future<void> login(String pin) async {
      await type('Shop Name', 'Ali Kiryana');
      await type('PIN', pin);
      await tap(find.text('Login'));
    }

    Future<void> logout() async {
      await tap(find.byTooltip('Logout'));
      expect(find.text('Login'), findsOneWidget);
    }

    Future<void> ownerMenu(String item) async {
      await tap(find.byTooltip('Owner menu'));
      await tap(find.text(item).last);
    }

    Future<void> back() async {
      await tester.pageBack();
      await settle();
    }

    // Snackbars queue and can cover the bottom buttons.
    Future<void> noSnack() async {
      for (var i = 0;
          i < 30 && find.byType(SnackBar).evaluate().isNotEmpty;
          i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byType(SnackBar), findsNothing);
    }

    await tester.pumpWidget(const AsksApp());
    await settle();
    await login('1234');
    // Header: greeting + name, and the role pill.
    expect(
        tester.widget<Text>(find.byKey(const Key('headerUser'))).data, 'Ali');
    expect(
        tester.widget<Text>(find.byKey(const Key('headerRole'))).data, 'Owner');
    for (final b in [
      'Add Sale',
      'Khata',
      'Payment',
      'Inventory',
      'Suppliers',
      'Reports',
      'Speak',
      'Photo',
      'DAY SUMMARY'
    ]) {
      expect(await pressed(b), isNotNull, reason: b);
    }
    expect(find.byTooltip('Owner menu'), findsOneWidget);

    // Owner adds Staff Bilal, PIN 5555 (Staff starts with Sales only).
    await ownerMenu('Staff');
    await tap(find.text('Add Person'));
    await type('Name', 'Bilal');
    await type('PIN (4 digits)', '5555');
    final salesTick = tester.widget<CheckboxListTile>(find.ancestor(
        of: find.text('Sales (Add Sale, Speak, Photo)'),
        matching: find.byType(CheckboxListTile)));
    expect(salesTick.value, isTrue);
    await tap(find.text('Add'));
    await seen('Bilal');
    await back();
    await logout();

    // Bilal: only Add Sale, Speak, Photo.
    await login('5555');
    expect(
        tester.widget<Text>(find.byKey(const Key('headerUser'))).data, 'Bilal');
    expect(
        tester.widget<Text>(find.byKey(const Key('headerRole'))).data, 'Staff');
    for (final b in ['Add Sale', 'Speak', 'Photo']) {
      expect(await pressed(b), isNotNull, reason: b);
    }
    for (final b in [
      'Khata',
      'Payment',
      'Inventory',
      'Suppliers',
      'Reports',
      'DAY SUMMARY'
    ]) {
      expect(find.text(b), findsNothing, reason: b);
    }
    expect(find.byTooltip('Owner menu'), findsNothing);
    await logout();

    // Owner gives Bilal Khata.
    await login('1234');
    await ownerMenu('Staff');
    await tap(find.text('Bilal'));
    await tap(find.text('Khata (customers)'));
    await tap(find.text('Save'));
    await back();

    // Audit Trail shows both changes, newest first.
    await ownerMenu('Audit Trail');
    await seen('Bilal: allowed Khata');
    await seen('Added Bilal as Staff: Sales');
    await back();

    // Owner reverses Aslam's Udhaar sale with the Owner PIN.
    await tap(find.text('Khata'));
    await tap(find.text('Aslam'));
    await seen('Rs. 260');
    await tap(find.text('History'));
    await tap(find.byTooltip('Reverse'));
    await type('Reason', 'Wrong customer');
    await type('Owner PIN', '1234');
    await tap(find.text('REVERSE'));
    await seen('REVERSED');
    expect(find.byTooltip('Reverse'), findsNothing);
    final t = await one(
        "SELECT status FROM \"transaction\" WHERE transaction_id = '$saleId'");
    expect(t['status'], 'reversed');
    final c = await one(
        "SELECT current_balance b FROM customer WHERE name = 'Aslam'");
    expect(c['b'], 0);
    await back();
    await back();
    await back();
    await noSnack();
    await ownerMenu('Audit Trail');
    await seen('Wrong customer | Sale Rs. 260 (Aslam)');
    await back();
    await logout();

    // Bilal now has Khata; he cannot reverse or take payments.
    await login('5555');
    expect(await pressed('Khata'), isNotNull);
    await tap(find.text('Khata'));
    await tap(find.text('Aslam'));
    await tap(find.text('History'));
    expect(find.byTooltip('Reverse'), findsNothing);
    await back();
    expect(find.byTooltip('Change limit'), findsNothing);
    expect(await pressed('New Sale'), isNotNull);
    expect(await pressed('Record Payment'), isNull);
  });
}
