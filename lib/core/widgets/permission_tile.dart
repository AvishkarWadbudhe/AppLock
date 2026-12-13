import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'one_ui_card.dart';
import 'status_pill.dart';

class PermissionTile extends StatelessWidget {
  const PermissionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.granted,
    required this.onTap,
    this.actionLabel,
    this.required = false,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool granted;
  final VoidCallback onTap;
  final String? actionLabel;
  final bool required;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color accent = granted ? AppColors.success : AppColors.warning;

    if (compact) {
      return OneUiCard(
        padding: const EdgeInsets.all(16),
        onTap: onTap,
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: accent, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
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
                  const SizedBox(height: 2),
                  Text(
                    granted ? 'Enabled' : 'Not enabled',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              granted
                  ? Icons.check_circle_rounded
                  : Icons.chevron_right_rounded,
              color: granted
                  ? AppColors.success
                  : theme.colorScheme.onSurfaceVariant,
              size: 22,
            ),
          ],
        ),
      );
    }

    return OneUiCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (required) ...<Widget>[
                          const SizedBox(width: 6),
                          const StatusPill(
                            label: 'Required',
                            color: AppColors.danger,
                            compact: true,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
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
              const SizedBox(width: 8),
              Icon(
                granted
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                color: granted
                    ? AppColors.success
                    : theme.colorScheme.onSurfaceVariant,
                size: 22,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              StatusPill(
                label: granted ? 'Enabled' : 'Action needed',
                color: accent,
                icon: granted
                    ? Icons.check_rounded
                    : Icons.warning_amber_rounded,
              ),
              const Spacer(),
              Text(
                actionLabel ?? (granted ? 'Review' : 'Enable'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
