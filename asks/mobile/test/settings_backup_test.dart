// ASKS — Settings: Backup & Restore, shop profile, change my PIN.
// flutter test test/settings_backup_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:asks/core/backup/backup_service.dart';
import 'package:asks/core/database/db_helper.dart';
import 'package:asks/features/auth/models/user_model.dart';
import 'package:asks/features/auth/services/auth_service.dart';
import 'package:asks/features/settings/services/settings_service.dart';

void main() {
  final auth = AuthService();
  final backup = BackupService();
  final settings = SettingsService();
  late Directory work;

  Future<UserModel> owner(String pin) async =>
      (await auth.authorizeOwner(pin))!;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    work = Directory.systemTemp.createTempSync('asks_backup_');
    await databaseFactory
        .setDatabasesPath(Directory(join(work.path, 'db')).path);
    await databaseFactory.deleteDatabase(await DbHelper.path());
    await auth.registerShop(
        shopName: 'Ali Kiryana',
        ownerName: 'Ali',
        phone: '03001234567',
        language: 'en',
        pin: '1234');
  });

  setUp(AuthService.resetAttempts);

  test('backup, change data, restore brings the old data back', () async {
    final file = await backup.createBackup(Directory(join(work.path, 'out')),
        now: DateTime(2026, 11, 6, 15, 30));
    expect(basename(file.path), 'ASKS-backup-2026-11-06-1530.db');

    final info = await backup.inspect(file.path);
    expect(info.shopName, 'Ali Kiryana');

    // The app keeps working after a backup.
    final db = await DbHelper.instance.database;
    await db.rawUpdate("UPDATE shop SET name = 'Changed'");
    expect((await settings.loadShop()).name, 'Changed');

    await backup.restore(file.path,
        safetyDir: Directory(join(work.path, 'safety')));
    expect((await settings.loadShop()).name, 'Ali Kiryana');
    expect(
        File(join(work.path, 'safety', 'asks-before-restore.db')).existsSync(),
        isTrue);
  });

  test('a file that is not an ASKS backup is refused, data untouched',
      () async {
    final junk = File(join(work.path, 'junk.db'))
      ..writeAsStringSync('hello, not a database');
    expect(() => backup.inspect(junk.path), throwsA(isA<BackupException>()));
    expect(
        () => backup.restore(junk.path,
            safetyDir: Directory(join(work.path, 'safety'))),
        throwsA(isA<BackupException>()));

    // Another SQLite file without the ASKS tables.
    final other = join(work.path, 'other.db');
    final o = await openDatabase(other);
    await o.execute('CREATE TABLE x (a)');
    await o.close();
    expect(() => backup.inspect(other), throwsA(isA<BackupException>()));

    expect((await settings.loadShop()).name, 'Ali Kiryana');
  });

  test('a backup from a newer app is refused', () async {
    final file = await backup.createBackup(Directory(join(work.path, 'new')));
    final d = await openDatabase(file.path, singleInstance: false);
    await d.setVersion(DbHelper.schemaVersion + 1);
    await d.close();
    expect(() => backup.inspect(file.path), throwsA(isA<BackupException>()));
  });

  test('owner edits the shop profile', () async {
    await settings.updateShop(
        by: await owner('1234'),
        name: 'Ali Store',
        ownerName: 'Ali Khan',
        phone: '0300 1234567',
        address: 'Main Bazaar',
        language: 'roman_ur');
    final s = await settings.loadShop();
    expect(s.name, 'Ali Store');
    expect(s.address, 'Main Bazaar');
    expect(s.language, 'roman_ur');
    // The new name is the login name.
    expect(await auth.login(shopName: 'Ali Store', pin: '1234'), isNotNull);

    expect(
        () async => settings.updateShop(
            by: await owner('1234'),
            name: ' ',
            ownerName: 'Ali',
            phone: '',
            address: '',
            language: 'en'),
        throwsA(isA<SettingsException>()));
  });

  test('change my PIN', () async {
    final me = await owner('1234');
    expect(() => settings.changeMyPin(user: me, oldPin: '0000', newPin: '5678'),
        throwsA(isA<SettingsException>()));
    expect(() => settings.changeMyPin(user: me, oldPin: '1234', newPin: '12'),
        throwsA(isA<SettingsException>()));

    await settings.changeMyPin(user: me, oldPin: '1234', newPin: '5678');
    expect(await auth.authorizeOwner('1234'), isNull);
    expect(await auth.authorizeOwner('5678'), isNotNull);
  });
}
