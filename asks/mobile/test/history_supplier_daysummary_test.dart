// History tabs (yesterday, this / last month, last year, any month or
// year), supplier details (DB v7), Day Summary download rows, the
// "day summary" voice command and the app language.
//   flutter test test/history_supplier_daysummary_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/features/ai/nlu/commands.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/closing/services/day_export.dart';
import 'package:asks/features/insights/models/business_history.dart';
import 'package:asks/features/insights/services/business_history_service.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

void main() {
  group('history ranges', () {
    final today = DateTime(2026, 11, 6);

    test('yesterday against the day before', () {
      final r = HistoryRange.of(HistoryRangeKind.yesterday, today);
      expect(r.from, DateTime(2026, 11, 5));
      expect(r.to, DateTime(2026, 11, 5));
      expect(r.prevFrom, DateTime(2026, 11, 4));
      expect(r.days, 1);
      expect(r.monthly, isFalse);
    });

    test('this month against the same days of last month', () {
      final r = HistoryRange.of(HistoryRangeKind.thisMonth, today);
      expect(r.from, DateTime(2026, 11, 1));
      expect(r.to, today);
      expect(r.prevFrom, DateTime(2026, 10, 1));
      expect(r.prevTo, DateTime(2026, 10, 6));
    });

    test('this month on the 31st: all of a shorter last month', () {
      final r =
          HistoryRange.of(HistoryRangeKind.thisMonth, DateTime(2026, 3, 31));
      expect(r.prevFrom, DateTime(2026, 2, 1));
      expect(r.prevTo, DateTime(2026, 2, 28));
    });

    test('last month is the whole of October', () {
      final r = HistoryRange.of(HistoryRangeKind.lastMonth, today);
      expect(r.from, DateTime(2026, 10, 1));
      expect(r.to, DateTime(2026, 10, 31));
      expect(r.prevFrom, DateTime(2026, 9, 1));
      expect(r.prevTo, DateTime(2026, 9, 30));
      expect(r.label, 'Last month (Oct 2026)');
    });

    test('last month in January is December of last year', () {
      final r =
          HistoryRange.of(HistoryRangeKind.lastMonth, DateTime(2027, 1, 9));
      expect(r.from, DateTime(2026, 12, 1));
      expect(r.to, DateTime(2026, 12, 31));
    });

    test('last year: all of 2025 against 2024, month by month', () {
      final r = HistoryRange.of(HistoryRangeKind.lastYear, today);
      expect(r.from, DateTime(2025, 1, 1));
      expect(r.to, DateTime(2025, 12, 31));
      expect(r.prevFrom, DateTime(2024, 1, 1));
      expect(r.prevTo, DateTime(2024, 12, 31));
      expect(r.monthly, isTrue);
      expect(bucketize(const {}, r.from, r.to, true), hasLength(12));
    });

    test('a picked month and year; the running ones stop today', () {
      final m = HistoryRange.ofMonth(2025, 3, now: today);
      expect(m.from, DateTime(2025, 3, 1));
      expect(m.to, DateTime(2025, 3, 31));
      expect(m.label, 'Mar 2025');
      expect(m.previousLabel, 'Feb 2025');
      final now = HistoryRange.ofMonth(2026, 11, now: today);
      expect(now.to, today);
      final y = HistoryRange.ofYear(2024, now: today);
      expect(y.from, DateTime(2024, 1, 1));
      expect(y.to, DateTime(2024, 12, 31));
      expect(y.previousLabel, 'year 2023');
      expect(HistoryRange.ofYear(2026, now: today).to, today);
    });
  });

  test('"day summary" opens the same screen as Dukaan Band', () {
    for (final t in [
      'day summary',
      'Din ka khulasa',
      'دن کا خلاصہ',
      'dukaan band'
    ]) {
      expect(isDukaanBandCommand(t), isTrue, reason: t);
    }
    expect(isDukaanBandCommand('aaj ki summary sale'), isFalse);
  });

  test('app language: Urdu text, English fallback', () {
    AppLang.code = 'ur';
    expect('Settings'.tr, 'ترتیبات');
    expect('Some text with no Urdu yet'.tr, 'Some text with no Urdu yet');
    AppLang.code = 'en';
    expect('Settings'.tr, 'Settings');
  });

  group('with a shop', () {
    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_hsd_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      await AuthService().registerShop(
          shopName: 'Ali', ownerName: 'Ali', language: 'en', pin: '1234');
      Session.current =
          (await AuthService().login(shopName: 'Ali', pin: '1234'))!;
    });

    test('supplier details are saved, shown, edited and searched', () async {
      final sup = SupplierService();
      final id = await sup.addSupplier(
        name: 'ABC',
        phone: '03001234567',
        details: const SupplierDetails(
          company: 'ABC Wholesale Traders',
          contactPerson: ' Imran ',
          email: 'abc@gmail.com',
          address: 'Shop 4, Akbari Mandi, Lahore',
          supplies: 'sugar, flour',
          notes: '',
        ),
      );
      var s = await sup.getSupplier(id);
      expect(s.company, 'ABC Wholesale Traders');
      expect(s.contactPerson, 'Imran');
      expect(s.email, 'abc@gmail.com');
      expect(s.address, 'Shop 4, Akbari Mandi, Lahore');
      expect(s.details.notes, isNull);

      await sup.updateSupplier(
          supplierId: id,
          name: 'ABC',
          phone: '03001234567',
          details: const SupplierDetails(
              company: 'ABC Traders', email: 'orders@abc.pk'));
      s = await sup.getSupplier(id);
      expect(s.company, 'ABC Traders');
      expect(s.email, 'orders@abc.pk');
      expect(s.address, isNull);

      // Details left out (null) keep the saved details.
      await sup.updateSupplier(
          supplierId: id, name: 'ABC Co', phone: '03001234567');
      expect((await sup.getSupplier(id)).company, 'ABC Traders');

      expect((await sup.listSuppliers(search: 'traders')).single.id, id);
      expect((await sup.listSuppliers(search: '0300123')).single.id, id);

      await expectLater(
          sup.addSupplier(
              name: 'Bad', details: const SupplierDetails(email: 'not-email')),
          throwsA(isA<SupplierException>()));
    });

    test('Day Summary download has summary and cash count', () async {
      final day = await loadDaySummaryRows(countedPaisa: 50000);
      expect(day.shop, 'Ali');
      final sections = {for (final r in day.rows) r.$1};
      expect(sections, containsAll(['Summary', 'Cash count', 'Suppliers']));
      final csv =
          fullDayCsv(day.rows, day.shop, day.date, title: 'Day Summary');
      expect(csv, contains('Day Summary,${day.date}'));
      expect(csv, contains('Cash count,Actual cash (counted),,500.00'));
      expect(csv, contains('Cash count,Day closed,not yet,'));
      final pdf =
          await fullDayPdf(day.rows, day.shop, day.date, title: 'Day Summary');
      expect(pdf.length, greaterThan(500));
    });

    test('history loads for a picked month and yesterday', () async {
      final service = BusinessHistoryService();
      expect(await service.firstSaleYear(), isNull);
      final y = await service.load(HistoryRange.of(HistoryRangeKind.yesterday));
      expect(y.buckets, hasLength(1));
      final m = await service.load(HistoryRange.ofMonth(2025, 2));
      expect(m.buckets, hasLength(28));
    });
  });
}
