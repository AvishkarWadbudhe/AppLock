import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.onBiometric,
    this.enabled = true,
    this.maxWidth = 320,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback? onBiometric;
  final bool enabled;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double size = ((constraints.maxWidth - 48) / 3).clamp(
              56.0,
              78.0,
            );

            Widget key({
              required Widget child,
              VoidCallback? onTap,
              Color? background,
              Color? foreground,
              bool isAction = false,
            }) {
              return SizedBox(
                width: size,
                height: size,
                child: Material(
                  color:
                      background ??
                      theme.colorScheme.surfaceContainerHigh.withValues(
                        alpha: Theme.of(context).brightness == Brightness.dark
                            ? 0.75
                            : 0.7,
                      ),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: enabled && onTap != null
                        ? () {
                            HapticFeedback.selectionClick();
                            onTap();
                          }
                        : null,
                    child: Center(
                      child: DefaultTextStyle(
                        style: TextStyle(
                          color: enabled
                              ? foreground ?? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.35,
                                ),
                          fontSize: isAction ? null : size * 0.33,
                          fontWeight: FontWeight.w500,
                          height: 1,
                        ),
                        child: child,
                      ),
                    ),
                  ),
                ),
              );
            }

            Widget digit(String value) {
              return key(child: Text(value), onTap: () => onDigit(value));
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    digit('1'),
                    const SizedBox(width: 16),
                    digit('2'),
                    const SizedBox(width: 16),
                    digit('3'),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    digit('4'),
                    const SizedBox(width: 16),
                    digit('5'),
                    const SizedBox(width: 16),
                    digit('6'),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    digit('7'),
                    const SizedBox(width: 16),
                    digit('8'),
                    const SizedBox(width: 16),
                    digit('9'),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (onBiometric != null)
                      key(
                        child: Icon(
                          Icons.fingerprint_rounded,
                          size: size * 0.42,
                          color: theme.colorScheme.primary,
                        ),
                        onTap: enabled ? onBiometric : null,
                        isAction: true,
                        background: theme.colorScheme.primary.withValues(
                          alpha: 0.12,
                        ),
                      )
                    else
                      SizedBox(width: size, height: size),
                    const SizedBox(width: 16),
                    digit('0'),
                    const SizedBox(width: 16),
                    key(
                      child: Icon(Icons.backspace_outlined, size: size * 0.34),
                      onTap: onBackspace,
                      isAction: true,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
