import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/app_providers.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../core/theme/app_colors.dart';
import '../../app_management/domain/locked_app.dart';
import '../../settings/domain/app_settings.dart';
import '../domain/lock_entry.dart';
import 'lock_screen.dart';

class LockPreviewScreen extends ConsumerWidget {
  const LockPreviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings = ref.watch(settingsControllerProvider);
    final List<LockedApp> lockedApps = ref.watch(lockedAppsProvider);
    final String label = lockedApps.isNotEmpty
        ? lockedApps.first.label
        : 'Photos';

    return LockScreen(
      preview: true,
      entry: LockEntry.preview(
        appLabel: label,
        biometricEnabled: settings.biometricEnabled,
        fakePinEnabled: settings.fakePinEnabled,
        unlockMethod: settings.unlockMethod,
        pinLength: settings.pinLength,
      ),
      onPreviewClose: () => Navigator.of(context).maybePop(),
      onPreviewUnlocked: () {
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).maybePop();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: <Widget>[
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('$label unlocked — preview complete')),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Small helper used by developer-facing preview labels.
class PreviewBadge extends StatelessWidget {
  const PreviewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return const StatusPill(
      label: 'Preview',
      color: AppColors.violet,
      icon: Icons.play_circle_outline_rounded,
    );
  }
}
