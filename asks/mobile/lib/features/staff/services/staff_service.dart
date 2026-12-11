// ASKS — Staff accounts (paper Step 12, Req. 25 "Staff Roles"). Only the
// Owner adds people, changes what they may open, switches them off or
// resets their PIN; every change goes in the Audit Trail. Nobody is ever
// deleted (their old entries keep their name); "switched off" = active 0.

import 'package:uuid/uuid.dart';

import '../../../core/database/db_helper.dart';
import '../../audit/models/audit_entry.dart';
import '../../audit/services/audit_service.dart';
import '../../auth/models/permissions.dart';
import '../../auth/models/user_model.dart';
import '../../auth/services/auth_service.dart';
import '../../auth/services/pin_hasher.dart';

const _listSql = '''
SELECT user_id, shop_id, name, pin_hash, role, permissions, active
FROM user WHERE shop_id = ?
ORDER BY CASE role WHEN 'owner' THEN 0 WHEN 'shopkeeper' THEN 1 ELSE 2 END,
         active DESC, name COLLATE NOCASE
''';
const _getSql = '''
SELECT user_id, shop_id, name, pin_hash, role, permissions, active
FROM user WHERE user_id = ?
''';
const _insertSql = '''
INSERT INTO user (user_id, shop_id, name, pin_hash, role, permissions, active)
VALUES (?, ?, ?, ?, ?, ?, 1)
''';
const _permissionsSql = 'UPDATE user SET permissions = ? WHERE user_id = ?';
const _activeSql = 'UPDATE user SET active = ? WHERE user_id = ?';
const _pinSql = 'UPDATE user SET pin_hash = ? WHERE user_id = ?';

class StaffException implements Exception {
  final String message;
  const StaffException(this.message);

  @override
  String toString() => message;
}

class StaffService {
  void _ownerOnly(UserModel by) {
    if (!by.isOwner) {
      throw const StaffException('Only the Owner can change staff.');
    }
  }

  static void _checkPin(String pin) {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw const StaffException('PIN must be 4 digits.');
    }
  }

  /// Login finds the person by PIN, so two active people cannot share one.
  Future<void> _pinFree(String pin, {String? exceptUserId}) async {
    final user = await AuthService().userWithPin(pin);
    if (user != null && user.userId != exceptUserId) {
      throw const StaffException(
          'Someone already uses this PIN. Choose another.');
    }
  }

  Future<List<UserModel>> list(String shopId) async {
    final db = await DbHelper.instance.database;
    return (await db.rawQuery(_listSql, [shopId]))
        .map(UserModel.fromMap)
        .toList();
  }

  Future<UserModel> _get(String userId) async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_getSql, [userId]);
    if (rows.isEmpty) throw const StaffException('Person not found.');
    return UserModel.fromMap(rows.first);
  }

  Future<UserModel> _notOwner(String userId) async {
    final user = await _get(userId);
    if (user.isOwner) {
      throw const StaffException("The Owner's access cannot be changed.");
    }
    return user;
  }

  static String _list(Set<String> p) => p.isEmpty
      ? 'nothing'
      : Permission.labels.keys
          .where(p.contains)
          .map((k) => Permission.labels[k]!.split(' (').first)
          .join(', ');

  /// Returns the new person's id.
  Future<String> add({
    required UserModel by,
    required String name,
    required String role,
    required String pin,
    Set<String>? permissions,
  }) async {
    _ownerOnly(by);
    final clean = name.trim();
    if (clean.isEmpty) throw const StaffException('Enter a name.');
    if (role != 'shopkeeper' && role != 'staff') {
      throw const StaffException('Role must be Shopkeeper or Staff.');
    }
    _checkPin(pin);
    await _pinFree(pin);
    final perms = permissions ?? Permission.defaultsFor(role);
    final id = const Uuid().v4();
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawInsert(_insertSql, [
        id,
        by.shopId,
        clean,
        PinHasher.hash(pin),
        role,
        Permission.serialize(perms),
      ]);
      await AuditService.record(txn,
          shopId: by.shopId,
          userId: by.userId,
          action: AuditAction.permissionChange,
          entityType: 'user',
          entityId: id,
          reason: 'Added $clean as ${Permission.roleLabels[role]}: '
              '${_list(perms)}');
    });
    return id;
  }

  Future<void> setPermissions({
    required UserModel by,
    required String userId,
    required Set<String> permissions,
  }) async {
    _ownerOnly(by);
    final user = await _notOwner(userId);
    final perms = permissions.where(Permission.labels.containsKey).toSet();
    if (Permission.serialize(perms) == Permission.serialize(user.permissions)) {
      return;
    }
    final added = perms.difference(user.permissions);
    final removed = user.permissions.difference(perms);
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn
          .rawUpdate(_permissionsSql, [Permission.serialize(perms), userId]);
      await AuditService.record(txn,
          shopId: by.shopId,
          userId: by.userId,
          action: AuditAction.permissionChange,
          entityType: 'user',
          entityId: userId,
          reason: '${user.name}: '
              '${added.isEmpty ? '' : 'allowed ${_list(added)}'}'
              '${added.isNotEmpty && removed.isNotEmpty ? '; ' : ''}'
              '${removed.isEmpty ? '' : 'removed ${_list(removed)}'}');
    });
  }

  /// Switched off: cannot log in; the history keeps the name.
  Future<void> switchOff(
      {required UserModel by, required String userId}) async {
    _ownerOnly(by);
    final user = await _notOwner(userId);
    if (!user.active) return;
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawUpdate(_activeSql, [0, userId]);
      await AuditService.record(txn,
          shopId: by.shopId,
          userId: by.userId,
          action: AuditAction.permissionChange,
          entityType: 'user',
          entityId: userId,
          reason: '${user.name} switched off');
    });
  }

  /// Switching back on needs a new PIN: while the person was off, someone
  /// else may have been given the old one (salted hashes cannot be compared
  /// with each other).
  Future<void> switchOn({
    required UserModel by,
    required String userId,
    required String pin,
  }) async {
    _ownerOnly(by);
    _checkPin(pin);
    final user = await _notOwner(userId);
    if (user.active) return;
    await _pinFree(pin);
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawUpdate(_activeSql, [1, userId]);
      await txn.rawUpdate(_pinSql, [PinHasher.hash(pin), userId]);
      await AuditService.record(txn,
          shopId: by.shopId,
          userId: by.userId,
          action: AuditAction.permissionChange,
          entityType: 'user',
          entityId: userId,
          reason: '${user.name} switched on with a new PIN');
    });
  }

  Future<void> resetPin({
    required UserModel by,
    required String userId,
    required String pin,
  }) async {
    _ownerOnly(by);
    _checkPin(pin);
    final user = await _get(userId);
    await _pinFree(pin, exceptUserId: userId);
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawUpdate(_pinSql, [PinHasher.hash(pin), userId]);
      await AuditService.record(txn,
          shopId: by.shopId,
          userId: by.userId,
          action: AuditAction.pinReset,
          entityType: 'user',
          entityId: userId,
          reason: 'New PIN for ${user.name}');
    });
  }
}
