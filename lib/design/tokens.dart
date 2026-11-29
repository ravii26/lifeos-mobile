import 'package:flutter/material.dart';

/// Ally design tokens: the frozen design (design/prototype/ally-v8.html, the
/// locked prototype), warm cream and sage in light, warm charcoal in dark.
///
/// Colours live in a [ThemeExtension] so both themes work through
/// `Theme.of(context)`. Read them with `context.ac`.
///
/// - [accent] (sage): the main button, ticks, switches, progress you made.
/// - [free] (warm amber): free time and the day dial's glow, kept from the
///   earlier look on purpose (the founder likes the dial, 29 Nov).
/// - [tintTop]/[tintBottom]/[tintLine]: the one card that matters now (the
///   frozen design's sage card).
@immutable
class AllyColors extends ThemeExtension<AllyColors> {
  /// Behind the app, outside the phone column on wide screens.
  final Color page;
  final Color bg;
  final Color surface;
  final Color raised;
  final Color line;

  final Color ink;
  final Color muted;
  final Color faint;

  /// Warm amber: free time and the day dial.
  final Color free;

  /// Amber that is readable as text on [bg].
  final Color freeInk;

  /// Text on an amber fill.
  final Color onFree;
  final Color freeSoft;

  /// Sage: the main action, ticks, switches.
  final Color accent;

  /// Sage readable as text, and the selected tab.
  final Color accentInk;

  /// Text and icons on a sage fill.
  final Color onAccent;
  final Color accentSoft;

  /// The card that matters now: a soft sage wash.
  final Color tintTop;
  final Color tintBottom;
  final Color tintLine;

  /// Under cards in light; nothing in dark.
  final Color shadow;

  /// Ticks only.
  final Color done;

  /// A missed reminder or a destructive action only.
  final Color warn;
  final Color warnSoft;

  /// The palette a person's areas draw from, by position. Never tied to a
  /// named area: each person makes their own areas.
  final List<Color> areas;

  const AllyColors({
    required this.page,
    required this.bg,
    required this.surface,
    required this.raised,
    required this.line,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.free,
    required this.freeInk,
    required this.onFree,
    required this.freeSoft,
    required this.accent,
    required this.accentInk,
    required this.onAccent,
    required this.accentSoft,
    required this.tintTop,
    required this.tintBottom,
    required this.tintLine,
    required this.shadow,
    required this.done,
    required this.warn,
    required this.warnSoft,
    required this.areas,
  });

  static const dark = AllyColors(
    page: Color(0xFF0D0C0A),
    bg: Color(0xFF13120F),
    surface: Color(0xFF1D1B17),
    raised: Color(0xFF26231E),
    line: Color(0xFF2C2924),
    ink: Color(0xFFF1ECE2),
    muted: Color(0xFFABA394),
    faint: Color(0xFF8E8778), // the design's 7C7567 is under 4.5:1 on bg
    free: Color(0xFFD9A066),
    freeInk: Color(0xFFE8B46E),
    onFree: Color(0xFF1B1203),
    freeSoft: Color(0xFF2A2219),
    accent: Color(0xFF8DB07A),
    accentInk: Color(0xFFA9C895),
    onAccent: Color(0xFF10170C),
    accentSoft: Color(0xFF242B1F),
    tintTop: Color(0xFF212720),
    tintBottom: Color(0xFF1D221B),
    tintLine: Color(0xFF34402E),
    shadow: Color(0x00000000),
    done: Color(0xFF8DB07A),
    warn: Color(0xFFE39A7B),
    warnSoft: Color(0xFF2E211B),
    areas: [
      Color(0xFF8DB07A), // sage
      Color(0xFFD9A066), // amber
      Color(0xFFA79FD6), // lavender
      Color(0xFFD48A76), // clay
      Color(0xFF7FB3AC), // teal
      Color(0xFFD49AAE), // rose
      Color(0xFFC9B06A), // ochre
      Color(0xFF9C9486), // stone
    ],
  );

  static const light = AllyColors(
    page: Color(0xFFF3EEE4),
    bg: Color(0xFFF8F4EC),
    surface: Color(0xFFFFFDF8),
    raised: Color(0xFFF1ECE2),
    line: Color(0xFFECE5D8),
    ink: Color(0xFF29251E),
    muted: Color(0xFF6E675A),
    faint: Color(0xFF716A5C), // the design's A29A8C is under 4.5:1 on bg
    free: Color(0xFFC98A4B),
    freeInk: Color(0xFF9A5F24),
    onFree: Color(0xFF1B1203),
    freeSoft: Color(0xFFFBEBD0),
    accent: Color(0xFF5E7A4F),
    accentInk: Color(0xFF4B653F),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE5ECDC),
    tintTop: Color(0xFFEEF2E7),
    tintBottom: Color(0xFFE6ECDE),
    tintLine: Color(0xFFDCE5D0),
    shadow: Color(0x2E3C2D14),
    done: Color(0xFF5E7A4F),
    warn: Color(0xFFB4532F),
    warnSoft: Color(0xFFFBE7DC),
    areas: [
      Color(0xFF5E7A4F), // sage
      Color(0xFFA86C2C), // amber
      Color(0xFF7D73B5), // lavender
      Color(0xFFB5644E), // clay
      Color(0xFF4F8C85), // teal
      Color(0xFFB0627C), // rose
      Color(0xFF85702A), // ochre
      Color(0xFF857D6F), // stone
    ],
  );

  /// The colour for a person's area at [index] in their list.
  Color area(int index) => areas[index.abs() % areas.length];

  @override
  AllyColors copyWith() => this;

  @override
  AllyColors lerp(ThemeExtension<AllyColors>? other, double t) {
    if (other is! AllyColors) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AllyColors(
      page: c(page, other.page),
      bg: c(bg, other.bg),
      surface: c(surface, other.surface),
      raised: c(raised, other.raised),
      line: c(line, other.line),
      ink: c(ink, other.ink),
      muted: c(muted, other.muted),
      faint: c(faint, other.faint),
      free: c(free, other.free),
      freeInk: c(freeInk, other.freeInk),
      onFree: c(onFree, other.onFree),
      freeSoft: c(freeSoft, other.freeSoft),
      accent: c(accent, other.accent),
      accentInk: c(accentInk, other.accentInk),
      onAccent: c(onAccent, other.onAccent),
      accentSoft: c(accentSoft, other.accentSoft),
      tintTop: c(tintTop, other.tintTop),
      tintBottom: c(tintBottom, other.tintBottom),
      tintLine: c(tintLine, other.tintLine),
      shadow: c(shadow, other.shadow),
      done: c(done, other.done),
      warn: c(warn, other.warn),
      warnSoft: c(warnSoft, other.warnSoft),
      areas: [
        for (var i = 0; i < areas.length; i++)
          c(areas[i], other.areas[i % other.areas.length]),
      ],
    );
  }
}

extension AllyContext on BuildContext {
  /// Ally colours for the current theme.
  AllyColors get ac =>
      Theme.of(this).extension<AllyColors>() ?? AllyColors.dark;
}

/// Spacing steps. Use these, not new numbers.
class Sp {
  Sp._();
  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x5 = 24.0;
  static const x6 = 32.0;

  /// Side padding of every screen (the frozen design's 20).
  static const side = 20.0;
}

/// Corner radii (the frozen design: cards 22, buttons 14, sheets 28).
class Rad {
  Rad._();
  static const tag = 8.0;
  static const chip = 14.0;
  static const button = 14.0;
  static const card = 22.0;
  static const sheet = 28.0;
}

/// Motion: four durations, two curves, one stagger.
class Motion {
  Motion._();

  /// Press feedback.
  static const d1 = Duration(milliseconds: 120);

  /// State changes: a chip, a switch, a colour.
  static const d2 = Duration(milliseconds: 220);

  /// Things arriving: a screen, a card, a toast.
  static const d3 = Duration(milliseconds: 380);

  /// Things that fill: rings, bars, the dial.
  static const d4 = Duration(milliseconds: 720);

  static const stagger = Duration(milliseconds: 45);

  static const ease = Cubic(0.2, 0.7, 0.2, 1);

  /// Overshoots a little; for things that settle into place.
  static const spring = Cubic(0.3, 1.36, 0.5, 1);

  /// True when the phone asks for less motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [d], or no time at all when the phone asks for less motion.
  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}
