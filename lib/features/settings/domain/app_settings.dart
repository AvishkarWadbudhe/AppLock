import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';

enum AppThemePreference { system, light, dark }

enum UnlockMethod { pin, pattern }

extension UnlockMethodX on UnlockMethod {
  String get label => switch (this) {
    UnlockMethod.pin => 'PIN',
    UnlockMethod.pattern => 'Pattern',
  };

  String get description => switch (this) {
    UnlockMethod.pin => 'Enter your PIN to unlock protected apps.',
    UnlockMethod.pattern =>
      'Draw a pattern of at least 4 dots to unlock protected apps.',
  };

  IconData get icon => switch (this) {
    UnlockMethod.pin => Icons.password_rounded,
    UnlockMethod.pattern => Icons.grid_view_rounded,
  };
}

enum SecurityProfile { home, work, public, custom }

extension SecurityProfileX on SecurityProfile {
  String get label => switch (this) {
    SecurityProfile.home => 'Home',
    SecurityProfile.work => 'Work',
    SecurityProfile.public => 'Public',
    SecurityProfile.custom => 'Custom',
  };

  String get description => switch (this) {
    SecurityProfile.home =>
      'Relaxed protection with a longer delay for trusted places.',
    SecurityProfile.work =>
      'Balanced protection for your everyday working environment.',
    SecurityProfile.public =>
      'Maximum protection. Every protected app locks immediately.',
    SecurityProfile.custom => 'Your own combination of security options.',
  };

  IconData get icon => switch (this) {
    SecurityProfile.home => Icons.cottage_rounded,
    SecurityProfile.work => Icons.work_rounded,
    SecurityProfile.public => Icons.public_rounded,
    SecurityProfile.custom => Icons.tune_rounded,
  };

  int get suggestedDelaySeconds => switch (this) {
    SecurityProfile.home => 60,
    SecurityProfile.work => 30,
    SecurityProfile.public => 0,
    SecurityProfile.custom => 15,
  };
}

/// Persisted application configuration.
///
/// Secrets (PIN hashes, recovery codes) are intentionally not stored here; they
/// live in the platform secure storage.
class AppSettings {
  const AppSettings({
    this.onboardingComplete = false,
    this.protectionEnabled = true,
    this.biometricEnabled = false,
    this.fakePinEnabled = false,
    this.unlockMethod = UnlockMethod.pin,
    this.pinLength = AppConstants.pinLength,
    this.requirePinToOpen = true,
    this.preventUninstall = true,
    this.lockDelaySeconds = 15,
    this.themePreference = AppThemePreference.system,
    this.profile = SecurityProfile.home,
    this.scheduleEnabled = false,
    this.scheduleStartMinutes = 22 * 60,
    this.scheduleEndMinutes = 7 * 60,
    this.scheduleDays = const {1, 2, 3, 4, 5, 6, 7},
    this.trustedDeviceEnabled = false,
    this.trustedDeviceAddress,
    this.trustedDeviceName,
  });

  final bool onboardingComplete;
  final bool protectionEnabled;
  final bool biometricEnabled;
  final bool fakePinEnabled;
  final UnlockMethod unlockMethod;
  final int pinLength;
  final bool requirePinToOpen;
  final bool preventUninstall;
  final int lockDelaySeconds;
  final AppThemePreference themePreference;
  final SecurityProfile profile;
  final bool scheduleEnabled;
  final int scheduleStartMinutes;
  final int scheduleEndMinutes;
  final Set<int> scheduleDays;
  final bool trustedDeviceEnabled;
  final String? trustedDeviceAddress;
  final String? trustedDeviceName;

  ThemeMode get themeMode => switch (themePreference) {
    AppThemePreference.system => ThemeMode.system,
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
  };

  bool get hasTrustedDevice =>
      trustedDeviceEnabled &&
      trustedDeviceAddress != null &&
      trustedDeviceAddress!.isNotEmpty;

  String get pinLengthLabel => '$pinLength-digit PIN';

  /// Whether locking should be enforced at [now].
  ///
  /// A schedule with equal start and end times means all day.
  bool locksAt(DateTime now) {
    if (!scheduleEnabled) return true;
    if (scheduleDays.isEmpty) return false;

    final int today = now.weekday; // 1 = Monday ... 7 = Sunday
    final int previousDay = today == 1 ? 7 : today - 1;
    final int minutes = now.hour * 60 + now.minute;

    bool selected(int day) => scheduleDays.contains(day);

    if (scheduleStartMinutes == scheduleEndMinutes) {
      return selected(today);
    }
    if (scheduleStartMinutes < scheduleEndMinutes) {
      return selected(today) &&
          minutes >= scheduleStartMinutes &&
          minutes < scheduleEndMinutes;
    }
    // Overnight window, e.g. 22:00 - 07:00.
    return (selected(today) && minutes >= scheduleStartMinutes) ||
        (selected(previousDay) && minutes < scheduleEndMinutes);
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'onboardingComplete': onboardingComplete,
    'protectionEnabled': protectionEnabled,
    'biometricEnabled': biometricEnabled,
    'fakePinEnabled': fakePinEnabled,
    'unlockMethod': unlockMethod.name,
    'pinLength': pinLength,
    'requirePinToOpen': requirePinToOpen,
    'preventUninstall': preventUninstall,
    'lockDelaySeconds': lockDelaySeconds,
    'themePreference': themePreference.name,
    'profile': profile.name,
    'scheduleEnabled': scheduleEnabled,
    'scheduleStartMinutes': scheduleStartMinutes,
    'scheduleEndMinutes': scheduleEndMinutes,
    'scheduleDays': scheduleDays.toList()..sort(),
    'trustedDeviceEnabled': trustedDeviceEnabled,
    'trustedDeviceAddress': trustedDeviceAddress,
    'trustedDeviceName': trustedDeviceName,
  };

  factory AppSettings.fromMap(Map<dynamic, dynamic> map) {
    final Set<int> days =
        (map['scheduleDays'] as List<dynamic>? ??
                const <dynamic>[1, 2, 3, 4, 5, 6, 7])
            .map((dynamic value) => (value as num).toInt())
            .toSet();
    final int storedPinLength = (map['pinLength'] as num?)?.toInt() ??
        AppConstants.pinLength;

    return AppSettings(
      onboardingComplete: map['onboardingComplete'] as bool? ?? false,
      protectionEnabled: map['protectionEnabled'] as bool? ?? true,
      biometricEnabled: map['biometricEnabled'] as bool? ?? false,
      fakePinEnabled: map['fakePinEnabled'] as bool? ?? false,
      unlockMethod: UnlockMethod.values.firstWhere(
        (UnlockMethod value) => value.name == map['unlockMethod'],
        orElse: () => UnlockMethod.pin,
      ),
      pinLength: AppConstants.isValidPinLength(storedPinLength)
          ? storedPinLength
          : AppConstants.pinLength,
      requirePinToOpen: map['requirePinToOpen'] as bool? ?? true,
      preventUninstall: map['preventUninstall'] as bool? ?? true,
      lockDelaySeconds: (map['lockDelaySeconds'] as num?)?.toInt() ?? 15,
      themePreference: AppThemePreference.values.firstWhere(
        (AppThemePreference value) => value.name == map['themePreference'],
        orElse: () => AppThemePreference.system,
      ),
      profile: SecurityProfile.values.firstWhere(
        (SecurityProfile value) => value.name == map['profile'],
        orElse: () => SecurityProfile.home,
      ),
      scheduleEnabled: map['scheduleEnabled'] as bool? ?? false,
      scheduleStartMinutes:
          (map['scheduleStartMinutes'] as num?)?.toInt() ?? 22 * 60,
      scheduleEndMinutes:
          (map['scheduleEndMinutes'] as num?)?.toInt() ?? 7 * 60,
      scheduleDays: days,
      trustedDeviceEnabled: map['trustedDeviceEnabled'] as bool? ?? false,
      trustedDeviceAddress: map['trustedDeviceAddress'] as String?,
      trustedDeviceName: map['trustedDeviceName'] as String?,
    );
  }

  static const Object _unset = Object();

  AppSettings copyWith({
    bool? onboardingComplete,
    bool? protectionEnabled,
    bool? biometricEnabled,
    bool? fakePinEnabled,
    UnlockMethod? unlockMethod,
    int? pinLength,
    bool? requirePinToOpen,
    bool? preventUninstall,
    int? lockDelaySeconds,
    AppThemePreference? themePreference,
    SecurityProfile? profile,
    bool? scheduleEnabled,
    int? scheduleStartMinutes,
    int? scheduleEndMinutes,
    Set<int>? scheduleDays,
    bool? trustedDeviceEnabled,
    Object? trustedDeviceAddress = _unset,
    Object? trustedDeviceName = _unset,
  }) {
    return AppSettings(
      onboardingComplete: onboardingComplete ?? this.onboardingComplete,
      protectionEnabled: protectionEnabled ?? this.protectionEnabled,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      fakePinEnabled: fakePinEnabled ?? this.fakePinEnabled,
      unlockMethod: unlockMethod ?? this.unlockMethod,
      pinLength: pinLength ?? this.pinLength,
      requirePinToOpen: requirePinToOpen ?? this.requirePinToOpen,
      preventUninstall: preventUninstall ?? this.preventUninstall,
      lockDelaySeconds: lockDelaySeconds ?? this.lockDelaySeconds,
      themePreference: themePreference ?? this.themePreference,
      profile: profile ?? this.profile,
      scheduleEnabled: scheduleEnabled ?? this.scheduleEnabled,
      scheduleStartMinutes: scheduleStartMinutes ?? this.scheduleStartMinutes,
      scheduleEndMinutes: scheduleEndMinutes ?? this.scheduleEndMinutes,
      scheduleDays: scheduleDays ?? this.scheduleDays,
      trustedDeviceEnabled: trustedDeviceEnabled ?? this.trustedDeviceEnabled,
      trustedDeviceAddress: identical(trustedDeviceAddress, _unset)
          ? this.trustedDeviceAddress
          : trustedDeviceAddress as String?,
      trustedDeviceName: identical(trustedDeviceName, _unset)
          ? this.trustedDeviceName
          : trustedDeviceName as String?,
    );
  }

  AppSettings applyingProfile(SecurityProfile next) {
    return copyWith(
      profile: next,
      lockDelaySeconds: next.suggestedDelaySeconds,
    );
  }
}
