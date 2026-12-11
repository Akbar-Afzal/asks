// ASKS — Forgot PIN + Register again.
// flutter test test/forgot_pin_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/session/session.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/staff/services/staff_service.dart';

void main() {
  final auth = AuthService();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(
        Directory.systemTemp.createTempSync('asks_forgot_').path);
    await databaseFactory
        .deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
  });

  setUp(AuthService.resetAttempts);

  test('no phone saved: PIN cannot be recovered', () async {
    await auth.registerShop(
        shopName: 'No Phone', ownerName: 'Ali', language: 'en', pin: '1234');
    expect(await auth.canRecoverPin(), isFalse);
    expect(
        await auth.resetOwnerPin(
            shopName: 'No Phone', ownerName: 'Ali', phone: '', newPin: '9999'),
        isFalse);
  });

  test('register again wipes everything', () async {
    await auth.eraseShop();
    expect(await auth.hasRegisteredShop(), isFalse);
  });

  test('owner resets PIN with shop, owner name and phone', () async {
    await auth.registerShop(
        shopName: 'Ali Kiryana',
        ownerName: 'Ali Khan',
        phone: '0300-1234567',
        language: 'en',
        pin: '1234');
    expect(await auth.canRecoverPin(), isTrue);

    // Wrong phone / wrong owner name.
    expect(
        await auth.resetOwnerPin(
            shopName: 'Ali Kiryana',
            ownerName: 'Ali Khan',
            phone: '03001111111',
            newPin: '4321'),
        isFalse);
    expect(
        await auth.resetOwnerPin(
            shopName: 'Ali Kiryana',
            ownerName: 'Bilal',
            phone: '03001234567',
            newPin: '4321'),
        isFalse);

    // Case / spaces / dashes do not matter.
    expect(
        await auth.resetOwnerPin(
            shopName: ' ali kiryana ',
            ownerName: 'ali khan',
            phone: '0300 1234567',
            newPin: '4321'),
        isTrue);
    expect(await auth.login(shopName: 'Ali Kiryana', pin: '1234'), isNull);
    final owner = await auth.login(shopName: 'Ali Kiryana', pin: '4321');
    expect(owner?.isOwner, isTrue);

    final db = await DbHelper.instance.database;
    final audit =
        await db.rawQuery("SELECT * FROM audit_log WHERE action = 'pin_reset'");
    expect(audit, hasLength(1));

    // New PIN may not be a staff member's PIN.
    Session.current = owner;
    await StaffService()
        .add(by: owner!, name: 'Bilal', role: 'staff', pin: '5555');
    expect(
        () => auth.resetOwnerPin(
            shopName: 'Ali Kiryana',
            ownerName: 'Ali Khan',
            phone: '03001234567',
            newPin: '5555'),
        throwsA(isA<PinTakenException>()));
  });

  test('five wrong tries lock it', () async {
    for (var i = 0; i < AuthService.maxWrongPins; i++) {
      await auth.resetOwnerPin(
          shopName: 'Ali Kiryana', ownerName: 'x', phone: '1', newPin: '1111');
    }
    expect(
        () => auth.resetOwnerPin(
            shopName: 'Ali Kiryana',
            ownerName: 'Ali Khan',
            phone: '03001234567',
            newPin: '1111'),
        throwsA(isA<LoginLockedException>()));
  });
}
