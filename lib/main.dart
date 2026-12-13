import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/authentication/presentation/app_lock_gate.dart';
import 'features/dashboard/presentation/home_shell.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/settings/domain/app_settings.dart';
import 'lock_main.dart' as lock_engine;
import 'providers/app_providers.dart';
import 'services/storage/app_storage.dart';

/// Entrypoint for the separate engine hosted by `LockActivity`.
///
/// Flutter looks up a custom entrypoint function name in the app's root
/// library, so this wrapper must live here. Defining it in `lock_main.dart`
/// alone makes the engine fail to start and leaves the lock window black.
@pragma('vm:entry-point')
void lockMain() => lock_engine.runLockApp();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppStorage storage = await AppStorage.initialize();
  runApp(
    ProviderScope(
      overrides: [appStorageProvider.overrideWithValue(storage)],
      child: const AppLockApp(),
    ),
  );
}

class AppLockApp extends ConsumerStatefulWidget {
  const AppLockApp({super.key});

  @override
  ConsumerState<AppLockApp> createState() => _AppLockAppState();
}

class _AppLockAppState extends ConsumerState<AppLockApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(settingsControllerProvider.notifier).syncNative();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(permissionsProvider);
      ref.invalidate(securityEventsProvider);
      ref.read(settingsControllerProvider.notifier).syncNative();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = ref.watch(settingsControllerProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'App Lock',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      home: settings.onboardingComplete
          ? const HomeShell()
          : const OnboardingScreen(),
      builder: (BuildContext context, Widget? child) {
        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        final Widget content = child ?? const SizedBox.shrink();
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: isDark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            systemNavigationBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: settings.onboardingComplete
              ? AppLockGate(child: content)
              : content,
        );
      },
    );
  }
}
