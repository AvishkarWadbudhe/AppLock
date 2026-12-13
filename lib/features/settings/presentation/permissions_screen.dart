import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/accessibility_guide.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/permission_tile.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../providers/app_providers.dart';
import '../../../services/native_bridge/permission_status.dart';
import '../domain/app_settings.dart';

class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen>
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
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(permissionsProvider);
    }
  }

  Future<void> _openAccessibility() async {
    await ref.read(nativeBridgeProvider).openAccessibilitySettings();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Find App Lock in the list and enable the accessibility service. '
          'If it is greyed out, allow restricted settings from App info '
          '(see the guide).',
        ),
        duration: Duration(seconds: 5),
      ),
    );
  }

  Future<void> _openUsageAccess() async {
    await ref.read(nativeBridgeProvider).openUsageAccessSettings();
  }

  Future<void> _requestBattery() async {
    await ref.read(nativeBridgeProvider).requestBatteryOptimizationExemption();
  }

  Future<void> _requestDeviceAdmin() async {
    final bridge = ref.read(nativeBridgeProvider);
    if (!await bridge.isDeviceAdminActive()) {
      // Turning on the administrator is also a request for uninstall
      // protection, so keep the two switches in sync.
      await ref
          .read(settingsControllerProvider.notifier)
          .setPreventUninstall(true);
      await bridge.requestDeviceAdmin();
    }
    if (!mounted) return;
    ref.invalidate(permissionsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSettings settings = ref.watch(settingsControllerProvider);
    final AsyncValue<PermissionStatus> permissionsAsync = ref.watch(
      permissionsProvider,
    );
    final PermissionStatus permissions =
        permissionsAsync.asData?.value ??
        const PermissionStatus(
          usageAccess: false,
          accessibility: false,
          batteryOptimization: false,
        );
    final bool simulated = permissions.simulated;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
        ),
        title: const Text('Permissions'),
        actions: <Widget>[
          IconButton(
            onPressed: () => ref.invalidate(permissionsProvider),
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, size: 21),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              children: <Widget>[
                OneUiCard(
                  padding: const EdgeInsets.all(20),
                  color: theme.colorScheme.primary.withValues(alpha: 0.07),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.15),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              gradient: AppColors.shieldGradient,
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: const Icon(
                              Icons.verified_user_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '${permissions.grantedCount} of 3 enabled',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  simulated
                                      ? 'Preview mode — Android permissions are simulated here.'
                                      : permissions.allGranted
                                      ? 'Everything App Lock needs is ready.'
                                      : 'A permission is missing. Protection may be limited.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: LinearProgressIndicator(
                          value: permissions.grantedCount / 3,
                          minHeight: 7,
                          backgroundColor: theme.colorScheme.surface.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          StatusPill(
                            label: permissions.accessibility
                                ? 'Monitoring ready'
                                : 'Monitoring blocked',
                            color: permissions.accessibility
                                ? AppColors.success
                                : AppColors.danger,
                            icon: permissions.accessibility
                                ? Icons.check_circle_rounded
                                : Icons.warning_amber_rounded,
                          ),
                          StatusPill(
                            label: settings.protectionEnabled
                                ? 'Protection on'
                                : 'Protection paused',
                            color: settings.protectionEnabled
                                ? AppColors.blue
                                : AppColors.warning,
                            icon: Icons.shield_rounded,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const SectionHeader(
                  title: 'Android permissions',
                  subtitle: 'App Lock only reads the foreground app package name. Your content is never accessed.',
                ),
                PermissionTile(
                  icon: Icons.accessibility_new_rounded,
                  title: 'Accessibility service',
                  description: 'Required to notice when a protected app comes to the foreground and show the lock screen.',
                  granted: permissions.accessibility,
                  required: true,
                  actionLabel: permissions.accessibility
                      ? 'Review'
                      : 'Open settings',
                  onTap: _openAccessibility,
                ),
                if (!permissions.accessibility && !simulated) ...<Widget>[
                  const SizedBox(height: 12),
                  AccessibilitySetupGuide(
                    onOpenAppInfo: () =>
                        ref.read(nativeBridgeProvider).openAppSettings(),
                    onRefresh: () => ref.invalidate(permissionsProvider),
                  ),
                ],
                const SizedBox(height: 12),
                PermissionTile(
                  icon: Icons.query_stats_rounded,
                  title: 'Usage access',
                  description: 'Recommended for app activity insights and a more reliable foreground signal.',
                  granted: permissions.usageAccess,
                  actionLabel: permissions.usageAccess
                      ? 'Review'
                      : 'Open settings',
                  onTap: _openUsageAccess,
                ),
                const SizedBox(height: 12),
                PermissionTile(
                  icon: Icons.battery_saver_rounded,
                  title: 'Battery optimization',
                  description: 'Recommended so Android does not stop monitoring in the background. App Lock never runs ads or analytics.',
                  granted: permissions.batteryOptimization,
                  actionLabel: permissions.batteryOptimization
                      ? 'Review'
                      : 'Allow',
                  onTap: _requestBattery,
                ),
                const SizedBox(height: 12),
                PermissionTile(
                  icon: Icons.admin_panel_settings_rounded,
                  title: 'Uninstall protection',
                  description: 'Device admin makes App Lock much harder to remove, and uninstall prompts for protected apps are blocked while monitoring is on.',
                  granted: permissions.deviceAdmin,
                  actionLabel: permissions.deviceAdmin ? 'Review' : 'Enable',
                  onTap: _requestDeviceAdmin,
                ),
                if (simulated) ...<Widget>[
                  const SizedBox(height: 16),
                  OneUiCard(
                    padding: const EdgeInsets.all(16),
                    color: AppColors.violet.withValues(alpha: 0.08),
                    border: Border.all(
                      color: AppColors.violet.withValues(alpha: 0.2),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.desktop_windows_rounded,
                          color: AppColors.violet,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'You are running a desktop preview. Install the app on an Android device to grant real permissions.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                const SectionHeader(title: 'How monitoring works'),
                OneUiCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: <Widget>[
                      _InfoRow(
                        icon: Icons.phone_android_rounded,
                        title: 'App opens',
                        description: 'Android reports the foreground package to the service.',
                      ),
                      const SizedBox(height: 14),
                      _InfoRow(
                        icon: Icons.compare_arrows_rounded,
                        title: 'Compare locally',
                        description: 'The package is checked against your protected list on-device.',
                      ),
                      const SizedBox(height: 14),
                      _InfoRow(
                        icon: Icons.lock_clock_rounded,
                        title: 'Show the lock',
                        description: 'If it is protected, the Flutter lock screen appears before the app.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 19, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
