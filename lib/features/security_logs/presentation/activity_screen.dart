import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_formatters.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../providers/app_providers.dart';
import '../domain/security_event.dart';
import 'widgets/security_event_row.dart';

enum _ActivityFilter { all, authentication, alerts, system }

extension on _ActivityFilter {
  String get label => switch (this) {
    _ActivityFilter.all => 'All',
    _ActivityFilter.authentication => 'Unlocks',
    _ActivityFilter.alerts => 'Alerts',
    _ActivityFilter.system => 'System',
  };

  bool matches(SecurityEvent event) => switch (this) {
    _ActivityFilter.all => true,
    _ActivityFilter.authentication => event.type.isAuth,
    _ActivityFilter.alerts => event.type.isAlert,
    _ActivityFilter.system => !event.type.isAuth && !event.type.isAlert,
  };
}

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  _ActivityFilter _filter = _ActivityFilter.all;

  Future<void> _refresh() async {
    ref.invalidate(securityEventsProvider);
    await ref.read(securityEventsProvider.future);
  }

  Future<void> _clear() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Clear activity?'),
        content: const Text(
          'This removes all unlock, alert, and system events stored on this device.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(securityLogRepositoryProvider).clear();
    ref.invalidate(securityEventsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AsyncValue<List<SecurityEvent>> eventsAsync = ref.watch(
      securityEventsProvider,
    );
    final List<SecurityEvent> events =
        eventsAsync.asData?.value ?? const <SecurityEvent>[];
    final List<SecurityEvent> filtered = events
        .where((SecurityEvent event) => _filter.matches(event))
        .toList();

    final DateTime now = DateTime.now();
    final int unlocksToday = events
        .where(
          (SecurityEvent event) =>
              event.type == SecurityEventType.unlockSuccess &&
              event.timestamp.year == now.year &&
              event.timestamp.month == now.month &&
              event.timestamp.day == now.day,
        )
        .length;
    final int failedToday = events
        .where(
          (SecurityEvent event) =>
              (event.type == SecurityEventType.unlockFailed ||
                  event.type == SecurityEventType.lockout) &&
              event.timestamp.year == now.year &&
              event.timestamp.month == now.month &&
              event.timestamp.day == now.day,
        )
        .length;
    final int alerts = events
        .where((SecurityEvent event) => event.type.isAlert)
        .length;

    final Map<String, List<SecurityEvent>> groups =
        <String, List<SecurityEvent>>{};
    for (final SecurityEvent event in filtered) {
      final String label = AppFormatters.dayLabel(event.timestamp);
      groups.putIfAbsent(label, () => <SecurityEvent>[]).add(event);
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Activity', style: theme.textTheme.headlineLarge),
                        const SizedBox(height: 4),
                        Text(
                          'A private record of what happened on this device.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (events.isNotEmpty)
                    IconButton(
                      onPressed: _clear,
                      tooltip: 'Clear activity',
                      style: IconButton.styleFrom(
                        backgroundColor: theme.colorScheme.surface,
                        foregroundColor: theme.colorScheme.onSurfaceVariant,
                        side: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _StatCard(
                      value: '$unlocksToday',
                      label: 'Unlocks today',
                      icon: Icons.lock_open_rounded,
                      color: AppColors.success,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      value: '$failedToday',
                      label: 'Failed today',
                      icon: Icons.pin_outlined,
                      color: AppColors.warning,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      value: '$alerts',
                      label: 'Alerts',
                      icon: Icons.warning_amber_rounded,
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final _ActivityFilter filter
                        in _ActivityFilter.values) ...<Widget>[
                      ChoiceChip(
                        label: Text(filter.label),
                        selected: _filter == filter,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          color: _filter == filter
                              ? Colors.white
                              : theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (eventsAsync.isLoading && events.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 52),
                  child: Center(
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  ),
                )
              else if (events.isEmpty)
                OneUiCard(child: const EmptyActivity())
              else if (filtered.isEmpty)
                OneUiCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    child: Column(
                      children: <Widget>[
                        Icon(
                          Icons.filter_alt_off_rounded,
                          size: 30,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No ${_filter.label.toLowerCase()} events yet',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final MapEntry<String, List<SecurityEvent>> group
                    in groups.entries) ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    child: Row(
                      children: <Widget>[
                        Text(
                          group.key,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Divider(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${group.value.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OneUiCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Column(
                      children: <Widget>[
                        for (
                          int index = 0;
                          index < group.value.length;
                          index++
                        ) ...<Widget>[
                          SecurityEventRow(
                            event: group.value[index],
                            showTime: true,
                          ),
                          if (index < group.value.length - 1)
                            const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Activity is stored locally and never uploaded',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.8,
                      ),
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
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return OneUiCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 10),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 21,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
