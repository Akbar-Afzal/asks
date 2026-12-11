// ASKS — Limit colours + payment reminders.
// flutter test test/reminder_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/customers/models/customer_model.dart';
import 'package:asks/features/customers/services/customer_service.dart';
import 'package:asks/features/customers/services/reminder_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('risk colour', () {
    RiskLevel r(int balance, int limit) =>
        riskLevelFor(balancePaisa: balance, creditLimitPaisa: limit);

    test('below half green, near limit yellow, AT or above limit red', () {
      expect(r(9900, 20000), RiskLevel.low);
      expect(r(10000, 20000), RiskLevel.medium);
      expect(r(19900, 20000), RiskLevel.medium);
      expect(r(20000, 20000), RiskLevel.high, reason: '200 of 200 = red');
      expect(r(20100, 20000), RiskLevel.high);
      expect(r(500, 0), RiskLevel.noLimit);
    });
  });

  group('reminder text', () {
    test('message has name, shop and amount', () {
      final m = ReminderService.message(
          customerName: 'Aslam', shopName: 'Ali Kiryana', balancePaisa: 150000);
      expect(m, contains('Aslam'));
      expect(m, contains('Ali Kiryana'));
      expect(m, contains('Rs. 1,500'));
      expect(
          ReminderService.message(
              customerName: 'Aslam',
              shopName: 'Ali',
              balancePaisa: 100,
              language: 'roman_ur'),
          contains('baqaya'));
    });

    test('WhatsApp phone number', () {
      expect(
          ReminderService.internationalPhone('0300-1234567'), '923001234567');
      expect(ReminderService.internationalPhone('+92 300 1234567'),
          '923001234567');
      expect(ReminderService.internationalPhone('0092300'), '92300');
    });
  });

  group('auto reminders', () {
    final reminders = ReminderService();
    late String aslam;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_reminder_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      await AuthService().registerShop(
          shopName: 'Ali Kiryana',
          ownerName: 'Ali',
          language: 'en',
          pin: '1234');
      final customers = CustomerService();
      aslam = await customers.addCustomer(
          name: 'Aslam', phone: '03001234567', creditLimitPaisa: 20000);
      await customers.addCustomer(name: 'No Phone', creditLimitPaisa: 20000);
      final db = await DbHelper.instance.database;
      await db.rawUpdate('UPDATE customer SET current_balance = 5000');
    });

    test('off by default: nothing sent', () async {
      final sent = <String>[];
      expect(
          (await reminders.runAutoReminders(
                  notify: false, send: (p, t) async => sent.add(p)))
              .sent
              .length,
          0);
      expect(sent, isEmpty);
    });

    test('due customer gets one SMS, then not again until due', () async {
      await reminders.setAutoReminder(aslam, 7);
      final sent = <String>[];
      Future<void> fake(String p, String t) async => sent.add('$p|$t');

      expect(
          (await reminders.runAutoReminders(notify: false, send: fake))
              .sent
              .length,
          1);
      expect(sent.single, startsWith('03001234567|'));
      expect(sent.single, contains('Rs. 50'));
      final c = await CustomerService().getCustomer(aslam);
      expect(c.autoReminderDays, 7);
      expect(c.lastReminderAt, isNotNull);

      expect(
          (await reminders.runAutoReminders(notify: false, send: fake))
              .sent
              .length,
          0,
          reason: 'sent just now');

      final db = await DbHelper.instance.database;
      await db.rawUpdate(
          "UPDATE customer SET last_reminder_at = datetime('now', '-7 days') "
          'WHERE customer_id = ?',
          [aslam]);
      expect(
          (await reminders.runAutoReminders(notify: false, send: fake))
              .sent
              .length,
          1);
    });

    test('no SMS permission: nothing sent, customer listed as waiting',
        () async {
      final db = await DbHelper.instance.database;
      await db.rawUpdate('UPDATE customer SET last_reminder_at = NULL');
      // No send function and no SMS plugin in tests = no permission.
      final r = await reminders.runAutoReminders();
      expect(r.sent, isEmpty);
      expect(r.waiting.map((c) => c.name), ['Aslam']);
      expect(
          (await CustomerService().getCustomer(aslam)).lastReminderAt, isNull);
    });

    test('nothing owed: no reminder', () async {
      final db = await DbHelper.instance.database;
      await db.rawUpdate(
          "UPDATE customer SET current_balance = 0, last_reminder_at = NULL");
      expect(
          (await reminders.runAutoReminders(
                  notify: false, send: (p, t) async {}))
              .sent
              .length,
          0);
    });

    test('a failed SMS is tried again next time', () async {
      final db = await DbHelper.instance.database;
      await db.rawUpdate('UPDATE customer SET current_balance = 5000');
      expect(
          (await reminders.runAutoReminders(
                  notify: false,
                  send: (p, t) async => throw Exception('no signal')))
              .sent
              .length,
          0);
      expect(
          (await CustomerService().getCustomer(aslam)).lastReminderAt, isNull);
    });
  });
}
