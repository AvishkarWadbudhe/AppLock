class PermissionStatus {
  const PermissionStatus({
    required this.usageAccess,
    required this.accessibility,
    required this.batteryOptimization,
    this.deviceAdmin = false,
    this.simulated = false,
  });

  final bool usageAccess;
  final bool accessibility;

  /// True when the app is exempt from battery optimization.
  final bool batteryOptimization;

  /// True when App Lock is an active device administrator, which makes it
  /// harder to uninstall.
  final bool deviceAdmin;
  final bool simulated;

  bool get coreReady => accessibility;

  bool get allGranted => usageAccess && accessibility && batteryOptimization;

  int get grantedCount =>
      (usageAccess ? 1 : 0) +
      (accessibility ? 1 : 0) +
      (batteryOptimization ? 1 : 0);

  factory PermissionStatus.simulatedGranted() => const PermissionStatus(
    usageAccess: true,
    accessibility: true,
    batteryOptimization: true,
    deviceAdmin: true,
    simulated: true,
  );
}
