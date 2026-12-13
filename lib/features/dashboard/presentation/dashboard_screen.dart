import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_formatters.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../providers/app_providers.dart';
import '../../../services/native_bridge/permission_status.dart';
import '../../app_management/domain/app_info.dart';
import '../../app_management/domain/locked_app.dart';
import '../../authentication/presentation/lock_preview_screen.dart';
import '../../security_logs/domain/security_event.dart';
import '../../security_logs/presentation/widgets/security_event_row.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/permissions_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({
    super.key,
    required this.onNavigate,
    required this.onOpenActivity,
  });

  final ValueChanged<int> onNavigate;
  final VoidCallback onOpenActivity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings = ref.watch(settingsControllerProvider);
    final List<LockedApp> lockedApps = ref.watch(lockedAppsProvider);
    final AsyncValue<PermissionStatus> permissionsAsync = ref.watch(
      permissionsProvider,
    );
    final AsyncValue<List<SecurityEvent>> eventsAsync = ref.watch(
      securityEventsProvider,
    );
    final AsyncValue<AppsSnapshot> appsAsync = ref.watch(appsSnapshotProvider);

    final PermissionStatus? permissions = permissionsAsync.asData?.value;
    final bool accessibilityOk = permissions?.accessibility ?? true;
    final bool protectionActive = settings.protectionEnabled && accessibilityOk;
    final Map<String, AppInfo> appLookup = <String, AppInfo>{
      for (final AppInfo app in appsAsync.asData?.value.apps ?? <AppInfo>[])
        app.packageName: app,
    };
    final List<SecurityEvent> events =
        eventsAsync.asData?.value ?? const <SecurityEvent>[];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: RefreshIndicator(
          onRefresh: () => _refresh(ref),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
            children: <Widget>[
              _Header(settings: settings),
              const SizedBox(height: 20),
              _ProtectionHero(
                settings: settings,
                lockedCount: lockedApps.length,
                active: protectionActive,
                accessibilityOk: accessibilityOk,
                permissionsLoaded: permissions != null,
                onToggle: (bool value) => ref
                    .read(settingsControllerProvider.notifier)
                    .setProtectionEnabled(value),
                onManageApps: () => onNavigate(1),
                onFixPermissions: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PermissionsScreen(),
                  ),
                ),
              ),
              if (permissions != null &&
                  (!permissions.accessibility ||
                      !permissions.allGranted)) ...<Widget>[
                const SizedBox(height: 14),
                _PermissionBanner(
                  permissions: permissions,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PermissionsScreen(),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 26),
              const SectionHeader(title: 'Quick actions'),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.apps_rounded,
                      color: AppColors.blue,
                      title: 'Protect apps',
                      subtitle: '${lockedApps.length} locked',
                      onTap: () => onNavigate(1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.play_circle_outline_rounded,
                      color: AppColors.violet,
                      title: 'Test unlock',
                      subtitle: 'Preview lock screen',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const LockPreviewScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.shield_outlined,
                      color: AppColors.success,
                      title: 'Permissions',
                      subtitle: permissions == null
                          ? 'Checking...'
                          : '${permissions.grantedCount}/3 enabled',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PermissionsScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.history_rounded,
                      color: AppColors.warning,
                      title: 'Activity',
                      subtitle: '${events.length} events',
                      onTap: onOpenActivity,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              SectionHeader(
                title: 'Protected apps',
                subtitle: lockedApps.isEmpty
                    ? 'Choose the apps you want to keep private.'
                    : '${lockedApps.length} ${lockedApps.length == 1 ? 'app' : 'apps'} guarded',
                trailing: TextButton(
                  onPressed: () => onNavigate(1),
                  child: const Text('Manage'),
                ),
              ),
              _GuardedApps(
                lockedApps: lockedApps,
                lookup: appLookup,
                onTap: () => onNavigate(1),
              ),
              const SizedBox(height: 28),
              SectionHeader(
                title: 'Recent activity',
                trailing: TextButton(
                  onPressed: onOpenActivity,
                  child: const Text('See all'),
                ),
              ),
              OneUiCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 6,
                ),
                child: eventsAsync.isLoading
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    : events.isEmpty
                    ? const EmptyActivity()
                    : Column(
                        children: <Widget>[
                          for (
                            int index = 0;
                            index < (events.length > 4 ? 4 : events.length);
                            index++
                          ) ...<Widget>[
                            SecurityEventRow(event: events[index]),
                            if (index <
                                (events.length > 4 ? 3 : events.length - 1))
                              const Divider(height: 1),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    Icons.phonelink_lock_rounded,
                    size: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.7),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Everything stays on this device',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(permissionsProvider);
    ref.invalidate(securityEventsProvider);
    ref.invalidate(appsSnapshotProvider);
    await Future.wait<void>(<Future<void>>[
      ref.read(permissionsProvider.future),
      ref.read(securityEventsProvider.future),
      ref.read(appsSnapshotProvider.future),
    ]);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                AppFormatters.greeting(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text('App Lock', style: theme.textTheme.headlineLarge),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              AppFormatters.dateLong(DateTime.now()),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            StatusPill(
              label: settings.protectionEnabled ? 'Arming' : 'Paused',
              color: settings.protectionEnabled
                  ? AppColors.success
                  : AppColors.warning,
              icon: settings.protectionEnabled
                  ? Icons.bolt_rounded
                  : Icons.pause_rounded,
              compact: true,
            ),
          ],
        ),
      ],
    );
  }
}

class _ProtectionHero extends StatelessWidget {
  const _ProtectionHero({
    required this.settings,
    required this.lockedCount,
    required this.active,
    required this.accessibilityOk,
    required this.permissionsLoaded,
    required this.onToggle,
    required this.onManageApps,
    required this.onFixPermissions,
  });

  final AppSettings settings;
  final int lockedCount;
  final bool active;
  final bool accessibilityOk;
  final bool permissionsLoaded;
  final ValueChanged<bool> onToggle;
  final VoidCallback onManageApps;
  final VoidCallback onFixPermissions;

  @override
  Widget build(BuildContext context) {
    final bool paused = !settings.protectionEnabled;
    final bool needsPermission = permissionsLoaded && !accessibilityOk;

    final String title = paused
        ? 'Protection paused'
        : needsPermission
        ? 'Setup required'
        : 'Protection is on';
    final String subtitle = paused
        ? 'Turn protection back on to keep apps locked.'
        : needsPermission
        ? 'Accessibility access is needed to detect app launches.'
        : lockedCount == 0
        ? 'Your shield is ready. Choose apps to protect.'
        : '$lockedCount ${lockedCount == 1 ? 'app is' : 'apps are'} watching your back.';

    return Container(
      decoration: BoxDecoration(
        gradient: paused ? AppColors.lockGradient : AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.blueDeep.withValues(alpha: 0.25),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          Positioned(
            top: -60,
            right: -40,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            bottom: -80,
            left: -30,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.04),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: active
                                      ? const Color(0xFF5CF2A5)
                                      : paused
                                      ? AppColors.warning
                                      : Colors.white70,
                                  boxShadow: active
                                      ? <BoxShadow>[
                                          BoxShadow(
                                            color: const Color(0xFF5CF2A5)
                                                .withValues(alpha: 0.7),
                                            blurRadius: 8,
                                          ),
                                        ]
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                paused
                                    ? 'PAUSED'
                                    : needsPermission
                                    ? 'ACTION NEEDED'
                                    : 'ACTIVE',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            title,
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subtitle,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  height: 1.4,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Icon(
                        paused
                            ? Icons.shield_outlined
                            : needsPermission
                            ? Icons.warning_amber_rounded
                            : Icons.shield_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: <Widget>[
                    _HeroMetric(value: '$lockedCount', label: 'Protected'),
                    Container(
                      width: 1,
                      height: 34,
                      margin: const EdgeInsets.symmetric(horizontal: 18),
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                    _HeroMetric(
                      value: AppFormatters.delayLabel(
                        settings.lockDelaySeconds,
                      ),
                      label: 'Relock delay',
                    ),
                    const Spacer(),
                    Transform.scale(
                      scale: 0.85,
                      child: Switch(
                        value: settings.protectionEnabled,
                        onChanged: onToggle,
                        activeThumbColor: AppColors.blue,
                        activeTrackColor: Colors.white,
                        inactiveThumbColor: Colors.white,
                        inactiveTrackColor: Colors.white24,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _HeroButton(
                        label: needsPermission
                            ? 'Fix permission'
                            : 'Manage apps',
                        icon: needsPermission
                            ? Icons.settings_rounded
                            : Icons.tune_rounded,
                        onTap: needsPermission
                            ? onFixPermissions
                            : onManageApps,
                      ),
                    ),
                    const SizedBox(width: 10),
                    _HeroButton(
                      label: paused ? 'Resume' : 'Pause',
                      icon: paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      subtle: true,
                      onTap: () => onToggle(!settings.protectionEnabled),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.66),
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.subtle = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: subtle
          ? Colors.white.withValues(alpha: 0.1)
          : Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: subtle ? 14 : 16,
            vertical: 12,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: 17,
                color: subtle ? Colors.white : AppColors.blueDeep,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: subtle ? Colors.white : AppColors.blueDeep,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  const _PermissionBanner({required this.permissions, required this.onTap});

  final PermissionStatus permissions;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool missingAccessibility = !permissions.accessibility;
    final Color color = missingAccessibility
        ? AppColors.warning
        : AppColors.blue;
    return OneUiCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      color: color.withValues(alpha: 0.08),
      border: Border.all(color: color.withValues(alpha: 0.18)),
      child: Row(
        children: <Widget>[
          Icon(
            missingAccessibility
                ? Icons.warning_amber_rounded
                : Icons.battery_saver_rounded,
            color: color,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  missingAccessibility
                      ? 'Accessibility access is off'
                      : 'Improve monitoring reliability',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  missingAccessibility
                      ? 'Protected apps cannot be detected until it is enabled.'
                      : 'Allow usage access and disable battery optimization.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: color, size: 20),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return OneUiCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _GuardedApps extends StatelessWidget {
  const _GuardedApps({
    required this.lockedApps,
    required this.lookup,
    required this.onTap,
  });

  final List<LockedApp> lockedApps;
  final Map<String, AppInfo> lookup;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    if (lockedApps.isEmpty) {
      return OneUiCard(
        onTap: onTap,
        padding: const EdgeInsets.all(18),
        child: Row(
          children: <Widget>[
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Icon(Icons.add_rounded, color: AppColors.blue),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Choose apps to lock',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Messaging, banking, photos, and more',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: lockedApps.length,
        separatorBuilder: (_, _) => const SizedBox(width: 16),
        itemBuilder: (BuildContext context, int index) {
          final LockedApp locked = lockedApps[index];
          final AppInfo? app = lookup[locked.packageName];
          return SizedBox(
            width: 66,
            child: Column(
              children: <Widget>[
                AppIcon(
                  label: locked.label,
                  icon: app?.icon,
                  size: 54,
                  radius: 17,
                ),
                const SizedBox(height: 7),
                Text(
                  locked.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
