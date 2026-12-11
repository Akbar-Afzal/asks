// ASKS — Settings screen on a small phone (360 x 780), Light and Dark.
// Any exception or layout overflow fails the test.
//   flutter test test/settings_ui_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/settings/app_settings.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/settings/screens/settings_screen.dart';
import 'package:asks/main.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(
        Directory.systemTemp.createTempSync('asks_settings_ui_').path);
    await databaseFactory.deleteDatabase(await DbHelper.path());
    await AuthService().registerShop(
        shopName: 'Ali Kiryana', ownerName: 'Ali', language: 'en', pin: '1234');
  });

  testWidgets('Settings: theme switch, text size, all sections fit',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final owner =
        (await tester.runAsync(() => AuthService().authorizeOwner('1234')))!;

    await tester.pumpWidget(const AsksApp());
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 400));

    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
        MaterialPageRoute<void>(builder: (_) => SettingsScreen(user: owner)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();

    expect(find.text('Appearance'), findsOneWidget);
    expect(AppColors.isDark, isFalse);

    await tester.tap(find.text('Dark'));
    await tester.pump();
    await tester.pump();
    expect(AppSettings.instance.themeMode, ThemeMode.dark);
    expect(AppColors.isDark, isTrue);

    await tester.tap(find.text('Extra large'));
    await tester.pump();
    await tester.pump();

    for (final section in [
      'Shop profile',
      'Change my PIN',
      'Back up now',
      'Restore from backup',
      'About',
    ]) {
      await tester.scrollUntilVisible(find.text(section), 200,
          scrollable: find.byType(Scrollable).last);
      expect(find.text(section), findsOneWidget);
    }

    await tester.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await tester.pump();
    await tester.tap(find.text('Normal'));
    await tester.pump();
    await tester.tap(find.text('Light'));
    await tester.pump();
    await tester.pump();
    expect(AppColors.isDark, isFalse);
  });
}
