import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'pattern_utils.dart';
import 'pin_hasher.dart';

/// Small wrapper around platform secure storage with an in-memory fallback for
/// desktop previews and widget tests.
class SecureStore {
  SecureStore._();

  static final SecureStore instance = SecureStore._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      storageCipherAlgorithm: StorageCipherAlgorithm.AES_GCM_NoPadding,
    ),
  );

  static const String _pinHashKey = 'applock.pin.hash';
  static const String _pinSaltKey = 'applock.pin.salt';
  static const String _patternHashKey = 'applock.pattern.hash';
  static const String _patternSaltKey = 'applock.pattern.salt';
  static const String _fakeHashKey = 'applock.fake.hash';
  static const String _fakeSaltKey = 'applock.fake.salt';
  static const String _recoveryHashKey = 'applock.recovery.hash';
  static const String _recoverySaltKey = 'applock.recovery.salt';

  final Map<String, String> _memory = <String, String>{};

  Future<String?> _read(String key) async {
    if (kIsWeb) return _memory[key];
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return _memory[key];
    }
  }

  Future<void> _write(String key, String value) async {
    _memory[key] = value;
    if (kIsWeb) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Keep the in-memory value for previews / unsupported platforms.
    }
  }

  Future<void> _delete(String key) async {
    _memory.remove(key);
    if (kIsWeb) return;
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // Ignore; the fallback no longer contains the value.
    }
  }

  Future<void> savePin(String pin) async {
    final HashedSecret secret = PinHasher.create(pin);
    await _write(_pinHashKey, secret.hash);
    await _write(_pinSaltKey, secret.salt);
  }

  Future<bool> hasPin() async => (await _read(_pinHashKey)) != null;

  Future<bool> verifyPin(String pin) async {
    final String? hash = await _read(_pinHashKey);
    final String? salt = await _read(_pinSaltKey);
    if (hash == null || salt == null) return false;
    return PinHasher.verify(pin, hash, salt);
  }

  Future<void> removePin() async {
    await _delete(_pinHashKey);
    await _delete(_pinSaltKey);
  }

  Future<void> savePattern(List<int> pattern) async {
    final HashedSecret secret = PinHasher.create(PatternUtils.encode(pattern));
    await _write(_patternHashKey, secret.hash);
    await _write(_patternSaltKey, secret.salt);
  }

  Future<bool> hasPattern() async => (await _read(_patternHashKey)) != null;

  Future<bool> verifyPattern(List<int> pattern) async {
    final String? hash = await _read(_patternHashKey);
    final String? salt = await _read(_patternSaltKey);
    if (hash == null || salt == null) return false;
    return PinHasher.verify(PatternUtils.encode(pattern), hash, salt);
  }

  Future<void> removePattern() async {
    await _delete(_patternHashKey);
    await _delete(_patternSaltKey);
  }

  Future<void> saveFakePin(String pin) async {
    final HashedSecret secret = PinHasher.create(pin);
    await _write(_fakeHashKey, secret.hash);
    await _write(_fakeSaltKey, secret.salt);
  }

  Future<bool> hasFakePin() async => (await _read(_fakeHashKey)) != null;

  Future<bool> verifyFakePin(String pin) async {
    final String? hash = await _read(_fakeHashKey);
    final String? salt = await _read(_fakeSaltKey);
    if (hash == null || salt == null) return false;
    return PinHasher.verify(pin, hash, salt);
  }

  Future<void> removeFakePin() async {
    await _delete(_fakeHashKey);
    await _delete(_fakeSaltKey);
  }

  Future<void> saveRecoveryCode(String code) async {
    final String normalized = PinHasher.normalizeRecoveryCode(code);
    final HashedSecret secret = PinHasher.create(normalized);
    await _write(_recoveryHashKey, secret.hash);
    await _write(_recoverySaltKey, secret.salt);
  }

  Future<bool> verifyRecoveryCode(String code) async {
    final String? hash = await _read(_recoveryHashKey);
    final String? salt = await _read(_recoverySaltKey);
    if (hash == null || salt == null) return false;
    return PinHasher.verify(PinHasher.normalizeRecoveryCode(code), hash, salt);
  }

  Future<void> clearSecrets() async {
    await _delete(_pinHashKey);
    await _delete(_pinSaltKey);
    await _delete(_patternHashKey);
    await _delete(_patternSaltKey);
    await _delete(_fakeHashKey);
    await _delete(_fakeSaltKey);
    await _delete(_recoveryHashKey);
    await _delete(_recoverySaltKey);
  }
}
