import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../app_management/presentation/apps_screen.dart';
import '../../dashboard/presentation/dashboard_screen.dart';
import '../../security_logs/presentation/activity_screen.dart';
import '../../settings/presentation/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      extendBody: true,
      // Android enforces edge-to-edge from API 35, so keep the tab content
      // clear of the status bar while still letting it flow behind the
      // floating bottom navigation bar.
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: <Widget>[
            DashboardScreen(
              onNavigate: _select,
              onOpenActivity: () => _select(2),
            ),
            const AppsScreen(),
            const ActivityScreen(),
            const SettingsScreen(),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.8),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.36 : 0.07,
                ),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: <Widget>[
              _NavItem(
                label: 'Home',
                icon: Icons.grid_view_outlined,
                activeIcon: Icons.grid_view_rounded,
                selected: _index == 0,
                onTap: () => _select(0),
              ),
              _NavItem(
                label: 'Apps',
                icon: Icons.apps_outlined,
                activeIcon: Icons.apps_rounded,
                selected: _index == 1,
                onTap: () => _select(1),
              ),
              _NavItem(
                label: 'Activity',
                icon: Icons.history_outlined,
                activeIcon: Icons.history_rounded,
                selected: _index == 2,
                onTap: () => _select(2),
              ),
              _NavItem(
                label: 'Settings',
                icon: Icons.settings_outlined,
                activeIcon: Icons.settings_rounded,
                selected: _index == 3,
                onTap: () => _select(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color = selected
        ? AppColors.blue
        : theme.colorScheme.onSurfaceVariant;

    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: 54,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.blue.withValues(
                      alpha: theme.brightness == Brightness.dark ? 0.18 : 0.1,
                    )
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(selected ? activeIcon : icon, size: 23, color: color),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: -0.1,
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
