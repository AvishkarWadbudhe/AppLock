import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Explains how to get past Android's "Restricted settings" protection.
///
/// Android 13 and newer hide the Accessibility switch for apps installed from
/// outside an app store until the user allows restricted settings from the app
/// info screen. The system gives no API to detect or change this, so the app
/// shows the exact steps instead.
class AccessibilitySetupGuide extends StatelessWidget {
  const AccessibilitySetupGuide({
    super.key,
    required this.onOpenAppInfo,
    this.onRefresh,
  });

  final VoidCallback onOpenAppInfo;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.help_outline_rounded,
                color: AppColors.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Can't enable Accessibility?",
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'On Android 13 and newer, the App Lock switch can be hidden until '
            'you allow restricted settings:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          const _Step(
            number: 1,
            text: 'Open App info for App Lock (button below).',
          ),
          const _Step(
            number: 2,
            text: 'Tap the three-dot menu (⋮) in the top right corner.',
          ),
          const _Step(
            number: 3,
            text: 'Choose “Allow restricted settings” and confirm.',
          ),
          const _Step(
            number: 4,
            text: 'Come back and turn on “App Lock protection” in Accessibility.',
            last: true,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                onPressed: onOpenAppInfo,
                icon: const Icon(Icons.settings_rounded, size: 17),
                label: const Text('Open App info'),
              ),
              if (onRefresh != null)
                OutlinedButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Check again'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'The menu only appears when Android blocks the permission. If you '
            'do not see it, enable Accessibility directly.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text, this.last = false});

  final int number;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                color: AppColors.warning,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
