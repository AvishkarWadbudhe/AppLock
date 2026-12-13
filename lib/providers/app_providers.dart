import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/app_management/data/app_repository.dart';
import '../features/app_management/domain/app_info.dart';
import '../features/app_management/domain/locked_app.dart';
import '../core/security/secure_store.dart';
import '../core/security/self_lock_session.dart';
import '../features/security_logs/data/security_log_repository.dart';
import '../features/security_logs/domain/security_event.dart';
import '../features/settings/domain/app_settings.dart';
import '../services/native_bridge/native_bridge.dart';
import '../services/native_bridge/permission_status.dart';
import '../services/storage/app_storage.dart';

/// Overridden in `main()` after Hive has been initialized.
final Provider<AppStorage> appStorageProvider = Provider<AppStorage>(
  (Ref ref) => throw StateError('appStorageProvider was not overridden'),
);

final Provider<NativeBridge> nativeBridgeProvider = Provider<NativeBridge>(
  (Ref ref) => NativeBridge.instance,
);

final Provider<SecurityLogRepository> securityLogRepositoryProvider =
    Provider<SecurityLogRepository>(
      (Ref ref) =>
          SecurityLogRepository(bridge: ref.watch(nativeBridgeProvider)),
    );

final Provider<AppRepository> appRepositoryProvider = Provider<AppRepository>(
  (Ref ref) => AppRepository(
    ref.watch(appStorageProvider),
    bridge: ref.watch(nativeBridgeProvider),
  ),
);

final FutureProvider<List<SecurityEvent>> securityEventsProvider =
    FutureProvider.autoDispose<List<SecurityEvent>>(
      (Ref ref) => ref.watch(securityLogRepositoryProvider).fetch(),
    );

final FutureProvider<PermissionStatus> permissionsProvider =
    FutureProvider.autoDispose<PermissionStatus>(
      (Ref ref) => ref.watch(nativeBridgeProvider).getPermissionStatus(),
    );

final FutureProvider<AppsSnapshot> appsSnapshotProvider =
    FutureProvider<AppsSnapshot>((Ref ref) async {
      final AppsSnapshot snapshot = await ref
          .watch(appRepositoryProvider)
          .load();
      if (snapshot.newCount > 0) {
        await ref
            .read(securityLogRepositoryProvider)
            .add(
              SecurityEvent.create(
                type: SecurityEventType.newApps,
                details: snapshot.newCount == 1
                    ? '1 newly installed app found'
                    : '${snapshot.newCount} newly installed apps found',
              ),
            );
      }
      return snapshot;
    });

class SettingsController extends Notifier<AppSettings> {
  AppStorage get _storage => ref.read(appStorageProvider);

  @override
  AppSettings build() => ref.watch(appStorageProvider).loadSettings();

  Future<void> _commit(
    AppSettings next, {
    SecurityEventType? event,
    String? details,
    String? packageName,
    String? appLabel,
    bool log = true,
  }) async {
    state = next;
    await _storage.saveSettings(next);
    await syncNative();
    if (log && event != null) {
      await _log(
        event,
        details: details,
        packageName: packageName,
        appLabel: appLabel,
      );
    }
  }

  Future<void> _log(
    SecurityEventType type, {
    String? details,
    String? packageName,
    String? appLabel,
  }) async {
    await ref
        .read(securityLogRepositoryProvider)
        .add(
          SecurityEvent.create(
            type: type,
            details: details,
            packageName: packageName,
            appLabel: appLabel,
          ),
        );
    ref.invalidate(securityEventsProvider);
  }

  Future<void> syncNative() async {
    final List<LockedApp> apps = _storage.loadLockedApps();
    await ref.read(nativeBridgeProvider).syncLockConfig(state, apps);
  }

  Future<void> completeOnboarding() async {
    await _commit(
      state.copyWith(onboardingComplete: true, protectionEnabled: true),
      event: SecurityEventType.monitoringStarted,
      details: 'App Lock is ready',
    );
  }

  Future<void> setProtectionEnabled(bool enabled) async {
    await _commit(
      state.copyWith(protectionEnabled: enabled),
      event: enabled
          ? SecurityEventType.protectionResumed
          : SecurityEventType.protectionPaused,
      details: enabled ? 'App protection enabled' : 'App protection paused',
    );
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _commit(
      state.copyWith(biometricEnabled: enabled),
      event: SecurityEventType.configChanged,
      details: enabled ? 'Biometric unlock enabled' : 'Biometric unlock off',
    );
  }

  Future<void> setFakePinEnabled(bool enabled) async {
    await _commit(
      state.copyWith(fakePinEnabled: enabled),
      event: SecurityEventType.configChanged,
      details: enabled ? 'Decoy PIN enabled' : 'Decoy PIN disabled',
    );
  }

  Future<void> setUnlockMethod(
    UnlockMethod method, {
    int? pinLength,
  }) async {
    final bool decoyRemoved =
        method == UnlockMethod.pattern && state.fakePinEnabled;
    if (decoyRemoved) {
      await SecureStore.instance.removeFakePin();
    }
    final String lengthSuffix =
        method == UnlockMethod.pin && pinLength != null
        ? ' ($pinLength digits)'
        : '';
    await _commit(
      state.copyWith(
        unlockMethod: method,
        pinLength: pinLength,
        fakePinEnabled: method == UnlockMethod.pattern
            ? false
            : state.fakePinEnabled,
      ),
      event: SecurityEventType.configChanged,
      details:
          'Unlock method set to ${method.label.toLowerCase()}$lengthSuffix',
    );
  }

  Future<void> setPinLength(int length) async {
    await _commit(
      state.copyWith(pinLength: length),
      event: SecurityEventType.configChanged,
      details: 'PIN length set to $length digits',
    );
  }

  Future<void> setRequirePinToOpen(bool enabled) async {
    // Keep the current session open so turning the option on does not slam the
    // gate shut while the user is still in Settings.
    if (!enabled) SelfLockSession.instance.markUnlocked();
    await _commit(
      state.copyWith(requirePinToOpen: enabled),
      event: SecurityEventType.configChanged,
      details: enabled
          ? 'App Lock now requires the unlock credential to open'
          : 'App Lock opens without a credential',
    );
  }

  Future<void> setPreventUninstall(bool enabled) async {
    await _commit(
      state.copyWith(preventUninstall: enabled),
      event: SecurityEventType.configChanged,
      details: enabled ? 'Uninstall protection enabled' : 'Uninstall protection disabled',
    );
  }

  Future<void> setThemePreference(AppThemePreference preference) async {
    await _commit(state.copyWith(themePreference: preference), log: false);
  }

  Future<void> setLockDelay(int seconds) async {
    await _commit(
      state.copyWith(
        lockDelaySeconds: seconds,
        profile: SecurityProfile.custom,
      ),
      event: SecurityEventType.configChanged,
      details: 'Relock delay set to ${seconds}s',
    );
  }

  Future<void> applyProfile(SecurityProfile profile) async {
    await _commit(
      state.applyingProfile(profile),
      event: SecurityEventType.configChanged,
      details: '${profile.label} profile applied',
    );
  }

  Future<void> setSchedule({
    required bool enabled,
    int? startMinutes,
    int? endMinutes,
    Set<int>? days,
  }) async {
    await _commit(
      state.copyWith(
        scheduleEnabled: enabled,
        scheduleStartMinutes: startMinutes,
        scheduleEndMinutes: endMinutes,
        scheduleDays: days,
        profile: SecurityProfile.custom,
      ),
      event: SecurityEventType.configChanged,
      details: enabled ? 'Protection schedule updated' : 'Schedule disabled',
    );
  }

  Future<void> setTrustedDevice({
    required bool enabled,
    String? address,
    String? name,
  }) async {
    AppSettings next;
    if (address != null) {
      next = state.copyWith(
        trustedDeviceEnabled: enabled,
        trustedDeviceAddress: address,
        trustedDeviceName: name,
        profile: SecurityProfile.custom,
      );
    } else {
      next = state.copyWith(trustedDeviceEnabled: enabled);
    }
    await _commit(
      next,
      event: SecurityEventType.configChanged,
      details: enabled
          ? 'Trusted device: ${name ?? address ?? 'selected'}'
          : 'Trusted device bypass disabled',
    );
  }

  Future<void> resetAfterPinChange() async {
    await _log(
      SecurityEventType.pinChanged,
      details: 'Unlock credential and recovery code updated',
    );
  }

  Future<void> resetAppLock() async {
    await SecureStore.instance.clearSecrets();
    await _storage.resetLocalData();
    await ref.read(securityLogRepositoryProvider).clear();
    SelfLockSession.instance.reset();
    state = const AppSettings();
    await syncNative();
    ref.invalidate(lockedAppsProvider);
    ref.invalidate(securityEventsProvider);
  }
}

final NotifierProvider<SettingsController, AppSettings>
settingsControllerProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

class LockedAppsController extends Notifier<List<LockedApp>> {
  AppStorage get _storage => ref.read(appStorageProvider);

  @override
  List<LockedApp> build() {
    return ref.watch(appStorageProvider).loadLockedApps();
  }

  bool isLocked(String packageName) =>
      state.any((LockedApp app) => app.packageName == packageName);

  Future<void> _commit(List<LockedApp> apps) async {
    apps.sort(
      (LockedApp a, LockedApp b) =>
          a.label.toLowerCase().compareTo(b.label.toLowerCase()),
    );
    state = List<LockedApp>.unmodifiable(apps);
    await _storage.saveLockedApps(apps);
    await ref
        .read(nativeBridgeProvider)
        .syncLockConfig(ref.read(settingsControllerProvider), state);
  }

  Future<void> _log(
    SecurityEventType type, {
    required String label,
    required String packageName,
    String? details,
  }) async {
    await ref
        .read(securityLogRepositoryProvider)
        .add(
          SecurityEvent.create(
            type: type,
            appLabel: label,
            packageName: packageName,
            details: details ?? label,
          ),
        );
    ref.invalidate(securityEventsProvider);
  }

  Future<void> setLocked({
    required String packageName,
    required String label,
    required bool locked,
  }) async {
    if (packageName.isEmpty) return;
    final List<LockedApp> next = List<LockedApp>.from(state);
    final int index = next.indexWhere(
      (LockedApp app) => app.packageName == packageName,
    );

    if (locked) {
      if (index != -1) return;
      next.add(
        LockedApp(
          packageName: packageName,
          label: label,
          lockedAt: DateTime.now(),
        ),
      );
    } else {
      if (index == -1) return;
      next.removeAt(index);
    }
    await _commit(next);
    await _log(
      locked ? SecurityEventType.appLocked : SecurityEventType.appUnlocked,
      label: label,
      packageName: packageName,
      details: locked ? '$label is now protected' : '$label is unprotected',
    );
  }

  Future<void> lockAll(List<AppInfo> apps) async {
    final Set<String> existing = state
        .map((LockedApp app) => app.packageName)
        .toSet();
    final List<LockedApp> next = List<LockedApp>.from(state);
    int added = 0;
    for (final AppInfo app in apps) {
      if (app.packageName.isEmpty || existing.contains(app.packageName)) {
        continue;
      }
      next.add(
        LockedApp(
          packageName: app.packageName,
          label: app.label,
          lockedAt: DateTime.now(),
        ),
      );
      added++;
    }
    if (added == 0) return;
    await _commit(next);
    await _log(
      SecurityEventType.appLocked,
      label: 'All apps',
      packageName: '',
      details: added == 1 ? '1 app protected' : '$added apps protected',
    );
  }

  Future<void> unlockAll() async {
    if (state.isEmpty) return;
    final int count = state.length;
    await _commit(<LockedApp>[]);
    await _log(
      SecurityEventType.appUnlocked,
      label: 'All apps',
      packageName: '',
      details: count == 1 ? '1 app unprotected' : '$count apps unprotected',
    );
  }
}

final NotifierProvider<LockedAppsController, List<LockedApp>>
lockedAppsProvider = NotifierProvider<LockedAppsController, List<LockedApp>>(
  LockedAppsController.new,
);
