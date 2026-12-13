# App Lock

A complete, Samsung One UI inspired App Lock for Android, built with Flutter
for the interface and Kotlin for app detection and security.

## Features

- **PIN or pattern protection** with selectable 4-digit or 6-digit PINs and a
  salted PBKDF2-HMAC-SHA256 hash stored in secure storage (Android Keystore
  backed).
- **Biometric unlock** through `BiometricPrompt`, with the PIN or pattern always
  available as a fallback.
- **Protected app picker** with icons, search, filters (locked / system / work /
  new), per-app toggles, lock-all and unlock-all actions.
- **Foreground app detection** via an AccessibilityService. The service only
  reads the foreground package name; window text is inspected solely for
  installer/Settings uninstall confirmations, never for regular apps.
- **App entry authentication** that asks for the PIN, pattern, or biometric
  before App Lock itself opens, with the same relock delay as protected apps.
- **Uninstall protection** using a device administrator for App Lock itself and
  accessibility interception of uninstall prompts for protected apps.
- **Add-only lock screen** hosted in a dedicated Flutter engine and Activity.
  The credential is verified inside Flutter; Kotlin never decides on its own
  whether a PIN or pattern is correct.
- **Work-profile apps** are listed when the device policy allows it, using
  `LauncherApps` and `UserManager`.
- **Relock delay** after leaving a protected app, plus re-arming after screen
  off and device restart.
- **Failed-attempt throttling** with escalating temporary lockouts and native
  intruder logging.
- **Decoy PIN** that opens a working calculator while logging a decoy attempt
  (available when the unlock method is PIN).
- **Recovery code** generated during setup that can reset a forgotten PIN or
  pattern.
- **Automation**: time-based protection schedules (including overnight windows)
  and trusted Bluetooth devices that bypass locking while connected.
- **Security profiles** (Home / Work / Public) with sensible relock defaults.
- **Activity timeline** for unlocks, failures, lockouts, configuration changes,
  and monitoring events.
- **Permission dashboard** for Accessibility, Usage Access, and battery
  optimization, with recovery guidance.
- **Light / dark / system themes** and a responsive, One UI inspired layout.

On desktop, the app runs with simulated permissions and demo apps so the UI can
be explored without an Android device.

## Getting started

```bash
flutter pub get
flutter run
```

For an Android release APK:

```bash
flutter build apk --release
```

The project is configured for `compileSdk = 37` because
`permission_handler_android` requires it. `minSdk` follows the Flutter default
(24). If Gradle cannot find Java, point it at Android Studio's bundled JDK:

```bash
export JAVA_HOME=/path/to/android-studio/jbr
flutter build apk --release
```

## Android setup after install

1. Open the app and complete onboarding (PIN or pattern, recovery code, optional
   biometrics).
2. On the Permissions screen:
   - Enable **Accessibility** for *App Lock protection*. This is required for
     foreground detection and uninstall interception.
   - Enable **Uninstall protection** and confirm the device administrator
     prompt. This stops App Lock from being removed.
   - Enable **Usage access** (recommended).
   - Allow **battery optimization exemption** (recommended).
3. Pick apps to protect from the **Apps** tab.
4. Optionally configure schedules, trusted devices, and a decoy PIN in
   **Settings**.

## Architecture

```
lib/
  core/                  theme, security helpers, widgets, constants
  features/
    onboarding/          welcome, unlock method, recovery, biometrics, permissions
    authentication/      lock screen, pattern/PIN unlock, calculator decoy, preview
    app_management/      installed app picker and locked-app state
    security_logs/       activity timeline
    settings/            settings, permissions, automation, unlock-method tools
    dashboard/           home shell and dashboard
  providers/             Riverpod controllers and repositories
  services/
    native_bridge/       MethodChannel contracts
    storage/             Hive persistence for non-secret configuration
  main.dart              app bootstrap
  lock_main.dart         entrypoint for the lock engine
android/app/src/main/kotlin/com/project/avi/applock/
  MainActivity.kt             native channel, app list, permissions, Bluetooth
  LockActivity.kt             host for the lock-screen Flutter engine
  LockAccessibilityService.kt foreground detection and schedule/bypass logic
  AppDeviceAdminReceiver.kt   device administrator for uninstall protection
  AppPrefs.kt                 shared config and failed-attempt state
  EventStore.kt               JSON activity log in SharedPreferences
  IconLoader.kt               launcher icons as PNG bytes
  AppResolver.kt              work-profile labels and icons
  BootReceiver.kt             restart handling and re-arming protection
```

Flutter owns UI, navigation, configuration, logs, and credential verification.
Kotlin owns installed-app discovery, foreground monitoring, Android
permissions, background lifecycle, and the system integration.

## Notes

- All data stays on the device. There are no accounts, cloud calls, analytics,
  or ads.
- The accessibility service can retrieve window content, but only inspects the
  active window when an installer or Settings uninstall confirmation appears.
  All other events use the foreground package name alone.
- Device admin is the only way Android lets an app resist its own removal; the
  accessibility interception is a best-effort extra layer for protected apps.
- The lock Activity uses `FLAG_SECURE` and is excluded from recents.
- Trusted-device detection checks currently connected Bluetooth profiles; it
  does not use location.

## Tests

```bash
flutter analyze
flutter test
```

Unit tests cover PIN and pattern hashing, pattern validation, recovery-code
normalization, and schedule evaluation (including overnight windows and
DST-safe day selection).
