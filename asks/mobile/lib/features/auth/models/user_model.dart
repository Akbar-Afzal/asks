// ASKS — User model (Step 3; permissions and active added in Step 12)
// Mirrors the 'user' table columns. pinHash is never the raw PIN —
// see auth_service.dart for how it gets hashed before saving.

import 'permissions.dart';

class UserModel {
  final String userId;
  final String shopId;
  final String name;
  final String pinHash;
  final String role; // 'owner' | 'shopkeeper' | 'staff'

  /// What this person may open (Step 12). The Owner always has all.
  final Set<String> permissions;

  /// False = switched off by the Owner: cannot log in, history is kept.
  final bool active;

  UserModel({
    required this.userId,
    required this.shopId,
    required this.name,
    required this.pinHash,
    this.role = 'owner',
    Set<String>? permissions,
    this.active = true,
  }) : permissions = permissions ?? Permission.defaultsFor(role);

  bool get isOwner => role == 'owner';

  bool can(String permission) => isOwner || permissions.contains(permission);

  String get roleLabel => Permission.roleLabels[role] ?? role;

  Map<String, dynamic> toMap() {
    return {
      'user_id': userId,
      'shop_id': shopId,
      'name': name,
      'pin_hash': pinHash,
      'role': role,
      'permissions': isOwner ? null : Permission.serialize(permissions),
      'active': active ? 1 : 0,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    final role = map['role'] as String;
    return UserModel(
      userId: map['user_id'] as String,
      shopId: map['shop_id'] as String,
      name: map['name'] as String,
      pinHash: map['pin_hash'] as String,
      role: role,
      permissions: Permission.parse(map['permissions'] as String?, role),
      active: ((map['active'] as num?) ?? 1) == 1,
    );
  }
}
