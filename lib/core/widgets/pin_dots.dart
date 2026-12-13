import 'package:material_ui/material_ui.dart';

class PinDots extends StatelessWidget {
  const PinDots({
    super.key,
    required this.length,
    required this.filled,
    this.error = false,
    this.success = false,
    this.size = 16,
  });

  final int length;
  final int filled;
  final bool error;
  final bool success;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color active = success
        ? const Color(0xFF17B26A)
        : error
        ? theme.colorScheme.error
        : theme.colorScheme.primary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(length, (int index) {
        final bool isFilled = index < filled;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          margin: const EdgeInsets.symmetric(horizontal: 7),
          width: isFilled ? size : size * 0.82,
          height: isFilled ? size : size * 0.82,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isFilled ? active : Colors.transparent,
            border: Border.all(
              color: isFilled
                  ? active
                  : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
              width: 1.6,
            ),
          ),
        );
      }),
    );
  }
}
