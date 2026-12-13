/// Global constants shared by the Flutter and native layers.
class AppConstants {
  const AppConstants._();

  static const String appName = 'App Lock';
  static const String appTagline =
      'Private, on-device protection for the apps that matter.';

  static const String nativeChannel = 'com.project.avi.applock/native';
  static const String lockChannel = 'com.project.avi.applock/lock';

  /// Default number of digits in a PIN.
  static const int pinLength = 4;

  /// PIN lengths the user can choose from.
  static const List<int> pinLengthOptions = <int>[4, 6];

  /// Whether [length] is a supported PIN length.
  static bool isValidPinLength(int length) => pinLengthOptions.contains(length);

  /// Failed attempts before a temporary lockout.
  static const int maxAttempts = 5;

  /// Base lockout duration. It grows with repeated lockouts.
  static const int lockoutSeconds = 30;

  static const int recoveryCodeGroups = 4;
  static const int recoveryGroupLength = 4;

  static const String prefsName = 'applock_prefs';
  static const String lockedPackageExtra = 'locked_package';
}
