import 'package:applock/core/security/pattern_utils.dart';
import 'package:applock/core/security/pin_hasher.dart';
import 'package:applock/features/security_logs/domain/security_event.dart';
import 'package:applock/features/settings/domain/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PinHasher', () {
    test('creates salted PBKDF2 hashes and verifies them', () {
      final HashedSecret secret = PinHasher.create('1234');

      expect(secret.hash, isNotEmpty);
      expect(secret.salt, isNotEmpty);
      expect(PinHasher.verify('1234', secret.hash, secret.salt), isTrue);
      expect(PinHasher.verify('4321', secret.hash, secret.salt), isFalse);
    });

    test('uses a unique salt for each hash', () {
      final HashedSecret first = PinHasher.create('1234');
      final HashedSecret second = PinHasher.create('1234');

      expect(first.salt, isNot(second.salt));
      expect(first.hash, isNot(second.hash));
    });

    test('generates and normalizes readable recovery codes', () {
      final String code = PinHasher.generateRecoveryCode();

      expect(code.split('-').length, 4);
      expect(
        PinHasher.normalizeRecoveryCode(code.toLowerCase()),
        code.replaceAll('-', ''),
      );
    });
  });

  group('PatternUtils', () {
    test('validates length, range, and duplicate dots', () {
      expect(PatternUtils.isValid(<int>[0, 1, 2, 5]), isTrue);
      expect(PatternUtils.isValid(<int>[0, 1, 2]), isFalse);
      expect(PatternUtils.isValid(<int>[0, 1, 1, 2]), isFalse);
      expect(PatternUtils.isValid(<int>[0, 1, 2, 9]), isFalse);
    });

    test('encodes patterns in draw order', () {
      expect(PatternUtils.encode(<int>[0, 3, 6, 7]), '0-3-6-7');
      expect(PatternUtils.encode(<int>[7, 6, 3, 0]), '7-6-3-0');
    });

    test('hashes patterns through the shared secret hasher', () {
      final HashedSecret secret = PinHasher.create(
        PatternUtils.encode(<int>[0, 4, 8, 5]),
      );

      expect(
        PinHasher.verify(
          PatternUtils.encode(<int>[0, 4, 8, 5]),
          secret.hash,
          secret.salt,
        ),
        isTrue,
      );
      expect(
        PinHasher.verify(
          PatternUtils.encode(<int>[8, 4, 0, 5]),
          secret.hash,
          secret.salt,
        ),
        isFalse,
      );
    });
  });

  group('AppSettings schedule', () {
    const AppSettings daytime = AppSettings(
      scheduleEnabled: true,
      scheduleStartMinutes: 9 * 60,
      scheduleEndMinutes: 17 * 60,
      scheduleDays: <int>{1, 2, 3, 4, 5},
    );

    test('enforces daytime schedule on weekdays', () {
      expect(daytime.locksAt(DateTime(2026, 12, 14, 10)), isTrue); // Monday
      expect(daytime.locksAt(DateTime(2026, 12, 14, 18)), isFalse);
      expect(daytime.locksAt(DateTime(2026, 12, 13, 10)), isFalse); // Sunday
    });

    test('handles overnight schedules', () {
      const AppSettings overnight = AppSettings(
        scheduleEnabled: true,
        scheduleStartMinutes: 22 * 60,
        scheduleEndMinutes: 7 * 60,
        scheduleDays: <int>{1, 2, 3, 4, 5},
      );

      // Monday 23:30 is inside the window that started Monday.
      expect(overnight.locksAt(DateTime(2026, 12, 14, 23, 30)), isTrue);
      // Tuesday 06:00 is inside the window that started Monday.
      expect(overnight.locksAt(DateTime(2026, 12, 15, 6)), isTrue);
      // Saturday 06:00 is inside the window that started Friday.
      expect(overnight.locksAt(DateTime(2026, 12, 19, 6)), isTrue);
      // Sunday 06:00 follows Saturday, which is not selected.
      expect(overnight.locksAt(DateTime(2026, 12, 20, 6)), isFalse);
    });

    test('round-trips through a map', () {
      final AppSettings restored = AppSettings.fromMap(
        const AppSettings(
          onboardingComplete: true,
          biometricEnabled: true,
          unlockMethod: UnlockMethod.pin,
          pinLength: 6,
          requirePinToOpen: false,
          preventUninstall: false,
          scheduleEnabled: true,
          scheduleDays: <int>{2, 4},
          trustedDeviceAddress: 'AA:BB:CC',
          trustedDeviceName: 'Buds',
        ).toMap(),
      );

      expect(restored.onboardingComplete, isTrue);
      expect(restored.biometricEnabled, isTrue);
      expect(restored.unlockMethod, UnlockMethod.pin);
      expect(restored.pinLength, 6);
      expect(restored.pinLengthLabel, '6-digit PIN');
      expect(restored.requirePinToOpen, isFalse);
      expect(restored.preventUninstall, isFalse);
      expect(restored.scheduleDays, <int>{2, 4});
      expect(restored.trustedDeviceName, 'Buds');
    });

    test('falls back to a 4-digit PIN for missing or invalid data', () {
      expect(const AppSettings().pinLength, 4);
      expect(
        AppSettings.fromMap(<String, dynamic>{'pinLength': 5}).pinLength,
        4,
      );
    });
  });

  group('SecurityEvent', () {
    test('names the app in the activity title', () {
      final SecurityEvent event = SecurityEvent.create(
        type: SecurityEventType.unlockSuccess,
        packageName: 'com.example.photos',
        appLabel: 'Photos',
        details: 'Unlocked with App Lock',
      );

      expect(event.displayTitle, 'Photos unlocked');
      expect(event.subtitle, 'Unlocked with App Lock');
    });

    test('names the app for blocked uninstalls', () {
      final SecurityEvent event = SecurityEvent.create(
        type: SecurityEventType.uninstallBlocked,
        packageName: 'com.example.chat',
        appLabel: 'Chat',
        details: 'Blocked an uninstall prompt for a protected app',
      );

      expect(event.displayTitle, 'Uninstall blocked for Chat');
      expect(event.subtitle, contains('uninstall'));
    });

    test('falls back to the package name and generic title', () {
      final SecurityEvent event = SecurityEvent.create(
        type: SecurityEventType.unlockFailed,
        packageName: 'com.example.bank',
      );

      expect(event.displayTitle, 'Incorrect PIN for com.example.bank');

      final SecurityEvent systemEvent = SecurityEvent.create(
        type: SecurityEventType.monitoringStarted,
        details: 'App Lock is ready',
      );
      expect(systemEvent.displayTitle, 'Monitoring started');
      expect(systemEvent.subtitle, 'App Lock is ready');
    });
  });
}
