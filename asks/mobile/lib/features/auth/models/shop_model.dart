// ASKS — Shop model (Step 3)
// Mirrors the 'shop' table columns from database/schema/asks_schema.sql

class ShopModel {
  final String shopId;
  final String name;
  final String ownerName;
  final String? phone;
  final String language; // 'en' | 'ur' | 'roman_ur'

  ShopModel({
    required this.shopId,
    required this.name,
    required this.ownerName,
    this.phone,
    required this.language,
  });

  Map<String, dynamic> toMap() {
    return {
      'shop_id': shopId,
      'name': name,
      'owner_name': ownerName,
      'phone': phone,
      'language': language,
    };
  }

  factory ShopModel.fromMap(Map<String, dynamic> map) {
    return ShopModel(
      shopId: map['shop_id'] as String,
      name: map['name'] as String,
      ownerName: map['owner_name'] as String,
      phone: map['phone'] as String?,
      language: map['language'] as String,
    );
  }
}
