// ASKS — Auth service (Step 3; several people per shop since Step 12)
// Registration/login works entirely against the LOCAL SQLite database
// (offline-first).
//
// Step 12: a shop has an Owner and optional Shopkeeper / Staff accounts.
// Login is shop name + PIN, and the PIN tells WHO logs in, so PINs are
// unique among the shop's active people (StaffService checks it). PINs are
// salted PBKDF2 (PinHasher); old SHA-256 rows are upgraded at login.
// Five wrong PINs in a row lock the login for 30 seconds.

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/db_helper.dart';
import '../../audit/models/audit_entry.dart';
import '../../audit/services/audit_service.dart';
import '../models/permissions.dart';
import '../models/shop_model.dart';
import '../models/user_model.dart';
import 'pin_hasher.dart';

const _userColumns =
    'u.user_id, u.shop_id, u.name, u.pin_hash, u.role, u.permissions, u.active';

const _shopUsersSql = '''
SELECT $_userColumns
FROM user u
JOIN shop s ON s.shop_id = u.shop_id
WHERE lower(s.name) = lower(?) AND u.active = 1
''';

const _activeUsersSql = 'SELECT $_userColumns FROM user u WHERE u.active = 1';

const _rehashSql = 'UPDATE user SET pin_hash = ? WHERE user_id = ?';

/// Too many wrong PINs: wait [secondsLeft] before trying again.
class LoginLockedException implements Exception {
  final int secondsLeft;
  const LoginLockedException(this.secondsLeft);

  @override
  String toString() =>
      'Too many wrong PINs. Try again in $secondsLeft seconds.';
}

/// Forgot PIN: the new PIN already belongs to another person of the shop.
class PinTakenException implements Exception {
  const PinTakenException();

  @override
  String toString() => 'Someone already uses this PIN. Choose another.';
}

class AuthService {
  static const maxWrongPins = 5;
  static const lockTime = Duration(seconds: 30);

  // Per app run (in memory): a restart clears it, a thief still has to
  // restart the app every 5 tries.
  static int _wrong = 0;
  static DateTime? _lockedUntil;

  /// Tests only: forget wrong PINs.
  static void resetAttempts() {
    _wrong = 0;
    _lockedUntil = null;
  }

  final _uuid = const Uuid();

  /// Naya shop + owner account banata hai. Returns the created ShopModel.
  Future<ShopModel> registerShop({
    required String shopName,
    required String ownerName,
    String? phone,
    required String language,
    required String pin,
  }) async {
    final db = await DbHelper.instance.database;

    // Ek phone par sirf ek shop. Warna do shops ka PIN same ho to
    // login galat account kholta (login sirf PIN se hota hai).
    if (await hasRegisteredShop()) {
      throw StateError('A shop is already registered on this device');
    }

    final shopId = _uuid.v4();
    final userId = _uuid.v4();

    final shop = ShopModel(
      shopId: shopId,
      name: shopName,
      ownerName: ownerName,
      phone: phone,
      language: language,
    );

    final user = UserModel(
      userId: userId,
      shopId: shopId,
      name: ownerName,
      pinHash: PinHasher.hash(pin),
      role: 'owner',
    );

    // Dono inserts ek sath hon — agar beech mein error aaye to dono fail hon
    // (half-saved shop na bache).
    await db.transaction((txn) async {
      await txn.insert('shop', shop.toMap());
      await txn.insert('user', user.toMap());
    });

    return shop;
  }

  /// The person among [rows] whose PIN is [pin], or null. An old SHA-256
  /// PIN is rewritten as PBKDF2 when it matches.
  Future<UserModel?> _match(
      Database db, List<Map<String, Object?>> rows, String pin) async {
    for (final r in rows) {
      final stored = r['pin_hash'] as String;
      if (!PinHasher.verify(pin, stored)) continue;
      if (PinHasher.isLegacy(stored)) {
        await db.rawUpdate(_rehashSql, [PinHasher.hash(pin), r['user_id']]);
        final fresh = await db
            .rawQuery('$_activeUsersSql AND u.user_id = ?', [r['user_id']]);
        return UserModel.fromMap(fresh.first);
      }
      return UserModel.fromMap(r);
    }
    return null;
  }

  /// Shop ka naam + PIN check karke login karta hai (paper Screen 1).
  /// Returns the person whose PIN it is, or null. Naam ke case ka farq nahi
  /// padta. Throws [LoginLockedException] after too many wrong PINs.
  Future<UserModel?> login(
      {required String shopName, required String pin}) async {
    final locked = _lockedUntil;
    if (locked != null) {
      final left = locked.difference(DateTime.now()).inSeconds;
      if (left > 0) throw LoginLockedException(left + 1);
      _lockedUntil = null;
    }

    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_shopUsersSql, [shopName.trim()]);
    final user = await _match(db, rows, pin);
    if (user != null) {
      _wrong = 0;
      return user;
    }
    _wrong++;
    if (_wrong >= maxWrongPins) {
      _wrong = 0;
      _lockedUntil = DateTime.now().add(lockTime);
    }
    return null;
  }

  /// Active person of this shop with this PIN, or null.
  Future<UserModel?> userWithPin(String pin) async {
    final db = await DbHelper.instance.database;
    return _match(db, await db.rawQuery(_activeUsersSql), pin);
  }

  /// Credit override (Step 9): the PIN of the Owner, or of a person the
  /// Owner gave the credit-override permission (paper 7.2 "Owner /
  /// Shopkeeper with permission"). Null for a wrong PIN or no permission.
  Future<UserModel?> authorizeCreditOverride(String pin) async {
    final user = await userWithPin(pin);
    return (user != null && user.can(Permission.creditOverride)) ? user : null;
  }

  /// Owner-only actions (reopen a closed day, reversal): the Owner's PIN.
  Future<UserModel?> authorizeOwner(String pin) async {
    final user = await userWithPin(pin);
    return (user != null && user.isOwner) ? user : null;
  }

  static String _digits(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// Forgot PIN: is the shop's registered phone saved? Without it the Owner
  /// cannot prove who they are, and only "Register again" is left.
  Future<bool> canRecoverPin() async {
    final db = await DbHelper.instance.database;
    final rows = await db.query('shop', columns: ['phone'], limit: 1);
    if (rows.isEmpty) return false;
    return _digits((rows.first['phone'] as String?) ?? '').isNotEmpty;
  }

  /// Forgot PIN (no SMS yet, so no OTP): the Owner proves who they are with
  /// the shop name, owner name and phone given at registration, then sets
  /// a new PIN. Returns false when the details do not match. Wrong tries
  /// count toward the same lockout as wrong PINs. Staff ask the Owner, who
  /// resets their PIN in Staff.
  Future<bool> resetOwnerPin({
    required String shopName,
    required String ownerName,
    required String phone,
    required String newPin,
  }) async {
    final locked = _lockedUntil;
    if (locked != null) {
      final left = locked.difference(DateTime.now()).inSeconds;
      if (left > 0) throw LoginLockedException(left + 1);
      _lockedUntil = null;
    }
    if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
      throw ArgumentError('PIN must be 4 digits');
    }

    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery('''
SELECT u.user_id, u.shop_id, s.owner_name, s.phone
FROM user u JOIN shop s ON s.shop_id = u.shop_id
WHERE lower(s.name) = lower(?) AND u.role = 'owner' AND u.active = 1
LIMIT 1
''', [shopName.trim()]);

    final ok = rows.isNotEmpty &&
        ((rows.first['owner_name'] as String?) ?? '').trim().toLowerCase() ==
            ownerName.trim().toLowerCase() &&
        _digits(phone).isNotEmpty &&
        _digits((rows.first['phone'] as String?) ?? '') == _digits(phone);
    if (!ok) {
      _wrong++;
      if (_wrong >= maxWrongPins) {
        _wrong = 0;
        _lockedUntil = DateTime.now().add(lockTime);
      }
      return false;
    }

    final ownerId = rows.first['user_id'] as String;
    // Login finds the person by PIN, so it must not be someone else's.
    final holder = await userWithPin(newPin);
    if (holder != null && holder.userId != ownerId) {
      throw const PinTakenException();
    }

    await db.transaction((txn) async {
      await txn.rawUpdate(_rehashSql, [PinHasher.hash(newPin), ownerId]);
      await AuditService.record(txn,
          shopId: rows.first['shop_id'] as String,
          userId: ownerId,
          action: AuditAction.pinReset,
          entityType: 'user',
          entityId: ownerId,
          reason: 'Owner PIN reset with Forgot PIN');
    });
    _wrong = 0;
    return true;
  }

  /// "Register again": deletes the shop and ALL its records from this
  /// phone, so the Shop setup screen can be used again.
  Future<void> eraseShop() => DbHelper.instance.deleteAll();

  /// Check karta hai koi shop pehle se registered hai ya nahi —
  /// is se decide hota hai app Login screen dikhaye ya Register screen.
  Future<bool> hasRegisteredShop() async {
    final db = await DbHelper.instance.database;
    final results = await db.query('shop', limit: 1);
    return results.isNotEmpty;
  }
}
