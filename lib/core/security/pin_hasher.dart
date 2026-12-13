import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// A salted hash produced by [PinHasher].
class HashedSecret {
  const HashedSecret({required this.hash, required this.salt});

  final String hash;
  final String salt;
}

/// PBKDF2-HMAC-SHA256 based hashing for PINs and recovery codes.
///
/// The plain secret is never persisted.
class PinHasher {
  const PinHasher._();

  static const int _iterations = 15000;
  static const int _keyLength = 32;

  static HashedSecret create(String secret) {
    final Uint8List salt = _randomBytes(16);
    final Uint8List derived = _pbkdf2(
      utf8.encode(secret),
      salt,
      _iterations,
      _keyLength,
    );
    return HashedSecret(hash: base64Encode(derived), salt: base64Encode(salt));
  }

  static bool verify(String secret, String hash, String salt) {
    try {
      final Uint8List expected = base64Decode(hash);
      final Uint8List derived = _pbkdf2(
        utf8.encode(secret),
        base64Decode(salt),
        _iterations,
        expected.length,
      );
      return _constantTimeEquals(expected, derived);
    } catch (_) {
      return false;
    }
  }

  static String generateRecoveryCode() {
    const String alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final Random random = Random.secure();
    final List<String> groups = List<String>.generate(4, (_) {
      return List<String>.generate(
        4,
        (_) => alphabet[random.nextInt(alphabet.length)],
      ).join();
    });
    return groups.join('-');
  }

  static String normalizeRecoveryCode(String code) {
    return code.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  }

  static Uint8List _randomBytes(int length) {
    final Random random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  static Uint8List _pbkdf2(
    List<int> password,
    List<int> salt,
    int iterations,
    int keyLength,
  ) {
    final Hmac hmac = Hmac(sha256, password);
    final int blocks = (keyLength + 31) ~/ 32;
    final List<int> output = <int>[];

    for (int block = 1; block <= blocks; block++) {
      final List<int> blockIndex = <int>[
        (block >> 24) & 0xff,
        (block >> 16) & 0xff,
        (block >> 8) & 0xff,
        block & 0xff,
      ];
      List<int> u = hmac.convert(<int>[...salt, ...blockIndex]).bytes;
      final List<int> accumulator = List<int>.from(u);

      for (int i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (int j = 0; j < accumulator.length; j++) {
          accumulator[j] ^= u[j];
        }
      }
      output.addAll(accumulator);
    }

    return Uint8List.fromList(output.sublist(0, keyLength));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
