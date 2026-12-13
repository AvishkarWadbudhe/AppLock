import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

enum SecurityEventType {
  unlockSuccess('unlock_success'),
  unlockFailed('unlock_failed'),
  decoyUnlock('decoy_unlock'),
  appLocked('app_locked'),
  appUnlocked('app_unlocked'),
  lockout('lockout'),
  configChanged('config_changed'),
  monitoringStarted('monitoring_started'),
  newApps('new_apps'),
  recoveryUsed('recovery_used'),
  pinChanged('pin_changed'),
  uninstallBlocked('uninstall_blocked'),
  permissionLost('permission_lost'),
  protectionPaused('protection_paused'),
  protectionResumed('protection_resumed');

  const SecurityEventType(this.value);

  final String value;

  static SecurityEventType fromValue(String value) {
    return SecurityEventType.values.firstWhere(
      (SecurityEventType type) => type.value == value,
      orElse: () => SecurityEventType.configChanged,
    );
  }

  String get title => switch (this) {
    SecurityEventType.unlockSuccess => 'App unlocked',
    SecurityEventType.unlockFailed => 'Incorrect PIN attempt',
    SecurityEventType.decoyUnlock => 'Decoy PIN entered',
    SecurityEventType.appLocked => 'App protected',
    SecurityEventType.appUnlocked => 'App unprotected',
    SecurityEventType.lockout => 'Temporary lockout',
    SecurityEventType.configChanged => 'Settings updated',
    SecurityEventType.monitoringStarted => 'Monitoring started',
    SecurityEventType.newApps => 'New apps detected',
    SecurityEventType.recoveryUsed => 'PIN recovered',
    SecurityEventType.pinChanged => 'PIN changed',
    SecurityEventType.uninstallBlocked => 'Uninstall blocked',
    SecurityEventType.permissionLost => 'Permission missing',
    SecurityEventType.protectionPaused => 'Protection paused',
    SecurityEventType.protectionResumed => 'Protection resumed',
  };

  IconData get icon => switch (this) {
    SecurityEventType.unlockSuccess => Icons.lock_open_rounded,
    SecurityEventType.unlockFailed => Icons.pin_outlined,
    SecurityEventType.decoyUnlock => Icons.visibility_off_rounded,
    SecurityEventType.appLocked => Icons.lock_rounded,
    SecurityEventType.appUnlocked => Icons.lock_open_rounded,
    SecurityEventType.lockout => Icons.timer_rounded,
    SecurityEventType.configChanged => Icons.tune_rounded,
    SecurityEventType.monitoringStarted => Icons.shield_rounded,
    SecurityEventType.newApps => Icons.new_releases_rounded,
    SecurityEventType.recoveryUsed => Icons.key_rounded,
    SecurityEventType.pinChanged => Icons.password_rounded,
    SecurityEventType.uninstallBlocked => Icons.block_rounded,
    SecurityEventType.permissionLost => Icons.warning_amber_rounded,
    SecurityEventType.protectionPaused => Icons.pause_circle_rounded,
    SecurityEventType.protectionResumed => Icons.play_circle_rounded,
  };

  Color get color => switch (this) {
    SecurityEventType.unlockSuccess => AppColors.success,
    SecurityEventType.unlockFailed => AppColors.warning,
    SecurityEventType.decoyUnlock => AppColors.violet,
    SecurityEventType.appLocked => AppColors.blue,
    SecurityEventType.appUnlocked => AppColors.lightMuted,
    SecurityEventType.lockout => AppColors.danger,
    SecurityEventType.configChanged => AppColors.indigo,
    SecurityEventType.monitoringStarted => AppColors.success,
    SecurityEventType.newApps => AppColors.violet,
    SecurityEventType.recoveryUsed => AppColors.warning,
    SecurityEventType.pinChanged => AppColors.indigo,
    SecurityEventType.uninstallBlocked => AppColors.danger,
    SecurityEventType.permissionLost => AppColors.danger,
    SecurityEventType.protectionPaused => AppColors.warning,
    SecurityEventType.protectionResumed => AppColors.success,
  };

  bool get isAlert =>
      this == SecurityEventType.unlockFailed ||
      this == SecurityEventType.decoyUnlock ||
      this == SecurityEventType.lockout ||
      this == SecurityEventType.uninstallBlocked ||
      this == SecurityEventType.permissionLost;

  bool get isAuth =>
      this == SecurityEventType.unlockSuccess ||
      this == SecurityEventType.unlockFailed ||
      this == SecurityEventType.decoyUnlock ||
      this == SecurityEventType.recoveryUsed ||
      this == SecurityEventType.pinChanged;
}

class SecurityEvent {
  const SecurityEvent({
    required this.id,
    required this.type,
    required this.timestamp,
    this.packageName,
    this.appLabel,
    this.details,
  });

  final String id;
  final SecurityEventType type;
  final DateTime timestamp;
  final String? packageName;
  final String? appLabel;
  final String? details;

  /// Display name of the app this event belongs to, when one is known.
  String? get appName {
    final String? label = appLabel?.trim();
    if (label != null && label.isNotEmpty) return label;
    final String? packageId = packageName?.trim();
    if (packageId != null && packageId.isNotEmpty) return packageId;
    return null;
  }

  /// Title that names the app for events that happen inside a specific app.
  String get displayTitle {
    final String? name = appName;
    if (name == null) return type.title;
    return switch (type) {
      SecurityEventType.unlockSuccess => '$name unlocked',
      SecurityEventType.unlockFailed => 'Incorrect PIN for $name',
      SecurityEventType.decoyUnlock => 'Decoy PIN for $name',
      SecurityEventType.lockout => 'Locked out of $name',
      SecurityEventType.recoveryUsed => 'Recovery used for $name',
      SecurityEventType.uninstallBlocked => 'Uninstall blocked for $name',
      _ => type.title,
    };
  }

  String get subtitle {
    if (details != null && details!.trim().isNotEmpty) return details!;
    return appName ?? type.title;
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'type': type.value,
    'timestamp': timestamp.millisecondsSinceEpoch,
    'packageName': packageName,
    'appLabel': appLabel,
    'details': details,
  };

  factory SecurityEvent.fromMap(Map<dynamic, dynamic> map) {
    return SecurityEvent(
      id:
          map['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      type: SecurityEventType.fromValue(map['type'] as String? ?? ''),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (map['timestamp'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      ),
      packageName: map['packageName'] as String?,
      appLabel: map['appLabel'] as String?,
      details: map['details'] as String?,
    );
  }

  factory SecurityEvent.create({
    required SecurityEventType type,
    String? packageName,
    String? appLabel,
    String? details,
    DateTime? timestamp,
  }) {
    final DateTime now = timestamp ?? DateTime.now();
    return SecurityEvent(
      id: '${now.millisecondsSinceEpoch}_${type.value}',
      type: type,
      timestamp: now,
      packageName: packageName,
      appLabel: appLabel,
      details: details,
    );
  }
}
