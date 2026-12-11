// ASKS — Business History: ranges, ups and downs, product demand and the
// suggestions (e.g. "Sugar demand is rising: keep more stock").
// flutter test test/business_history_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/insights/models/business_history.dart';
import 'package:asks/features/insights/screens/business_history_screen.dart';
import 'package:asks/features/insights/services/business_history_service.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/transactions/models/sale_item_input.dart';
import 'package:asks/features/transactions/services/sale_service.dart';

ProductTrend _p({
  String name = 'Sugar',
  double stock = 10,
  double lowLimit = 0,
  double qty = 0,
  double prevQty = 0,
  double recentQty = 0,
  int days = 30,
}) =>
    ProductTrend(
      productId: name,
      name: name,
      unit: 'kg',
      stock: stock,
      lowLimit: lowLimit,
      qty: qty,
      amountPaisa: (qty * 13000).round(),
      prevQty: prevQty,
      prevAmountPaisa: (prevQty * 13000).round(),
      recentQty: recentQty,
      days: days,
    );

const _zero = PeriodTotals(
    salesPaisa: 0,
    saleCount: 0,
    grossProfitPaisa: 0,
    netProfitPaisa: 0,
    expensesPaisa: 0,
    udhaarGivenPaisa: 0,
    udhaarRecoveredPaisa: 0,
    purchasedPaisa: 0);

PeriodTotals _sales(int paisa, {int profit = 0}) => PeriodTotals(
    salesPaisa: paisa,
    saleCount: 10,
    grossProfitPaisa: profit,
    netProfitPaisa: profit,
    expensesPaisa: 0,
    udhaarGivenPaisa: 0,
    udhaarRecoveredPaisa: 0,
    purchasedPaisa: 0);

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in ['roboto-regular.ttf', 'roboto-bold.ttf']) {
    roboto.addFont(
        Future.value(ByteData.sublistView(File('$dir/$f').readAsBytesSync())));
  }
  await roboto.load();
  final poppins = FontLoader('Poppins');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    poppins.addFont(Future.value(ByteData.sublistView(
        File('assets/fonts/Poppins-$w.ttf').readAsBytesSync())));
  }
  await poppins.load();
}

void main() {
  group('ranges', () {
    final today = DateTime(2026, 11, 5);
    test('last 7 days and the 7 before', () {
      final r = HistoryRange.of(HistoryRangeKind.week, today);
      expect(r.from, DateTime(2026, 10, 30));
      expect(r.to, today);
      expect(r.prevFrom, DateTime(2026, 10, 23));
      expect(r.prevTo, DateTime(2026, 10, 29));
      expect(r.days, 7);
      expect(r.monthly, isFalse);
    });
    test('12 months go month by month', () {
      final r = HistoryRange.of(HistoryRangeKind.year, today);
      expect(r.from, DateTime(2025, 12, 1));
      expect(r.prevFrom, DateTime(2024, 12, 1));
      expect(r.prevTo, DateTime(2025, 11, 30));
      expect(r.monthly, isTrue);
      expect(bucketize(const {}, r.from, r.to, true), hasLength(12));
    });
    test('this year against the same time last year', () {
      final r = HistoryRange.of(HistoryRangeKind.thisYear, today);
      expect(r.from, DateTime(2026, 1, 1));
      expect(r.prevFrom, DateTime(2025, 1, 1));
      expect(r.prevTo, DateTime(2025, 11, 5));
    });
  });

  test('buckets add up the days of each month', () {
    final b = bucketize({
      '2026-01-03': 100,
      '2026-01-20': 50,
      '2026-02-01': 70,
    }, DateTime(2026, 1, 1), DateTime(2026, 2, 10), true);
    expect(b.map((x) => x.label), ['Jan', 'Feb']);
    expect(b.map((x) => x.salesPaisa), [150, 70]);
    final days = bucketize(
        {'2026-01-02': 9}, DateTime(2026, 1, 1), DateTime(2026, 1, 3), false);
    expect(days.map((x) => x.salesPaisa), [0, 9, 0]);
  });

  test('weekday averages', () {
    // 2026-11-02 is a Monday.
    final avg = weekdayAverages({'2026-11-02': 700, '2026-11-09': 300},
        DateTime(2026, 11, 2), DateTime(2026, 11, 15));
    expect(avg[0], 500);
    expect(avg[1], 0);
  });

  group('product demand', () {
    test('rising sugar running low: restock and buy more', () {
      final p = _p(stock: 6, qty: 60, prevQty: 40, recentQty: 21);
      expect(p.trend, DemandTrend.rising);
      expect(p.growthPercent, 50);
      expect(p.dailyRate, 3); // last 7 days 21 kg is faster than 60/30
      expect(p.daysLeft, 2);
      expect(p.needsRestock, isTrue);
      // 3 a day x 14 days x 1.5 (rising) - 6 in stock
      expect(p.suggestedOrder, 57);
    });
    test('falling, steady, new and not selling', () {
      expect(_p(qty: 10, prevQty: 20).trend, DemandTrend.falling);
      expect(_p(qty: 21, prevQty: 20).trend, DemandTrend.steady);
      expect(_p(qty: 5).trend, DemandTrend.newDemand);
      final slow = _p(stock: 20);
      expect(slow.trend, DemandTrend.notSold);
      expect(slow.isSlow, isTrue);
      expect(slow.needsRestock, isFalse);
      expect(slow.suggestedOrder, 0);
    });
    test('plenty of stock: no restock', () {
      final p = _p(stock: 500, qty: 30, prevQty: 30, recentQty: 7);
      expect(p.needsRestock, isFalse);
      expect(p.suggestedOrder, 0);
    });
  });

  test('suggestions name what to do', () {
    final r = HistoryRange.of(HistoryRangeKind.month, DateTime(2026, 11, 5));
    final h = BusinessHistory(
      range: r,
      now: _sales(1300000, profit: 200000),
      before: _sales(1000000, profit: 100000),
      buckets: const [],
      prevBuckets: const [],
      weekdayAveragePaisa: const [100, 200, 300, 400, 900, 500, 100],
      products: [
        _p(name: 'Sugar', stock: 6, qty: 60, prevQty: 40, recentQty: 21),
        _p(name: 'Oil', stock: 100, qty: 10, prevQty: 30, recentQty: 2),
        _p(name: 'Soap', stock: 20),
      ],
    );
    final titles = h.insights.map((i) => i.title).toList();
    expect(titles.first, 'Restock Sugar');
    expect(titles, contains('Sales are up +30%'));
    expect(titles, contains('Sugar: demand is rising'));
    expect(titles, contains('Oil: demand is falling'));
    expect(titles, contains('Profit up +100%'));
    expect(titles, contains('Busiest day: Friday'));
    expect(titles, contains('Soap: not selling'));
    expect(h.insights.first.message, contains('buy about 57 kg'));
    expect(h.rising.single.name, 'Sugar');
    expect(h.restock.single.name, 'Sugar');
    expect(h.topSellers.first.name, 'Sugar');

    final empty = BusinessHistory(
        range: r,
        now: _zero,
        before: _zero,
        buckets: const [],
        prevBuckets: const [],
        weekdayAveragePaisa: List.filled(7, 0),
        products: const []);
    expect(empty.insights.single.title, 'No sales yet');
  });

  group('on the real schema', () {
    late String shopId;
    late String userId;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await databaseFactory.setDatabasesPath(
          Directory.systemTemp.createTempSync('asks_history_').path);
      await databaseFactory
          .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
      final shop = await AuthService().registerShop(
          shopName: 'Ali Kiryana',
          ownerName: 'Ali',
          language: 'en',
          pin: '1234');
      shopId = shop.shopId;
      userId =
          (await AuthService().login(shopName: 'Ali Kiryana', pin: '1234'))!
              .userId;
      final inv = InventoryService();
      await inv.addProduct(
          name: 'Sugar', unit: 'kg', pricePaisa: 13000, openingStock: 100);
      await inv.addProduct(
          name: 'Soap', unit: 'pcs', pricePaisa: 5000, openingStock: 20);

      Future<void> sell(double kg, int daysAgo) async {
        final id = await SaleService().saveSale(
          shopId: shopId,
          userId: userId,
          items: [
            SaleItemInput(
                name: 'Sugar', quantity: kg, unit: 'kg', unitPricePaisa: 13000)
          ],
          payments: {'cash': (kg * 13000).round()},
        );
        if (daysAgo > 0) {
          final db = await DbHelper.instance.database;
          final t = DateTime.now()
              .subtract(Duration(days: daysAgo))
              .toUtc()
              .toIso8601String()
              .replaceFirst('T', ' ')
              .substring(0, 19);
          await db.rawUpdate(
              'UPDATE "transaction" SET timestamp = ? WHERE transaction_id = ?',
              [t, id]);
        }
      }

      await sell(2, 10); // previous 7 days
      await sell(5, 2); // this week
      await sell(3, 0);
    });

    test('week: sugar up, soap not selling', () async {
      final h = await BusinessHistoryService()
          .load(HistoryRange.of(HistoryRangeKind.week));
      expect(h.now.salesPaisa, 8 * 13000);
      expect(h.before.salesPaisa, 2 * 13000);
      expect(h.buckets, hasLength(7));
      expect(h.buckets.last.salesPaisa, 3 * 13000);
      final sugar = h.products.firstWhere((p) => p.name == 'Sugar');
      expect(sugar.qty, 8);
      expect(sugar.prevQty, 2);
      expect(sugar.recentQty, 8);
      expect(sugar.trend, DemandTrend.rising);
      expect(h.slow.single.name, 'Soap');
      expect(
          h.insights.map((i) => i.title), contains('Sugar: demand is rising'));

      final per = await BusinessHistoryService()
          .productBuckets(sugar.productId, h.range);
      expect(per.last.$1.salesPaisa, 3000); // 3 kg x 1000
      expect(per.last.$2, 3 * 13000);
    });

    testWidgets('screen shows the ups and downs and the advice',
        (tester) async {
      await tester.runAsync(_loadFonts);
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light(), home: const BusinessHistoryScreen()));
      for (var i = 0;
          i < 20 && find.text('Ups and downs').evaluate().isEmpty;
          i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Business History'), findsOneWidget);
      expect(find.text('Ups and downs'), findsOneWidget);
      await tester.tap(find.text('7 days'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('Last 7 days'), findsWidgets);
      await tester.dragUntilVisible(find.text('Smart suggestions'),
          find.byType(ListView).first, const Offset(0, -300));
      expect(find.text('Smart suggestions'), findsOneWidget);
    });
  });
}
