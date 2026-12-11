// ASKS — Settings: the shop's details and the logged-in person's own PIN.
// (Theme, text size and switches are in core/settings/app_settings.dart.)

import '../../../core/database/db_helper.dart';
import '../../audit/models/audit_entry.dart';
import '../../audit/services/audit_service.dart';
import '../../auth/models/user_model.dart';
import '../../auth/services/auth_service.dart';
import '../../auth/services/pin_hasher.dart';

class SettingsException implements Exception {
  final String message;
  const SettingsException(this.message);

  @override
  String toString() => message;
}

/// The shop row, as edited in Settings > Shop profile.
class ShopProfile {
  final String shopId;
  final String name;
  final String ownerName;
  final String phone;
  final String address;
  final String language; // 'en' | 'ur' | 'roman_ur'

  const ShopProfile({
    required this.shopId,
    required this.name,
    required this.ownerName,
    required this.phone,
    required this.address,
    required this.language,
  });
}

class SettingsService {
  static const languages = {
    'en': 'English',
    'roman_ur': 'Roman Urdu',
    'ur': 'اردو (Urdu)',
  };

  Future<ShopProfile> loadShop() async {
    final db = await DbHelper.instance.database;
    final rows = await db.query('shop', limit: 1);
    if (rows.isEmpty) throw const SettingsException('No shop is registered.');
    final r = rows.first;
    return ShopProfile(
      shopId: r['shop_id'] as String,
      name: r['name'] as String,
      ownerName: r['owner_name'] as String,
      phone: (r['phone'] as String?) ?? '',
      address: (r['address'] as String?) ?? '',
      language: r['language'] as String,
    );
  }

  /// Owner only. The shop name is also the login name.
  Future<void> updateShop({
    required UserModel by,
    required String name,
    required String ownerName,
    required String phone,
    required String address,
    required String language,
  }) async {
    if (!by.isOwner) {
      throw const SettingsException('Only the Owner can change the shop.');
    }
    if (name.trim().isEmpty) {
      throw const SettingsException('Enter the shop name.');
    }
    if (ownerName.trim().isEmpty) {
      throw const SettingsException('Enter the owner name.');
    }
    if (!languages.containsKey(language)) {
      throw const SettingsException('Choose a language.');
    }
    String? orNull(String s) => s.trim().isEmpty ? null : s.trim();
    final db = await DbHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawUpdate('''
UPDATE shop SET name = ?, owner_name = ?, phone = ?, address = ?,
       language = ?, updated_at = datetime('now')
WHERE shop_id = ?
''', [
        name.trim(),
        ownerName.trim(),
        orNull(phone),
        orNull(address),
        language,
        by.shopId,
      ]);
      await AuditService.record(txn,
          shopId: by.shopId,
          userId: by.userId,
          action: AuditAction.recordEdit,
          entityType: 'shop',
          entityId: by.shopId,
          reason: 'Shop profile changed in Settings');
    });
  }

  /// The logged-in person changes their own PIN: [oldPin] must be theirs,
  /// and [newPin] must not be someone else's (login finds people by PIN).
  Future<void> changeMyPin({
    required UserModel user,
    required String oldPin,
    required String newPin,
  }) async {
    final db = await DbHelper.instance.database;
    final rows = await db.query('user',
        columns: ['pin_hash'], where: 'user_id = ?', whereArgs: [user.userId]);
    if (rows.isEmpty ||
        !PinHasher.verify(oldPin, rows.first['pin_hash'] as String)) {
      throw const SettingsException('Current PIN is wrong.');
    }
    if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
      throw const SettingsException('New PIN must be 4 digits.');
    }
    if (newPin == oldPin) {
      throw const SettingsException('New PIN is the same as the old one.');
    }
    final holder = await AuthService().userWithPin(newPin);
    if (holder != null && holder.userId != user.userId) {
      throw const SettingsException(
          'Someone already uses this PIN. Choose another.');
    }
    await db.transaction((txn) async {
      await txn.rawUpdate('UPDATE user SET pin_hash = ? WHERE user_id = ?',
          [PinHasher.hash(newPin), user.userId]);
      await AuditService.record(txn,
          shopId: user.shopId,
          userId: user.userId,
          action: AuditAction.pinReset,
          entityType: 'user',
          entityId: user.userId,
          reason: '${user.name} changed own PIN in Settings');
    });
  }
}
