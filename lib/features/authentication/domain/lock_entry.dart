import 'dart:typed_data';

import '../../../core/constants/app_constants.dart';
import '../../settings/domain/app_settings.dart';

class LockEntry {
  const LockEntry({
    required this.packageName,
    required this.appLabel,
    this.icon,
    this.biometricEnabled = false,
    this.fakePinEnabled = false,
    this.unlockMethod = UnlockMethod.pin,
    this.pinLength = AppConstants.pinLength,
  });

  final String packageName;
  final String appLabel;
  final Uint8List? icon;
  final bool biometricEnabled;
  final bool fakePinEnabled;
  final UnlockMethod unlockMethod;
  final int pinLength;

  factory LockEntry.fromMap(Map<dynamic, dynamic> map) {
    final dynamic rawIcon = map['icon'];
    Uint8List? icon;
    if (rawIcon is Uint8List) {
      icon = rawIcon;
    } else if (rawIcon is List<int>) {
      icon = Uint8List.fromList(rawIcon);
    }
    final int storedPinLength =
        (map['pinLength'] as num?)?.toInt() ?? AppConstants.pinLength;

    return LockEntry(
      packageName: map['packageName'] as String? ?? '',
      appLabel: map['appLabel'] as String? ?? 'Protected app',
      icon: icon,
      biometricEnabled: map['biometricEnabled'] as bool? ?? false,
      fakePinEnabled: map['fakePinEnabled'] as bool? ?? false,
      unlockMethod: UnlockMethod.values.firstWhere(
        (UnlockMethod value) => value.name == map['unlockMethod'],
        orElse: () => UnlockMethod.pin,
      ),
      pinLength: AppConstants.isValidPinLength(storedPinLength)
          ? storedPinLength
          : AppConstants.pinLength,
    );
  }

  factory LockEntry.preview({
    String appLabel = 'Photos',
    bool biometricEnabled = false,
    bool fakePinEnabled = false,
    UnlockMethod unlockMethod = UnlockMethod.pin,
    int pinLength = AppConstants.pinLength,
  }) {
    return LockEntry(
      packageName: 'com.demo.photos',
      appLabel: appLabel,
      biometricEnabled: biometricEnabled,
      fakePinEnabled: fakePinEnabled,
      unlockMethod: unlockMethod,
      pinLength: pinLength,
    );
  }
}
