import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../providers/app_providers.dart';
import '../domain/app_info.dart';
import '../domain/locked_app.dart';

enum _AppsFilter { all, locked, system, work, newApps }

extension on _AppsFilter {
  String get label => switch (this) {
    _AppsFilter.all => 'All apps',
    _AppsFilter.locked => 'Locked',
    _AppsFilter.system => 'System',
    _AppsFilter.work => 'Work',
    _AppsFilter.newApps => 'New',
  };
}

class AppsScreen extends ConsumerStatefulWidget {
  const AppsScreen({super.key});

  @override
  ConsumerState<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends ConsumerState<AppsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _AppsFilter _filter = _AppsFilter.all;
  String _query = '';
  bool _dismissedNewBanner = false;
  bool _busy = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(appsSnapshotProvider);
    await ref.read(appsSnapshotProvider.future);
  }

  Future<void> _toggle(AppInfo app, bool locked) async {
    await ref
        .read(lockedAppsProvider.notifier)
        .setLocked(
          packageName: app.packageName,
          label: app.label,
          locked: locked,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            locked
                ? '${app.label} is now protected'
                : '${app.label} is no longer locked',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _lockAll(List<AppInfo> apps) async {
    final List<AppInfo> userApps = apps
        .where((AppInfo app) => !app.isSystem)
        .toList();
    if (userApps.isEmpty) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Lock all apps?'),
        content: Text(
          'This will protect ${userApps.length} user apps with your PIN. '
          'System apps are not included.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lock all'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    await ref.read(lockedAppsProvider.notifier).lockAll(userApps);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${userApps.length} apps protected')),
    );
  }

  Future<void> _unlockAll() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Remove all protection?'),
        content: const Text(
          'All apps will be unlocked. You can protect them again at any time.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Unlock all'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    await ref.read(lockedAppsProvider.notifier).unlockAll();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AppsSnapshot> appsAsync = ref.watch(appsSnapshotProvider);
    final List<LockedApp> lockedApps = ref.watch(lockedAppsProvider);
    final Set<String> lockedPackages = lockedApps
        .map((LockedApp app) => app.packageName)
        .toSet();
    final AppsSnapshot? snapshot = appsAsync.asData?.value;
    final List<AppInfo> allApps = snapshot?.apps ?? <AppInfo>[];

    final List<AppInfo> filtered = allApps.where((AppInfo app) {
      final bool matchesQuery =
          _query.isEmpty ||
          app.label.toLowerCase().contains(_query) ||
          app.packageName.toLowerCase().contains(_query);
      if (!matchesQuery) return false;
      return switch (_filter) {
        _AppsFilter.all => true,
        _AppsFilter.locked => lockedPackages.contains(app.packageName),
        _AppsFilter.system => app.isSystem,
        _AppsFilter.work => app.isWork,
        _AppsFilter.newApps => app.isNew,
      };
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
            itemCount: filtered.length + 1,
            itemBuilder: (BuildContext context, int index) {
              if (index == 0) {
                return _buildHeader(
                  context,
                  allApps: allApps,
                  lockedCount: lockedApps.length,
                  newCount: snapshot?.newCount ?? 0,
                  visibleCount: filtered.length,
                  isLoading: appsAsync.isLoading,
                  hasError: appsAsync.hasError,
                );
              }
              final AppInfo app = filtered[index - 1];
              final bool locked = lockedPackages.contains(app.packageName);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _AppTile(
                  app: app,
                  locked: locked,
                  onChanged: (bool value) => _toggle(app, value),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required List<AppInfo> allApps,
    required int lockedCount,
    required int newCount,
    required int visibleCount,
    required bool isLoading,
    required bool hasError,
  }) {
    final ThemeData theme = Theme.of(context);
    final int userAppCount = allApps
        .where((AppInfo app) => !app.isSystem)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Protected apps', style: theme.textTheme.headlineLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Choose what stays behind your PIN.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: isLoading ? null : _refresh,
              tooltip: 'Refresh app list',
              style: IconButton.styleFrom(
                backgroundColor: theme.colorScheme.surface,
                foregroundColor: theme.colorScheme.onSurface,
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              icon: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 18),
        OneUiCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: AppColors.shieldGradient,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.shield_rounded,
                      color: Colors.white,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '$lockedCount of ${allApps.isEmpty ? '—' : allApps.length} apps protected',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lockedCount == 0
                              ? 'Start with messaging or banking apps.'
                              : 'Tap a switch to protect or release an app.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: allApps.isEmpty ? 0 : lockedCount / allApps.length,
                  minHeight: 6,
                  backgroundColor: theme.colorScheme.surfaceContainerHigh
                      .withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy || userAppCount == 0
                          ? null
                          : () => _lockAll(allApps),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                      icon: const Icon(Icons.lock_rounded, size: 17),
                      label: const Text('Lock all'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy || lockedCount == 0 ? null : _unlockAll,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                      icon: const Icon(Icons.lock_open_rounded, size: 17),
                      label: const Text('Unlock all'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (newCount > 0 && !_dismissedNewBanner) ...<Widget>[
          const SizedBox(height: 12),
          OneUiCard(
            padding: const EdgeInsets.all(14),
            color: AppColors.violet.withValues(alpha: 0.09),
            border: Border.all(color: AppColors.violet.withValues(alpha: 0.2)),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.new_releases_rounded,
                  color: AppColors.violet,
                  size: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    newCount == 1
                        ? 'A newly installed app was found'
                        : '$newCount newly installed apps were found',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _dismissedNewBanner = true),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        TextField(
          controller: _searchController,
          onChanged: (String value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Search apps',
            prefixIcon: const Icon(Icons.search_rounded, size: 21),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final _AppsFilter filter in _AppsFilter.values) ...<Widget>[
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
        if (hasError)
          OneUiCard(
            child: Column(
              children: <Widget>[
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.danger,
                ),
                const SizedBox(height: 8),
                Text('Unable to load apps', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  'Make sure App Lock has permission to see installed apps.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(onPressed: _refresh, child: const Text('Try again')),
              ],
            ),
          )
        else if (isLoading && allApps.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 42),
            child: Center(
              child: SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          )
        else if (allApps.isEmpty)
          OneUiCard(
            child: Column(
              children: <Widget>[
                const Icon(Icons.apps_rounded, size: 34, color: AppColors.blue),
                const SizedBox(height: 10),
                Text('No apps found', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  'Pull down to scan installed apps again.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else if (visibleCount == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Column(
                children: <Widget>[
                  Icon(
                    Icons.search_off_rounded,
                    size: 30,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No matching apps',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: <Widget>[
                Text(
                  '$visibleCount ${visibleCount == 1 ? 'app' : 'apps'}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                StatusPill(
                  label: '$lockedCount/${allApps.length} locked',
                  color: AppColors.blue,
                  icon: Icons.lock_rounded,
                  compact: true,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile({
    required this.app,
    required this.locked,
    required this.onChanged,
  });

  final AppInfo app;
  final bool locked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return OneUiCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      radius: 20,
      onTap: () => onChanged(!locked),
      child: Row(
        children: <Widget>[
          AppIcon(label: app.label, icon: app.icon, size: 46, radius: 14),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        app.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (app.isNew) ...<Widget>[
                      const SizedBox(width: 7),
                      const StatusPill(
                        label: 'NEW',
                        color: AppColors.violet,
                        compact: true,
                      ),
                    ],
                    if (app.isWork) ...<Widget>[
                      const SizedBox(width: 7),
                      const StatusPill(
                        label: 'Work',
                        color: AppColors.violet,
                        compact: true,
                      ),
                    ],
                    if (app.isSystem) ...<Widget>[
                      const SizedBox(width: 7),
                      StatusPill(
                        label: 'System',
                        color: theme.colorScheme.onSurfaceVariant,
                        compact: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  app.packageName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(value: locked, onChanged: onChanged),
        ],
      ),
    );
  }
}
