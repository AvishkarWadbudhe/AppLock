import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_constants.dart';
import '../../features/app_management/domain/app_info.dart';
import '../../features/app_management/domain/locked_app.dart';
import '../../features/security_logs/domain/security_event.dart';
import '../../features/settings/domain/app_settings.dart';
import 'native_models.dart';
import 'permission_status.dart';

/// Bridge to the Kotlin layer.
///
/// Every call degrades gracefully when the native implementation is not
/// available (desktop previews, widget tests, web).
class NativeBridge {
  NativeBridge._();

  static final NativeBridge instance = NativeBridge._();

  static const MethodChannel _channel = MethodChannel(
    AppConstants.nativeChannel,
  );

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> _invoke<T>(String method, [dynamic arguments]) async {
    if (!isAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('NativeBridge.$method failed: ${error.message}');
      return null;
    }
  }

  Future<List<AppInfo>> getInstalledApps() async {
    if (!isAndroid) return _demoApps;

    final List<dynamic>? result = await _invoke<List<dynamic>>(
      'getInstalledApps',
    );
    if (result == null) return _demoApps;

    final List<AppInfo> apps = <AppInfo>[];
    for (final dynamic item in result) {
      if (item is! Map) continue;
      apps.add(
        AppInfo(
          packageName: item['packageName'] as String? ?? '',
          label: item['label'] as String? ?? 'Unknown app',
          isSystem: item['isSystem'] as bool? ?? false,
          isWork: item['isWork'] as bool? ?? false,
          icon: _asBytes(item['icon']),
        ),
      );
    }
    apps.sort(
      (AppInfo a, AppInfo b) =>
          a.label.toLowerCase().compareTo(b.label.toLowerCase()),
    );
    return apps;
  }

  Future<PermissionStatus> getPermissionStatus() async {
    final Map<dynamic, dynamic>? result = await _invoke<Map<dynamic, dynamic>>(
      'getPermissionStatus',
    );
    if (result == null) return PermissionStatus.simulatedGranted();

    return PermissionStatus(
      usageAccess: result['usageAccess'] as bool? ?? false,
      accessibility: result['accessibility'] as bool? ?? false,
      batteryOptimization: result['batteryOptimization'] as bool? ?? false,
      deviceAdmin: result['deviceAdmin'] as bool? ?? false,
    );
  }

  Future<void> openUsageAccessSettings() =>
      _invoke<void>('openUsageAccessSettings');

  Future<void> openAccessibilitySettings() =>
      _invoke<void>('openAccessibilitySettings');

  Future<void> openBatteryOptimizationSettings() =>
      _invoke<void>('openBatteryOptimizationSettings');

  Future<void> requestBatteryOptimizationExemption() =>
      _invoke<void>('requestBatteryOptimizationExemption');

  Future<void> openAppSettings([String? packageName]) => _invoke<void>(
    'openAppSettings',
    <String, dynamic>{'packageName': packageName},
  );

  Future<void> syncLockConfig(
    AppSettings settings,
    List<LockedApp> lockedApps,
  ) async {
    await _invoke<void>('updateLockConfig', <String, dynamic>{
      'enabled': settings.protectionEnabled,
      'delayMs': settings.lockDelaySeconds * 1000,
      'lockedPackages': lockedApps
          .map((LockedApp app) => app.packageName)
          .where((String value) => value.isNotEmpty)
          .toList(),
      'lockedLabels': lockedApps
          .map((LockedApp app) => app.label)
          .where((String value) => value.isNotEmpty)
          .toList(),
      'appLabel': AppConstants.appName,
      'preventUninstall': settings.preventUninstall,
      'scheduleEnabled': settings.scheduleEnabled,
      'scheduleStart': settings.scheduleStartMinutes,
      'scheduleEnd': settings.scheduleEndMinutes,
      'scheduleDays': settings.scheduleDays.toList()..sort(),
      'trustedDeviceEnabled': settings.hasTrustedDevice,
      'trustedDeviceAddress': settings.trustedDeviceAddress,
      'biometricEnabled': settings.biometricEnabled,
      'fakePinEnabled': settings.fakePinEnabled,
      'unlockMethod': settings.unlockMethod.name,
      'pinLength': settings.pinLength,
    });
  }

  Future<bool> isDeviceAdminActive() async {
    final bool? result = await _invoke<bool>('isDeviceAdminActive');
    return result ?? false;
  }

  Future<void> requestDeviceAdmin() => _invoke<void>('requestDeviceAdmin');

  Future<void> removeDeviceAdmin() => _invoke<void>('removeDeviceAdmin');

  Future<List<SecurityEvent>> getSecurityEvents() async {
    final List<dynamic>? result = await _invoke<List<dynamic>>(
      'getSecurityEvents',
    );
    if (result == null) return const <SecurityEvent>[];

    final List<SecurityEvent> events = result
        .whereType<Map<dynamic, dynamic>>()
        .map(SecurityEvent.fromMap)
        .toList();
    events.sort(
      (SecurityEvent a, SecurityEvent b) => b.timestamp.compareTo(a.timestamp),
    );
    return events;
  }

  Future<void> addSecurityEvent(SecurityEvent event) async {
    await _invoke<void>('addSecurityEvent', <String, dynamic>{
      'type': event.type.value,
      'packageName': event.packageName,
      'appLabel': event.appLabel,
      'details': event.details,
    });
  }

  Future<void> clearSecurityEvents() => _invoke<void>('clearSecurityEvents');

  Future<List<PairedDevice>> getPairedDevices() async {
    final List<dynamic>? result = await _invoke<List<dynamic>>(
      'getPairedDevices',
    );
    if (result == null) return const <PairedDevice>[];
    return result
        .whereType<Map<dynamic, dynamic>>()
        .map(PairedDevice.fromMap)
        .where((PairedDevice device) => device.address.isNotEmpty)
        .toList();
  }

  // ---------------------------------------------------------------------------
  // App Lock's own gate
  // ---------------------------------------------------------------------------

  Future<AttemptState> getAppAttemptState() async {
    final Map<dynamic, dynamic>? result = await _invoke<Map<dynamic, dynamic>>(
      'getAttemptState',
    );
    return AttemptState.fromMap(result);
  }

  Future<AttemptState> recordAppFailedAttempt() async {
    final Map<dynamic, dynamic>? result = await _invoke<Map<dynamic, dynamic>>(
      'recordFailedAttempt',
    );
    if (result == null) {
      return const AttemptState(failedAttempts: 1, lockoutRemainingMs: 0);
    }
    return AttemptState.fromMap(result);
  }

  Future<void> resetAppAttempts() => _invoke<void>('resetFailedAttempts');

  // ---------------------------------------------------------------------------
  // Lock activity channel
  // ---------------------------------------------------------------------------

  static const MethodChannel _lockChannel = MethodChannel(
    AppConstants.lockChannel,
  );

  Future<Map<dynamic, dynamic>?> getLockRequest() async {
    try {
      return await _lockChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getLockRequest',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> unlockProtectedApp() async {
    try {
      await _lockChannel.invokeMethod<void>('unlock');
    } catch (_) {
      // Preview mode: nothing to finish.
    }
  }

  Future<AttemptState> recordFailedAttempt() async {
    try {
      final Map<dynamic, dynamic>? result = await _lockChannel
          .invokeMethod<Map<dynamic, dynamic>>('recordFailedAttempt');
      return AttemptState.fromMap(result);
    } catch (_) {
      return const AttemptState(failedAttempts: 1, lockoutRemainingMs: 0);
    }
  }

  Future<void> resetFailedAttempts() async {
    try {
      await _lockChannel.invokeMethod<void>('resetFailedAttempts');
    } catch (_) {
      // Ignored.
    }
  }

  Future<AttemptState> getAttemptState() async {
    try {
      final Map<dynamic, dynamic>? result = await _lockChannel
          .invokeMethod<Map<dynamic, dynamic>>('getAttemptState');
      return AttemptState.fromMap(result);
    } catch (_) {
      return const AttemptState(failedAttempts: 0, lockoutRemainingMs: 0);
    }
  }

  Future<void> logDecoyAttempt(String packageName, String appLabel) async {
    try {
      await _lockChannel.invokeMethod<void>(
        'logDecoyAttempt',
        <String, dynamic>{'packageName': packageName, 'appLabel': appLabel},
      );
    } catch (_) {
      // Ignored.
    }
  }

  Future<void> logLockEvent(
    SecurityEventType type, {
    String? packageName,
    String? appLabel,
    String? details,
  }) async {
    try {
      await _lockChannel.invokeMethod<void>('logEvent', <String, dynamic>{
        'type': type.value,
        'packageName': packageName,
        'appLabel': appLabel,
        'details': details,
      });
    } catch (_) {
      // Ignored.
    }
  }

  static Uint8List? _asBytes(dynamic value) {
    if (value is Uint8List) return value;
    if (value is List<int>) return Uint8List.fromList(value);
    if (value is List<dynamic>) {
      return Uint8List.fromList(value.cast<int>());
    }
    return null;
  }

  static const List<AppInfo> _demoApps = <AppInfo>[
    AppInfo(packageName: 'com.demo.instagram', label: 'Instagram'),
    AppInfo(packageName: 'com.demo.whatsapp', label: 'WhatsApp'),
    AppInfo(packageName: 'com.demo.gallery', label: 'Gallery'),
    AppInfo(packageName: 'com.demo.bank', label: 'Samsung Wallet'),
    AppInfo(packageName: 'com.demo.gmail', label: 'Gmail'),
    AppInfo(packageName: 'com.demo.photos', label: 'Photos'),
    AppInfo(packageName: 'com.demo.messages', label: 'Messages'),
    AppInfo(packageName: 'com.demo.notes', label: 'Samsung Notes'),
    AppInfo(packageName: 'com.demo.workmail', label: 'Work Mail', isWork: true),
    AppInfo(packageName: 'com.demo.drive', label: 'Drive'),
    AppInfo(packageName: 'com.demo.music', label: 'Music'),
    AppInfo(packageName: 'com.demo.camera', label: 'Camera', isSystem: true),
    AppInfo(
      packageName: 'com.demo.settings',
      label: 'Settings',
      isSystem: true,
    ),
    AppInfo(packageName: 'com.demo.system', label: 'System UI', isSystem: true),
  ];
}
