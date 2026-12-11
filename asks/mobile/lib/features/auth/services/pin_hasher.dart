// ASKS — PIN hashing (paper Step 12, non-functional "secure
// authentication"). Pure Dart: flutter test test/step_12_roles_test.dart
//
// Stored as 'pbkdf2$<iterations>$<salt hex>$<hash hex>': PBKDF2-HMAC-SHA256
// with a random 16-byte salt per person, so two people with the same PIN
// never have the same stored text and a stolen database cannot be looked up
// in a table. Older rows (Steps 3-11) hold a plain SHA-256 of the PIN: they
// still log in, and AuthService rewrites them in the new form at that login.
// A 4-digit PIN stays weak by nature; attempt limiting is in AuthService.

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

class PinHasher {
  static const iterations = 5000;
  static const _prefix = 'pbkdf2';

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static List<int> _unhex(String hex) => [
        for (var i = 0; i + 1 < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ];

  /// PBKDF2 with HMAC-SHA256 (RFC 8018), [length] bytes.
  static List<int> pbkdf2(
      List<int> password, List<int> salt, int iterations, int length) {
    final hmac = Hmac(sha256, password);
    final out = <int>[];
    for (var block = 1; out.length < length; block++) {
      var u = hmac.convert([
        ...salt,
        (block >> 24) & 0xff,
        (block >> 16) & 0xff,
        (block >> 8) & 0xff,
        block & 0xff,
      ]).bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.addAll(t);
    }
    return out.sublist(0, length);
  }

  static String hash(String pin, {Random? random}) {
    final r = random ?? Random.secure();
    final salt = List<int>.generate(16, (_) => r.nextInt(256));
    final h = pbkdf2(utf8.encode(pin), salt, iterations, 32);
    return '$_prefix\$$iterations\$${_hex(salt)}\$${_hex(h)}';
  }

  /// True when [stored] is the old unsalted SHA-256 form.
  static bool isLegacy(String stored) => !stored.startsWith('$_prefix\$');

  static bool verify(String pin, String stored) {
    if (isLegacy(stored)) {
      return _equal(utf8.encode(sha256.convert(utf8.encode(pin)).toString()),
          utf8.encode(stored));
    }
    final parts = stored.split('\$');
    if (parts.length != 4) return false;
    final rounds = int.tryParse(parts[1]);
    if (rounds == null || rounds < 1) return false;
    final expected = _unhex(parts[3]);
    final actual =
        pbkdf2(utf8.encode(pin), _unhex(parts[2]), rounds, expected.length);
    return _equal(actual, expected);
  }

  /// Same time for any mismatch position.
  static bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
