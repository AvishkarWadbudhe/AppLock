import 'package:material_ui/material_ui.dart';

/// Samsung One UI inspired palette.
class AppColors {
  const AppColors._();

  static const Color blue = Color(0xFF0A7CFF);
  static const Color blueDeep = Color(0xFF075BD8);
  static const Color blueSoft = Color(0xFFE6F1FF);
  static const Color indigo = Color(0xFF3D5AFE);

  static const Color lightBackground = Color(0xFFF2F3F7);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFE9EBF2);
  static const Color lightBorder = Color(0xFFE2E5ED);
  static const Color lightText = Color(0xFF101114);
  static const Color lightMuted = Color(0xFF6B7280);

  static const Color darkBackground = Color(0xFF08090C);
  static const Color darkSurface = Color(0xFF16181D);
  static const Color darkSurfaceAlt = Color(0xFF202329);
  static const Color darkBorder = Color(0xFF2A2D35);
  static const Color darkText = Color(0xFFF5F6F8);
  static const Color darkMuted = Color(0xFF9AA0AC);

  static const Color success = Color(0xFF17B26A);
  static const Color successSoft = Color(0xFFE7F8F0);
  static const Color warning = Color(0xFFF79009);
  static const Color warningSoft = Color(0xFFFEF4E6);
  static const Color danger = Color(0xFFE5484D);
  static const Color dangerSoft = Color(0xFFFDECEC);
  static const Color violet = Color(0xFF8B5CF6);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0A7CFF), Color(0xFF0B4FD1), Color(0xFF18308F)],
  );

  static const LinearGradient shieldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF34A2FF), Color(0xFF0A7CFF)],
  );

  static const LinearGradient lockGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF10131C), Color(0xFF07080C)],
  );
}
