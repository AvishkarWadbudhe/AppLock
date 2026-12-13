import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/self_lock_session.dart';
import '../../../providers/app_providers.dart';
import '../../settings/domain/app_settings.dart';
import '../domain/lock_entry.dart';
import 'lock_screen.dart';

/// Covers the whole app with the unlock screen until the credential is
/// verified.
///
/// This is mounted above the navigator so the gate also covers pushed routes
/// such as Settings. Every cold launch starts locked; once unlocked, the app
/// stays open until it has been in the background for the configured relock
/// delay.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        // The app really left the foreground. Short-lived system overlays
        // (notification shade, permission dialogs, biometric prompts) only
        // report `inactive`, so they do not start the relock countdown.
        SelfLockSession.instance.markLeft();
      case AppLifecycleState.resumed:
        if (mounted) setState(() {});
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = ref.watch(settingsControllerProvider);

    if (!settings.requirePinToOpen) return widget.child;

    if (!SelfLockSession.instance.shouldLock(settings.lockDelaySeconds)) {
      return widget.child;
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        widget.child,
        LockScreen(
          entry: LockEntry(
            packageName: AppConstants.appName,
            appLabel: AppConstants.appName,
            biometricEnabled: settings.biometricEnabled,
            fakePinEnabled: settings.fakePinEnabled,
            unlockMethod: settings.unlockMethod,
            pinLength: settings.pinLength,
          ),
          onUnlocked: () {
            SelfLockSession.instance.markUnlocked();
            if (mounted) setState(() {});
          },
        ),
      ],
    );
  }
}
