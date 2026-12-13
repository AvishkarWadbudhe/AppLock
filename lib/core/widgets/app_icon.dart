import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

class AppIcon extends StatelessWidget {
  const AppIcon({
    super.key,
    required this.label,
    this.icon,
    this.size = 48,
    this.radius = 14,
    this.showBorder = true,
  });

  final String label;
  final Uint8List? icon;
  final double size;
  final double radius;
  final bool showBorder;

  static const List<List<Color>> _palettes = <List<Color>>[
    <Color>[Color(0xFF5B8DEF), Color(0xFF3D5AFE)],
    <Color>[Color(0xFFFF8A65), Color(0xFFF4511E)],
    <Color>[Color(0xFF4DB6AC), Color(0xFF00897B)],
    <Color>[Color(0xFFBA68C8), Color(0xFF8E24AA)],
    <Color>[Color(0xFFFFB74D), Color(0xFFF57C00)],
    <Color>[Color(0xFF7986CB), Color(0xFF3949AB)],
    <Color>[Color(0xFF4DD0E1), Color(0xFF0097A7)],
    <Color>[Color(0xFFE57373), Color(0xFFD32F2F)],
  ];

  @override
  Widget build(BuildContext context) {
    final int seed = label.isEmpty
        ? 0
        : label.codeUnits.fold<int>(0, (int a, int b) => a + b);
    final List<Color> colors = _palettes[seed % _palettes.length];
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    final Widget fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label.isEmpty ? '?' : label.characters.first.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.4,
          letterSpacing: -0.5,
        ),
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: showBorder
            ? Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
              )
            : null,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: icon != null
          ? Image.memory(
              icon!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? stack) {
                    return fallback;
                  },
            )
          : fallback,
    );
  }
}
