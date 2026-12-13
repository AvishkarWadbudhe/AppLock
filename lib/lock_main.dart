import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../services/native_bridge/native_bridge.dart';
import '../features/authentication/domain/lock_entry.dart';
import '../features/authentication/presentation/lock_screen.dart';

/// Boots the separate Flutter engine hosted by `LockActivity`.
///
/// This is deliberately not named `main`: Flutter resolves custom entrypoint
/// names in the app's root library (`lib/main.dart`), which forwards the
/// `lockMain` entrypoint to this function.
void runLockApp() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.darkBackground,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const _LockBootstrap());
}

class _LockBootstrap extends StatefulWidget {
  const _LockBootstrap();

  @override
  State<_LockBootstrap> createState() => _LockBootstrapState();
}

class _LockBootstrapState extends State<_LockBootstrap> {
  late final Future<LockEntry?> _entryFuture;

  @override
  void initState() {
    super.initState();
    _entryFuture = _loadEntry();
  }

  Future<LockEntry?> _loadEntry() async {
    final Map<dynamic, dynamic>? request = await NativeBridge.instance
        .getLockRequest();
    if (request == null) return null;
    return LockEntry.fromMap(request);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'App Lock',
      theme: AppTheme.dark(),
      home: FutureBuilder<LockEntry?>(
        future: _entryFuture,
        builder: (BuildContext context, AsyncSnapshot<LockEntry?> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              backgroundColor: AppColors.darkBackground,
              body: Center(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.blue,
                  ),
                ),
              ),
            );
          }
          final LockEntry? entry = snapshot.data;
          if (entry == null) {
            return Scaffold(
              backgroundColor: AppColors.darkBackground,
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const Icon(
                        Icons.shield_rounded,
                        color: AppColors.blue,
                        size: 48,
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Unable to start App Lock',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Close this screen and try opening the protected app again.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 13,
                          height: 1.4,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => SystemNavigator.pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return LockScreen(entry: entry);
        },
      ),
    );
  }
}
