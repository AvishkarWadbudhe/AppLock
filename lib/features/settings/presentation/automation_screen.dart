import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_formatters.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../providers/app_providers.dart';
import '../../../services/native_bridge/native_models.dart';
import '../domain/app_settings.dart';

class AutomationScreen extends ConsumerStatefulWidget {
  const AutomationScreen({super.key});

  @override
  ConsumerState<AutomationScreen> createState() => _AutomationScreenState();
}

class _AutomationScreenState extends ConsumerState<AutomationScreen> {
  List<PairedDevice> _devices = const <PairedDevice>[];
  bool _loadingDevices = false;
  bool _permissionDenied = false;

  Future<void> _pickTime(bool start) async {
    final AppSettings settings = ref.read(settingsControllerProvider);
    final int current = start
        ? settings.scheduleStartMinutes
        : settings.scheduleEndMinutes;
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: start ? 'Protection starts' : 'Protection ends',
    );
    if (picked == null) return;
    final int minutes = picked.hour * 60 + picked.minute;
    await ref
        .read(settingsControllerProvider.notifier)
        .setSchedule(
          enabled: settings.scheduleEnabled,
          startMinutes: start ? minutes : settings.scheduleStartMinutes,
          endMinutes: start ? settings.scheduleEndMinutes : minutes,
          days: settings.scheduleDays,
        );
  }

  Future<void> _setEnabled(bool enabled) async {
    final AppSettings settings = ref.read(settingsControllerProvider);
    await ref
        .read(settingsControllerProvider.notifier)
        .setSchedule(
          enabled: enabled,
          startMinutes: settings.scheduleStartMinutes,
          endMinutes: settings.scheduleEndMinutes,
          days: settings.scheduleDays,
        );
  }

  Future<void> _toggleDay(int day) async {
    final AppSettings settings = ref.read(settingsControllerProvider);
    final Set<int> days = Set<int>.from(settings.scheduleDays);
    if (days.contains(day)) {
      days.remove(day);
    } else {
      days.add(day);
    }
    await ref
        .read(settingsControllerProvider.notifier)
        .setSchedule(
          enabled: settings.scheduleEnabled,
          startMinutes: settings.scheduleStartMinutes,
          endMinutes: settings.scheduleEndMinutes,
          days: days,
        );
  }

  Future<void> _toggleTrustedDevice(bool enabled) async {
    await ref
        .read(settingsControllerProvider.notifier)
        .setTrustedDevice(enabled: enabled);
    if (enabled && _devices.isEmpty) {
      await _loadDevices();
    }
  }

  Future<void> _loadDevices() async {
    setState(() {
      _loadingDevices = true;
      _permissionDenied = false;
    });
    final bool android = ref.read(nativeBridgeProvider).isAndroid;
    if (android) {
      final PermissionStatus status = await Permission.bluetoothConnect
          .request();
      if (!mounted) return;
      if (!status.isGranted) {
        setState(() {
          _loadingDevices = false;
          _permissionDenied = true;
        });
        return;
      }
    }
    final List<PairedDevice> devices = await ref
        .read(nativeBridgeProvider)
        .getPairedDevices();
    if (!mounted) return;
    setState(() {
      _devices = devices;
      _loadingDevices = false;
    });
  }

  Future<void> _selectDevice(PairedDevice device) async {
    await ref
        .read(settingsControllerProvider.notifier)
        .setTrustedDevice(
          enabled: true,
          address: device.address,
          name: device.name,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${device.name} trusted for bypass')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSettings settings = ref.watch(settingsControllerProvider);
    final bool activeNow = settings.locksAt(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
        ),
        title: const Text('Automation'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
            children: <Widget>[
              Text(
                'Protection that adapts',
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Pause locking at trusted places and times without turning off your shield.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              OneUiCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.violet.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.schedule_rounded,
                            color: AppColors.violet,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Protection schedule',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                settings.scheduleEnabled
                                    ? activeNow
                                          ? 'Locking is active right now'
                                          : 'Outside schedule — locks are paused'
                                    : 'Locks apply all the time',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: settings.scheduleEnabled,
                          onChanged: _setEnabled,
                        ),
                      ],
                    ),
                    if (settings.scheduleEnabled) ...<Widget>[
                      const SizedBox(height: 18),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _TimeTile(
                              label: 'Starts',
                              value: AppFormatters.minutesOfDay(
                                settings.scheduleStartMinutes,
                              ),
                              onTap: () => _pickTime(true),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Expanded(
                            child: _TimeTile(
                              label: 'Ends',
                              value: AppFormatters.minutesOfDay(
                                settings.scheduleEndMinutes,
                              ),
                              onTap: () => _pickTime(false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Repeat on',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          for (int day = 1; day <= 7; day++) ...<Widget>[
                            Expanded(
                              child: _DayChip(
                                label: AppFormatters.weekdayShort(day),
                                selected: settings.scheduleDays.contains(day),
                                onTap: () => _toggleDay(day),
                              ),
                            ),
                            if (day != 7) const SizedBox(width: 6),
                          ],
                        ],
                      ),
                      if (settings.scheduleDays.isEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        const Text(
                          'Select at least one day for the schedule to apply.',
                          style: TextStyle(
                            color: AppColors.warning,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      StatusPill(
                        label: activeNow ? 'Active now' : 'Paused now',
                        color: activeNow
                            ? AppColors.success
                            : AppColors.warning,
                        icon: activeNow
                            ? Icons.check_circle_rounded
                            : Icons.pause_circle_rounded,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              OneUiCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.blue.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.bluetooth_rounded,
                            color: AppColors.blue,
                            size: 23,
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Trusted Bluetooth device',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                settings.hasTrustedDevice
                                    ? 'Bypass while ${settings.trustedDeviceName ?? 'your device'} is connected'
                                    : 'Keep locks off near your earbuds or car',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: settings.trustedDeviceEnabled,
                          onChanged: _toggleTrustedDevice,
                        ),
                      ],
                    ),
                    if (settings.trustedDeviceEnabled) ...<Widget>[
                      const SizedBox(height: 14),
                      if (_loadingDevices)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        )
                      else if (_permissionDenied)
                        Column(
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: AppColors.warning.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.bluetooth_disabled_rounded,
                                    color: AppColors.warning,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Nearby devices permission is needed to list paired Bluetooth devices.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: _loadDevices,
                                    child: const Text('Try again'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => openAppSettings(),
                                    child: const Text('Open settings'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      else if (_devices.isEmpty)
                        Column(
                          children: <Widget>[
                            Text(
                              'No paired Bluetooth devices found. Pair your earbuds or car in Android settings first.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: _loadDevices,
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: const Text('Scan paired devices'),
                            ),
                          ],
                        )
                      else
                        Column(
                          children: <Widget>[
                            for (final PairedDevice device in _devices)
                              InkWell(
                                onTap: () => _selectDevice(device),
                                borderRadius: BorderRadius.circular(14),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 4,
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      Icon(
                                        settings.trustedDeviceAddress ==
                                                device.address
                                            ? Icons.radio_button_checked_rounded
                                            : Icons.radio_button_off_rounded,
                                        color:
                                            settings.trustedDeviceAddress ==
                                                device.address
                                            ? AppColors.blue
                                            : theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: <Widget>[
                                            Text(
                                              device.name,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            Text(
                                              device.address,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (settings.trustedDeviceAddress ==
                                          device.address)
                                        const StatusPill(
                                          label: 'Trusted',
                                          color: AppColors.blue,
                                          compact: true,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            const SizedBox(height: 4),
                            TextButton.icon(
                              onPressed: _loadDevices,
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: const Text('Refresh devices'),
                            ),
                          ],
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'App Lock checks whether the selected device is currently connected using Android Bluetooth APIs. No location data is used.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              OneUiCard(
                padding: const EdgeInsets.all(16),
                color: theme.colorScheme.surfaceContainerLow,
                border: Border.all(color: theme.colorScheme.outlineVariant),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.info_outline_rounded,
                      size: 19,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Automation only adjusts when protection is enforced. Your PIN or biometrics are still required whenever a lock appears.',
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
          ),
        ),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 38,
        decoration: BoxDecoration(
          color: selected ? AppColors.blue : Colors.transparent,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AppColors.blue : theme.colorScheme.outlineVariant,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? Colors.white : theme.colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
