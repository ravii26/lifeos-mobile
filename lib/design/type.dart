import 'package:flutter/material.dart';

/// Ally type, from the frozen design (design/prototype/ally-v8.html): one
/// family, Albert Sans, for everything, with tabular figures for times.
/// Scale: 28, 20, 17, 15.5, 14, 13.
///
/// Bundled under `assets/fonts/` as a variable font, so nothing is downloaded
/// at runtime. Weight is set on the font's own axis as well as through
/// [FontWeight], which is what a variable font needs.
class AllyType {
  AllyType._();

  static const displayFamily = 'Albert Sans';
  static const textFamily = 'Albert Sans';
  static const monoFamily = 'Albert Sans';

  static List<FontVariation> _wght(FontWeight w) =>
      [FontVariation.weight(w.value.toDouble())];

  static TextStyle _style(double size, FontWeight w, double tracking, double height, Color? color) => TextStyle(
        fontFamily: textFamily,
        fontSize: size,
        fontWeight: w,
        fontVariations: _wght(w),
        letterSpacing: tracking,
        height: height,
        color: color,
      );

  static const _tabular = [FontFeature.tabularFigures()];

  /// Greeting or page title.
  static TextStyle h1({Color? color}) => _style(28, FontWeight.w700, -0.7, 34 / 28, color);

  /// Card or sheet title.
  static TextStyle h2({Color? color}) => _style(20, FontWeight.w700, -0.4, 26 / 20, color);

  /// A section heading inside a page ("Today", "Your life", "Kept alive").
  static TextStyle h3({Color? color}) => _style(17, FontWeight.w700, -0.2, 23 / 17, color);

  /// The big number: free minutes, a timer.
  static TextStyle big({Color? color, double size = 36}) =>
      _style(size, FontWeight.w700, -0.03 * size, 1, color).copyWith(fontFeatures: _tabular);

  /// Everything you read and tap.
  static TextStyle body({Color? color, FontWeight w = FontWeight.w400}) => _style(15.5, w, 0, 22 / 15.5, color);

  static TextStyle small({Color? color, FontWeight w = FontWeight.w400}) => _style(14, w, 0, 20 / 14, color);

  /// A small label above a group or a card ("Today", "Free at 18:30").
  /// Sentence case, never capitals (the frozen design's caption).
  static TextStyle eyebrow({Color? color}) =>
      _style(13, FontWeight.w600, 0, 17 / 13, color).copyWith(fontFeatures: _tabular);

  /// Times and durations, so columns line up.
  static TextStyle num({Color? color, double size = 14}) =>
      _style(size, FontWeight.w600, -0.02 * size, 1.3, color).copyWith(fontFeatures: _tabular);
}
