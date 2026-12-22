import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AppTheme {
  static const Color darkBg = Color(0xFF090D16);
  static const Color darkSurface = Color(0xFF111827);
  static const Color darkSurfaceElevated = Color(0xFF172033);
  static const Color darkBorder = Color(0xFF1F2A40);
  static const Color primaryIndigo = Color(0xFF5B6EF5);
  static const Color accentCyan = Color(0xFF38BDF8);
  static const Color accentEmerald = Color(0xFF10B981);
  static const Color accentAmber = Color(0xFFF59E0B);

  static const Color lightBg = Color(0xFFF8FAFC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E8F0);

  static ShadThemeData dark() {
    return ShadThemeData(
      brightness: Brightness.dark,
      colorScheme: const ShadSlateColorScheme.dark(
        background: darkBg,
        foreground: Color(0xFFF8FAFC),
        card: darkSurface,
        cardForeground: Color(0xFFF8FAFC),
        popover: darkSurfaceElevated,
        popoverForeground: Color(0xFFF8FAFC),
        primary: primaryIndigo,
        primaryForeground: Colors.white,
        secondary: darkSurfaceElevated,
        secondaryForeground: Color(0xFFE2E8F0),
        muted: Color(0xFF151E30),
        mutedForeground: Color(0xFF94A3B8),
        accent: Color(0xFF1E293B),
        accentForeground: Color(0xFFF8FAFC),
        destructive: Color(0xFFEF4444),
        destructiveForeground: Colors.white,
        border: darkBorder,
        input: darkBorder,
        ring: primaryIndigo,
      ),
      radius: BorderRadius.circular(14),
    );
  }

  static ShadThemeData light() {
    return ShadThemeData(
      brightness: Brightness.light,
      colorScheme: const ShadSlateColorScheme.light(
        background: lightBg,
        foreground: Color(0xFF0F172A),
        card: lightSurface,
        cardForeground: Color(0xFF0F172A),
        popover: lightSurface,
        popoverForeground: Color(0xFF0F172A),
        primary: primaryIndigo,
        primaryForeground: Colors.white,
        secondary: Color(0xFFF1F5F9),
        secondaryForeground: Color(0xFF0F172A),
        muted: Color(0xFFF1F5F9),
        mutedForeground: Color(0xFF64748B),
        accent: Color(0xFFEEF2FF),
        accentForeground: Color(0xFF1E1B4B),
        destructive: Color(0xFFDC2626),
        destructiveForeground: Colors.white,
        border: lightBorder,
        input: lightBorder,
        ring: primaryIndigo,
      ),
      radius: BorderRadius.circular(14),
    );
  }
}
