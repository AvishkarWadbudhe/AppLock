import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/biometric_service.dart';
import '../../../core/security/secure_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_formatters.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../providers/app_providers.dart';
import '../../../services/native_bridge/native_bridge.dart';
import '../../../services/native_bridge/permission_status.dart';
import '../../authentication/presentation/lock_preview_screen.dart';
import '../domain/app_settings.dart';
import 'automation_screen.dart';
import 'change_pin_screen.dart';
import 'fake_pin_screen.dart';
import 'permissions_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final AppSettings settings = ref.watch(settingsControllerProvider);
    final PermissionStatus? permissions = ref
        .watch(permissionsProvider)
        .asData
        ?.value;
    final SettingsController controller = ref.read(
      settingsControllerProvider.notifier,
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
          children: <Widget>[
            Text('Settings', style: theme.textTheme.headlineLarge),
            const SizedBox(height: 4),
            Text(
              'Fine-tune how App Lock guards your phone.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            _ProfileCard(settings: settings),
            const SizedBox(height: 26),
            const SectionHeader(title: 'Security'),
            _SettingsGroup(
              children: <Widget>[
                _SettingsTile(
                  icon: settings.unlockMethod.icon,
                  color: AppColors.blue,
                  title: 'Change unlock method',
                  subtitle: settings.unlockMethod == UnlockMethod.pattern
                      ? 'Update your pattern and recovery code'
                      : 'Update your PIN, PIN length, and recovery code',
                  onTap: () => _changePin(context, ref),
                ),
                if (settings.unlockMethod == UnlockMethod.pin)
                  _SettingsTile(
                    icon: Icons.dialpad_rounded,
                    color: AppColors.blue,
                    title: 'PIN length',
                    subtitle:
                        '${settings.pinLengthLabel} · '
                        'Choose 4 or 6 digits when updating your PIN',
                    trailing: _TrailingValue(
                      label: '${settings.pinLength} digits',
                    ),
                    onTap: () => _changePin(context, ref),
                  ),
                _SettingsTile(
                  icon: Icons.lock_person_rounded,
                  color: AppColors.indigo,
                  title: 'Require PIN to open App Lock',
                  subtitle: settings.requirePinToOpen
                      ? 'Ask for your unlock credential when this app opens'
                      : 'This app opens without asking for a PIN',
                  trailing: Switch(
                    value: settings.requirePinToOpen,
                    onChanged: controller.setRequirePinToOpen,
                  ),
                  onTap: () => controller.setRequirePinToOpen(
                    !settings.requirePinToOpen,
                  ),
                ),
                _SettingsTile(
                  icon: Icons.fingerprint_rounded,
                  color: AppColors.violet,
                  title: 'Biometric unlock',
                  subtitle: settings.biometricEnabled
                      ? 'Fingerprint or face enabled'
                      : 'Use your fingerprint or face',
                  trailing: Switch(
                    value: settings.biometricEnabled,
                    onChanged: (bool value) =>
                        _toggleBiometrics(context, ref, value),
                  ),
                  onTap: () => _toggleBiometrics(
                    context,
                    ref,
                    !settings.biometricEnabled,
                  ),
                ),
                if (settings.unlockMethod == UnlockMethod.pin)
                  _SettingsTile(
                    icon: Icons.visibility_off_rounded,
                    color: AppColors.warning,
                    title: 'Decoy PIN',
                    subtitle: settings.fakePinEnabled
                        ? 'Fake PIN opens a calculator'
                        : 'Hide a secret calculator behind a fake PIN',
                    trailing: Switch(
                      value: settings.fakePinEnabled,
                      onChanged: (bool value) =>
                          _toggleFakePin(context, ref, value),
                    ),
                    onTap: () =>
                        _toggleFakePin(context, ref, !settings.fakePinEnabled),
                  ),
                _SettingsTile(
                  icon: Icons.play_circle_outline_rounded,
                  color: AppColors.success,
                  title: 'Test lock screen',
                  subtitle: 'Preview the unlock experience',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LockPreviewScreen(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            const SectionHeader(title: 'Protection'),
            _SettingsGroup(
              children: <Widget>[
                _SettingsTile(
                  icon: Icons.shield_rounded,
                  color: AppColors.success,
                  title: 'App protection',
                  subtitle: settings.protectionEnabled
                      ? 'Watching for protected apps'
                      : 'All locks are currently paused',
                  trailing: Switch(
                    value: settings.protectionEnabled,
                    onChanged: controller.setProtectionEnabled,
                  ),
                  onTap: () => controller.setProtectionEnabled(
                    !settings.protectionEnabled,
                  ),
                ),
                _SettingsTile(
                  icon: Icons.admin_panel_settings_rounded,
                  color: AppColors.danger,
                  title: 'Uninstall protection',
                  subtitle: !settings.preventUninstall
                      ? 'App Lock and protected apps can be uninstalled'
                      : permissions?.deviceAdmin == true
                      ? 'Blocking uninstall of App Lock and protected apps'
                      : 'Tap to finish enabling stronger protection',
                  trailing: Switch(
                    value: settings.preventUninstall,
                    onChanged: (bool value) =>
                        _toggleUninstallProtection(context, ref, value),
                  ),
                  onTap: () => _toggleUninstallProtection(
                    context,
                    ref,
                    !settings.preventUninstall,
                  ),
                ),
                _SettingsTile(
                  icon: Icons.timer_outlined,
                  color: AppColors.blue,
                  title: 'Relock delay',
                  subtitle: 'How quickly apps lock again after you leave them',
                  trailing: _TrailingValue(
                    label: AppFormatters.delayLabel(settings.lockDelaySeconds),
                  ),
                  onTap: () => _chooseDelay(context, ref, settings),
                ),
                _SettingsTile(
                  icon: Icons.schedule_rounded,
                  color: AppColors.violet,
                  title: 'Automation',
                  subtitle: _automationSubtitle(settings),
                  trailing: _TrailingValue(
                    label:
                        settings.scheduleEnabled ||
                            settings.trustedDeviceEnabled
                        ? 'On'
                        : 'Off',
                    highlight:
                        settings.scheduleEnabled ||
                        settings.trustedDeviceEnabled,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AutomationScreen(),
                    ),
                  ),
                ),
                _SettingsTile(
                  icon: settings.profile.icon,
                  color: AppColors.indigo,
                  title: 'Security profile',
                  subtitle: settings.profile.description,
                  trailing: _TrailingValue(label: settings.profile.label),
                  onTap: () => _chooseProfile(context, ref, settings),
                ),
              ],
            ),
            const SizedBox(height: 26),
            const SectionHeader(title: 'Permissions'),
            OneUiCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  _PermissionRow(
                    icon: Icons.accessibility_new_rounded,
                    label: 'Accessibility',
                    required: true,
                    granted: permissions?.accessibility,
                    onTap: () => _openPermissions(context),
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  _PermissionRow(
                    icon: Icons.query_stats_rounded,
                    label: 'Usage access',
                    granted: permissions?.usageAccess,
                    onTap: () => _openPermissions(context),
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  _PermissionRow(
                    icon: Icons.battery_saver_rounded,
                    label: 'Battery optimization',
                    granted: permissions?.batteryOptimization,
                    onTap: () => _openPermissions(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            OneUiCard(
              onTap: () => _openPermissions(context),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.tune_rounded,
                    size: 19,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Manage permissions',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            const SectionHeader(title: 'Appearance'),
            _ThemeCard(
              settings: settings,
              onChanged: (AppThemePreference preference) =>
                  controller.setThemePreference(preference),
            ),
            const SizedBox(height: 26),
            const SectionHeader(title: 'About'),
            OneUiCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  const _AboutRow(
                    icon: Icons.shield_rounded,
                    title: 'App Lock',
                    subtitle: 'Version 1.0.0 · One UI inspired',
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  const _AboutRow(
                    icon: Icons.privacy_tip_outlined,
                    title: 'Privacy',
                    subtitle: 'No accounts, no cloud, no analytics. Everything stays on this device.',
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  _AboutRow(
                    icon: Icons.restart_alt_rounded,
                    title: 'Reset App Lock',
                    subtitle:
                        'Erase unlock method, protected apps, and activity',
                    danger: true,
                    onTap: () => _confirmReset(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Center(
              child: Text(
                'Made for Samsung · Android',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _automationSubtitle(AppSettings settings) {
    if (settings.scheduleEnabled) {
      return '${AppFormatters.minutesOfDay(settings.scheduleStartMinutes)} – '
          '${AppFormatters.minutesOfDay(settings.scheduleEndMinutes)}';
    }
    if (settings.hasTrustedDevice) {
      return 'Trusted device: ${settings.trustedDeviceName ?? 'Connected'}';
    }
    return 'Schedules, trusted devices, and profiles';
  }

  Future<void> _changePin(BuildContext context, WidgetRef ref) async {
    final bool? changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const ChangePinScreen()),
    );
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Unlock method updated')));
    }
  }

  Future<void> _toggleBiometrics(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final SettingsController controller = ref.read(
      settingsControllerProvider.notifier,
    );
    if (!value) {
      await controller.setBiometricEnabled(false);
      return;
    }

    final bool available = await BiometricService.instance.isAvailable();
    if (!context.mounted) return;
    if (!available) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Biometric authentication is not available on this device.',
          ),
        ),
      );
      return;
    }
    final bool authenticated = await BiometricService.instance.authenticate(
      reason: 'Enable biometric unlock for App Lock',
    );
    if (!context.mounted) return;
    if (!authenticated) return;
    await controller.setBiometricEnabled(true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Biometric unlock enabled')));
  }

  Future<void> _toggleFakePin(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    if (value) {
      final bool? enabled = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(builder: (_) => const FakePinScreen()),
      );
      if (enabled == true && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Decoy PIN enabled')));
      }
      return;
    }

    await SecureStore.instance.removeFakePin();
    await ref
        .read(settingsControllerProvider.notifier)
        .setFakePinEnabled(false);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Decoy PIN disabled')));
  }

  Future<void> _toggleUninstallProtection(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final SettingsController controller = ref.read(
      settingsControllerProvider.notifier,
    );
    final NativeBridge bridge = ref.read(nativeBridgeProvider);

    if (value) {
      await controller.setPreventUninstall(true);
      final bool active = await bridge.isDeviceAdminActive();
      if (!active) await bridge.requestDeviceAdmin();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Uninstall protection on. Confirm device admin so App Lock cannot be removed.',
          ),
          duration: Duration(seconds: 4),
        ),
      );
    } else {
      await controller.setPreventUninstall(false);
      await bridge.removeDeviceAdmin();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Uninstall protection disabled')),
      );
    }
    ref.invalidate(permissionsProvider);
  }

  Future<void> _chooseDelay(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    const List<int> options = <int>[0, 5, 15, 30, 60, 300];
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      builder: (BuildContext context) {
        final ThemeData theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Relock delay', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'After leaving a protected app, keep it unlocked for a short time.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                for (final int seconds in options)
                  _OptionRow(
                    title: AppFormatters.delayLabel(seconds),
                    selected: settings.lockDelaySeconds == seconds,
                    onTap: () => Navigator.pop(context, seconds),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (selected == null) return;
    await ref.read(settingsControllerProvider.notifier).setLockDelay(selected);
  }

  Future<void> _chooseProfile(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    final SecurityProfile?
    selected = await showModalBottomSheet<SecurityProfile>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) {
        final ThemeData theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Security profile', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Profiles set a sensible relock delay for where you are.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                for (final SecurityProfile profile
                    in SecurityProfile.values.where(
                      (SecurityProfile p) => p != SecurityProfile.custom,
                    )) ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OneUiCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => Navigator.pop(context, profile),
                      color: settings.profile == profile
                          ? AppColors.blue.withValues(alpha: 0.08)
                          : null,
                      border: Border.all(
                        color: settings.profile == profile
                            ? AppColors.blue.withValues(alpha: 0.35)
                            : theme.colorScheme.outlineVariant,
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppColors.blue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              profile.icon,
                              color: AppColors.blue,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  profile.label,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${profile.description} Relock after '
                                  '${AppFormatters.delayLabel(profile.suggestedDelaySeconds)}.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (settings.profile == profile)
                            const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.blue,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
    if (selected == null) return;
    await ref.read(settingsControllerProvider.notifier).applyProfile(selected);
  }

  void _openPermissions(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const PermissionsScreen()));
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Reset App Lock?'),
        content: const Text(
          'This permanently erases your unlock method, protected app list, automation settings, and activity on this device.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Reset everything'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(settingsControllerProvider.notifier).resetAppLock();
    if (!context.mounted) return;
    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('App Lock has been reset')));
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(26),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.blueDeep.withValues(alpha: 0.24),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: const Icon(
              Icons.shield_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Samsung App Lock',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${settings.profile.label} profile · '
                  '${AppFormatters.delayLabel(settings.lockDelaySeconds)} relock',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    StatusPill(
                      label: settings.protectionEnabled
                          ? 'Protected'
                          : 'Paused',
                      color: settings.protectionEnabled
                          ? const Color(0xFF5CF2A5)
                          : AppColors.warning,
                      icon: settings.protectionEnabled
                          ? Icons.check_rounded
                          : Icons.pause_rounded,
                      compact: true,
                    ),
                    if (settings.biometricEnabled)
                      const StatusPill(
                        label: 'Biometrics',
                        color: Color(0xFF9ED0FF),
                        icon: Icons.fingerprint_rounded,
                        compact: true,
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

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final List<Widget> spaced = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      spaced.add(children[i]);
      if (i < children.length - 1) {
        spaced.add(const Divider(height: 1, indent: 64, endIndent: 18));
      }
    }
    final ThemeData theme = Theme.of(context);
    return OneUiCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: <Widget>[
          for (int index = 0; index < spaced.length; index++)
            Theme(
              data: theme.copyWith(
                dividerTheme: DividerThemeData(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.7,
                  ),
                  thickness: 1,
                  space: 1,
                ),
              ),
              child: spaced[index],
            ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.18 : 0.1),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 10),
              trailing!,
            ] else if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

class _TrailingValue extends StatelessWidget {
  const _TrailingValue({required this.label, this.highlight = false});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: highlight
                ? AppColors.blue
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 2),
        Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.label,
    required this.granted,
    required this.onTap,
    this.required = false,
  });

  final IconData icon;
  final String label;
  final bool? granted;
  final VoidCallback onTap;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color = granted == null
        ? theme.colorScheme.onSurfaceVariant
        : granted!
        ? AppColors.success
        : AppColors.warning;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (required) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      'Required',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            StatusPill(
              label: granted == null
                  ? 'Checking'
                  : granted!
                  ? 'Enabled'
                  : 'Off',
              color: color,
              icon: granted == true ? Icons.check_rounded : null,
              compact: true,
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.settings, required this.onChanged});

  final AppSettings settings;
  final ValueChanged<AppThemePreference> onChanged;

  @override
  Widget build(BuildContext context) {
    return OneUiCard(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: <Widget>[
          for (final AppThemePreference preference in AppThemePreference.values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: _ThemeButton(
                  preference: preference,
                  selected: settings.themePreference == preference,
                  onTap: () => onChanged(preference),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThemeButton extends StatelessWidget {
  const _ThemeButton({
    required this.preference,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreference preference;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final IconData icon = switch (preference) {
      AppThemePreference.system => Icons.brightness_auto_rounded,
      AppThemePreference.light => Icons.light_mode_rounded,
      AppThemePreference.dark => Icons.dark_mode_rounded,
    };
    final String label = switch (preference) {
      AppThemePreference.system => 'System',
      AppThemePreference.light => 'Light',
      AppThemePreference.dark => 'Dark',
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.blue.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.blue.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Column(
          children: <Widget>[
            Icon(
              icon,
              size: 21,
              color: selected
                  ? AppColors.blue
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: selected
                    ? AppColors.blue
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.blue,
                size: 21,
              ),
          ],
        ),
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 20,
              color: danger
                  ? AppColors.danger
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: danger ? AppColors.danger : null,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}
