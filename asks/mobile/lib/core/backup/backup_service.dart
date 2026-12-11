// ASKS — Backup & Restore (Settings). Everything the shop has (sales,
// Khata, stock, suppliers, staff, audit trail) lives in one SQLite file,
// asks.db. A backup is a copy of that file; Restore puts a copy back.
//
// Backup: the database is closed for a moment so the copy is complete,
// then opens again on the next query.
// Restore: the chosen file is checked first (is it an ASKS database? made
// by this or an older app?). The current data is kept as a safety copy, and
// put back if the restored file cannot be opened.

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../database/db_helper.dart';

class BackupException implements Exception {
  final String message;
  const BackupException(this.message);

  @override
  String toString() => message;
}

/// What a backup file holds, shown before Restore.
class BackupInfo {
  final String shopName;
  final int customers;
  final int products;
  final int transactions;
  final String? lastEntryAt;

  const BackupInfo({
    required this.shopName,
    required this.customers,
    required this.products,
    required this.transactions,
    this.lastEntryAt,
  });
}

class BackupService {
  /// Every SQLite file starts with these 16 bytes.
  static final _sqliteHeader =
      Uint8List.fromList('SQLite format 3\u0000'.codeUnits);

  static const _sidecars = ['-wal', '-shm', '-journal'];

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// ASKS-backup-2026-11-06-1530.db
  static String fileNameFor(DateTime t) =>
      'ASKS-backup-${t.year}-${_two(t.month)}-${_two(t.day)}-'
      '${_two(t.hour)}${_two(t.minute)}.db';

  /// Copies the whole database into [dir]. Returns the new file.
  Future<File> createBackup(Directory dir, {DateTime? now}) async {
    final source = File(await DbHelper.path());
    if (!await source.exists()) {
      throw const BackupException('There is no data to back up yet.');
    }
    await dir.create(recursive: true);
    final target = File(p.join(dir.path, fileNameFor(now ?? DateTime.now())));
    // Closing writes every pending change into asks.db itself.
    await DbHelper.instance.close();
    try {
      await source.copy(target.path);
    } finally {
      // Opens again (lazily) for the next screen that needs it.
      await DbHelper.instance.database;
    }
    return target;
  }

  /// Checks that [path] is an ASKS backup this app can open, and tells
  /// what is in it. Throws [BackupException] when it is not.
  Future<BackupInfo> inspect(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const BackupException('The backup file could not be read.');
    }
    final raf = await file.open();
    final head = await raf.read(16);
    await raf.close();
    var isSqlite = head.length == 16;
    for (var i = 0; isSqlite && i < 16; i++) {
      if (head[i] != _sqliteHeader[i]) isSqlite = false;
    }
    if (!isSqlite) {
      throw const BackupException('This is not an ASKS backup file.');
    }

    Database? db;
    try {
      db = await openDatabase(path, readOnly: true, singleInstance: false);
      final version = await db.getVersion();
      if (version > DbHelper.schemaVersion) {
        throw const BackupException(
            'This backup was made by a newer ASKS. Update the app first.');
      }
      final tables = (await db
              .rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
          .map((r) => r['name'] as String)
          .toSet();
      const needed = {'shop', 'user', 'customer', 'product', 'transaction'};
      if (!tables.containsAll(needed)) {
        throw const BackupException('This is not an ASKS backup file.');
      }
      final shop = await db.query('shop', columns: ['name'], limit: 1);
      if (shop.isEmpty) {
        throw const BackupException('This backup has no shop in it.');
      }
      Future<int> count(String table) async =>
          Sqflite.firstIntValue(
              await db!.rawQuery('SELECT COUNT(*) FROM "$table"')) ??
          0;
      final last =
          await db.rawQuery('SELECT MAX(timestamp) AS t FROM "transaction"');
      return BackupInfo(
        shopName: shop.first['name'] as String,
        customers: await count('customer'),
        products: await count('product'),
        transactions: await count('transaction'),
        lastEntryAt: last.first['t'] as String?,
      );
    } on BackupException {
      rethrow;
    } on DatabaseException {
      throw const BackupException('The backup file is damaged.');
    } finally {
      await db?.close();
    }
  }

  /// Replaces ALL data on this phone with the backup at [path] (check it
  /// with [inspect] first). [safetyDir] keeps a copy of the current data;
  /// if the backup cannot be opened, that copy is put back.
  Future<void> restore(String path, {required Directory safetyDir}) async {
    await inspect(path);
    final live = await DbHelper.path();
    await safetyDir.create(recursive: true);
    final safety = File(p.join(safetyDir.path, 'asks-before-restore.db'));

    await DbHelper.instance.close();
    if (await File(live).exists()) await File(live).copy(safety.path);

    Future<void> putInPlace(String from) async {
      for (final s in _sidecars) {
        final f = File('$live$s');
        if (await f.exists()) await f.delete();
      }
      await File(from).copy(live);
    }

    try {
      await putInPlace(path);
      // Opening runs any upgrade an older backup needs.
      final db = await DbHelper.instance.database;
      final shops = await db.query('shop', limit: 1);
      if (shops.isEmpty) {
        throw const BackupException('This backup has no shop in it.');
      }
    } catch (e) {
      await DbHelper.instance.close();
      if (await safety.exists()) await putInPlace(safety.path);
      await DbHelper.instance.database;
      if (e is BackupException) rethrow;
      throw BackupException('Restore failed, your data was not changed: $e');
    }
  }
}
