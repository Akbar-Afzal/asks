import 'package:flutter/material.dart';

import 'package:asks/core/utils/money.dart';

/// One supplier (paper Screen 8, table SUPPLIER).
///
/// [balancePaisa] is the net balance: above 0 the shop owes the supplier
/// (Payable), below 0 the supplier owes the shop (Receivable).
class Supplier {
  final String id;
  final String name;
  final String? phone;
  final int balancePaisa;

  /// Version 7 details (all optional).
  final SupplierDetails details;

  const Supplier({
    required this.id,
    required this.name,
    required this.phone,
    required this.balancePaisa,
    this.details = const SupplierDetails(),
  });

  factory Supplier.fromMap(Map<String, Object?> map) {
    final phone = map['phone'] as String?;
    return Supplier(
      id: map['supplier_id'] as String,
      name: map['name'] as String,
      phone: (phone == null || phone.trim().isEmpty) ? null : phone.trim(),
      balancePaisa: (map['balance'] as num).toInt(),
      details: SupplierDetails.fromMap(map),
    );
  }

  String? get email => details.email;
  String? get address => details.address;
  String? get company => details.company;
  String? get contactPerson => details.contactPerson;

  bool get isPayable => balancePaisa > 0;
  bool get isReceivable => balancePaisa < 0;
  int get amountPaisa => balancePaisa.abs();
}

/// More about a supplier: business name, contact person, email, address,
/// what they supply, a note. Empty text is kept as null.
class SupplierDetails {
  final String? company;
  final String? contactPerson;
  final String? email;
  final String? address;
  final String? supplies;
  final String? notes;

  const SupplierDetails({
    this.company,
    this.contactPerson,
    this.email,
    this.address,
    this.supplies,
    this.notes,
  });

  static String? _clean(Object? v) {
    final t = (v as String?)?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  factory SupplierDetails.fromMap(Map<String, Object?> m) => SupplierDetails(
        company: _clean(m['company']),
        contactPerson: _clean(m['contact_person']),
        email: _clean(m['email']),
        address: _clean(m['address']),
        supplies: _clean(m['supplies']),
        notes: _clean(m['notes']),
      );

  /// Same fields, cleaned (blank -> null).
  SupplierDetails get cleaned => SupplierDetails(
        company: _clean(company),
        contactPerson: _clean(contactPerson),
        email: _clean(email),
        address: _clean(address),
        supplies: _clean(supplies),
        notes: _clean(notes),
      );

  /// Column -> value, in DbUpgrades.supplierDetailColumns order.
  Map<String, String?> toColumns() => {
        'company': company,
        'contact_person': contactPerson,
        'email': email,
        'address': address,
        'supplies': supplies,
        'notes': notes,
      };

  bool get isEmpty => toColumns().values.every((v) => v == null);
}

/// A simple check: something@something.something
bool isValidEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

/// Total payable and total receivable over all suppliers.
class SupplierTotals {
  final int payablePaisa;
  final int receivablePaisa;

  const SupplierTotals({
    required this.payablePaisa,
    required this.receivablePaisa,
  });
}

/// "Payable: Rs. 12,000" / "Receivable: Rs. 2,000" / "Settled".
String supplierBalanceText(int balancePaisa) {
  if (balancePaisa > 0) return 'Payable: ${formatRupees(balancePaisa)}';
  if (balancePaisa < 0) return 'Receivable: ${formatRupees(-balancePaisa)}';
  return 'Settled';
}

/// Red for payable, green for receivable, grey when settled.
Color supplierBalanceColor(int balancePaisa) {
  if (balancePaisa > 0) return Colors.red.shade700;
  if (balancePaisa < 0) return Colors.green.shade700;
  return Colors.grey.shade700;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 22/10/2026  11:30
String supplierDateText(DateTime t) =>
    '${_two(t.day)}/${_two(t.month)}/${t.year}  ${_two(t.hour)}:${_two(t.minute)}';
