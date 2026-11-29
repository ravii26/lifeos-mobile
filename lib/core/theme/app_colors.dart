import 'package:flutter/material.dart';

/// Older colour tokens (older screens and the home widget use these). Since
/// 29 Nov their values follow the frozen design: warm charcoal, cream, sage.
/// Fields are mutable statics — call [AppColors.apply] whenever mode/accent
/// changes, then rebuild the widget tree.
class AppColors {
  AppColors._();

  static bool isLight = false;

  // Surfaces
  static Color bg = const Color(0xFF13120F);
  static Color surface1 = const Color(0xFF1D1B17);
  static Color surface2 = const Color(0xFF1D1B17);
  static Color surface3 = const Color(0xFF26231E);
  static Color surface4 = const Color(0xFF2C2924);
  static Color inset = const Color(0xFF1A1814);

  // Hairlines — Nocturne: deep rail #2A2B2E
  static Color line = const Color(0x332A2B2E);
  static Color line2 = const Color(0x55454652);
  static Color line3 = const Color(0x88454652);

  // Text — on-surface / on-surface-variant
  static Color tx = const Color(0xFFF1ECE2);
  static Color tx2 = const Color(0xFFABA394);
  static Color tx3 = const Color(0xFF8E8778);
  static Color tx4 = const Color(0xFF454652);

  // Glass recipe (kept for compatibility; Nocturne is flat — avoid glass)
  static Color glassBg = const Color(0x941F2022);
  static Color glassBg2 = const Color(0xA8292A2C);
  static Color glassBorder = const Color(0x1AFFFFFF);

  // Accent (driven by AppAccent — defaults to Nocturne slate-indigo)
  static Color accent = const Color(0xFF8DB07A);
  static Color accent2 = const Color(0xFF8DB07A);
  static Color accentInk = const Color(0xFF10170C);
  static Color accentSoft = const Color(0x248DB07A);
  static Color accentLine = const Color(0x598DB07A);
  static Color accentGlow = const Color(0x388DB07A);

  // Life-area hues (mode-independent)
  static const career = Color(0xFF8FA2FF);       // primary-container
  static const health = Color(0xFF92D5A7);       // secondary (sage)
  static const mind = Color(0xFFB9C3FF);         // primary
  static const finance = Color(0xFFFFB780);      // tertiary (ochre)
  static const relationships = Color(0xFFFFB4AB);
  static const creative = Color(0xFFE1975C);

  // Semantic
  static const danger = Color(0xFFFFB4AB);
  static const warn = Color(0xFFFFB780);
  static const ok = Color(0xFF92D5A7);

  /// Swap the whole palette for the given mode + accent.
  static void apply({required bool light, required AppAccent accent}) {
    isLight = light;
    AppColors.accent = accent.color;
    AppColors.accent2 = accent.color;
    AppColors.accentInk = accent.ink;
    AppColors.accentSoft = accent.soft;
    AppColors.accentLine = accent.line;
    AppColors.accentGlow = accent.glow;

    if (light) {
      bg = const Color(0xFFF8F4EC);
      surface1 = const Color(0xFFFFFDF8);
      surface2 = const Color(0xFFFFFDF8);
      surface3 = const Color(0xFFF1ECE2);
      surface4 = const Color(0xFFECE5D8);
      inset = const Color(0xFFF1ECE2);
      line = const Color(0x22000000);
      line2 = const Color(0x33000000);
      line3 = const Color(0x55000000);
      tx = const Color(0xFF29251E);
      tx2 = const Color(0xFF6E675A);
      tx3 = const Color(0xFF7A7264);
      tx4 = const Color(0xFFBBBBB0);
      glassBg = const Color(0x9EF9F9F7);
      glassBg2 = const Color(0xBDFFFFFF);
      glassBorder = const Color(0x14000000);
    } else {
      bg = const Color(0xFF13120F);
      surface1 = const Color(0xFF1D1B17);
      surface2 = const Color(0xFF1D1B17);
      surface3 = const Color(0xFF26231E);
      surface4 = const Color(0xFF2C2924);
      inset = const Color(0xFF1A1814);
      line = const Color(0x332A2B2E);
      line2 = const Color(0x55454652);
      line3 = const Color(0x88454652);
      tx = const Color(0xFFF1ECE2);
      tx2 = const Color(0xFFABA394);
      tx3 = const Color(0xFF8E8778);
      tx4 = const Color(0xFF454652);
      glassBg = const Color(0x941F2022);
      glassBg2 = const Color(0xA8292A2C);
      glassBorder = const Color(0x1AFFFFFF);
    }
  }
}

/// A selectable accent with its ink/soft/line/glow derivations.
class AppAccent {
  final Color color;
  final Color ink;
  final Color soft;
  final Color line;
  final Color glow;

  const AppAccent({
    required this.color,
    required this.ink,
    required this.soft,
    required this.line,
    required this.glow,
  });

  /// The default accent: Plum's peach.
  static const nocturne = AppAccent(
    color: Color(0xFF8DB07A),
    ink: Color(0xFF10170C),
    soft: Color(0x248DB07A),
    line: Color(0x598DB07A),
    glow: Color(0x388DB07A),
  );

  /// All legacy accents remapped to Nocturne palette tokens.
  static const chartreuse = nocturne; // was chartreuse, now remapped

  static const teal = AppAccent(
    color: Color(0xFF92D5A7),
    ink: Color(0xFF00391E),
    soft: Color(0x2192D5A7),
    line: Color(0x5992D5A7),
    glow: Color(0x3892D5A7),
  );

  static const blue = AppAccent(
    color: Color(0xFF8FA2FF),
    ink: Color(0xFF1F348B),
    soft: Color(0x268FA2FF),
    line: Color(0x668FA2FF),
    glow: Color(0x478FA2FF),
  );

  static const purple = AppAccent(
    color: Color(0xFFB9C3FF),
    ink: Color(0xFF0D267F),
    soft: Color(0x26B9C3FF),
    line: Color(0x66B9C3FF),
    glow: Color(0x47B9C3FF),
  );

  static const orange = AppAccent(
    color: Color(0xFFFFB780),
    ink: Color(0xFF4E2600),
    soft: Color(0x26FFB780),
    line: Color(0x66FFB780),
    glow: Color(0x47FFB780),
  );

  static const all = [nocturne, teal, blue, purple, orange];

  static AppAccent fromHex(String? hex) {
    if (hex == null) return nocturne;
    final v = hex.toUpperCase().replaceAll('#', '');
    for (final a in all) {
      if (a.color.toARGB32().toRadixString(16).substring(2).toUpperCase() ==
          v) {
        return a;
      }
    }
    return nocturne;
  }
}
