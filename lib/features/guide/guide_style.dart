import 'package:flutter/material.dart';

/// Ally's look (step 8, ADR 0021): the day as a shape, one thing as a sentence,
/// nothing that counts against you. Paper in the day, near-black at night.
/// Instrument Sans for everything you tap, the same face, regular, for Ally's voice.
///
/// Colours are getters because they follow the phone's light/dark setting;
/// [dark] is set once at the app root (see main.dart) and the tree is rebuilt
/// when it changes.
///
/// 29 Nov: the values follow the frozen design (warm cream and sage, warm charcoal at night),
/// so the few older screens left match the rest until they are rebuilt.
/// Dark only for now, so [dark] starts true and the night values are what ship.
class G {
  static bool dark = true;

  static Color _p(int light, int night) => Color(dark ? night : light);

  // — Surfaces —
  /// Base canvas: plum background
  static Color get bg => _p(0xFFF8F4EC, 0xFF13120F);

  /// Raised surface: cards and second-choice buttons
  static Color get card => _p(0xFFFFFDF8, 0xFF1D1B17);

  /// Same level as a card
  static Color get surface => _p(0xFFFFFDF8, 0xFF1D1B17);

  /// One step up: soft plum
  static Color get surfaceHigh => _p(0xFFF1ECE2, 0xFF26231E);

  /// Set into the background
  static Color get inset => _p(0xFFF1ECE2, 0xFF1A1814);

  // — Text —
  /// Ivory body text
  static Color get ink => _p(0xFF29251E, 0xFFF1ECE2);

  /// Supporting text
  static Color get muted => _p(0xFF6E675A, 0xFFABA394);

  /// Quietest text that still reads on plum
  static Color get faint => _p(0xFF716A5C, 0xFF8E8778);

  // — Hairlines —
  static Color get line => _p(0xFFECE5D8, 0xFF2C2924);

  /// Softer hairline for section dividers
  static Color get lineSoft => _p(0xFFF1ECE2, 0xFF221F1B);

  // — Semantic —
  /// Peach: the one thing that matters on a screen
  static Color get accent => _p(0xFF5E7A4F, 0xFF8DB07A);

  static Color get accentStrong => _p(0xFF4B653F, 0xFFA9C895);

  /// Finished and kept: peach too, so a tick never looks like a score
  static Color get good => _p(0xFF5E7A4F, 0xFF8DB07A);

  static Color get goodSoft => _p(0xFFE5ECDC, 0xFF242B1F);

  static Color get carried => _p(0xFFC98A4B, 0xFFD9A066);

  /// The ink colour on peach and ivory fills
  static Color get onInk => _p(0xFFFFFFFF, 0xFF10170C);

  // — Backward-compatibility aliases (old G getters used across the codebase) —
  /// Alias for [card] — slightly raised surface.
  static Color get soft => card;
  /// Alias for [card] — tinted background surface.
  static Color get tint => card;
  /// Alias for [ink] — ink on tinted surface.
  static Color get tintInk => ink;


  /// Parts of the day.
  static Color part(String block) => switch (block) {
        'MORNING' => const Color(0xFFC28A2C),
        'COMMUTE' => const Color(0xFF7C8A5A),
        'OFFICE' => const Color(0xFF5E6E80),
        'GYM' => const Color(0xFFB0533C),
        'EVENING' => const Color(0xFF5C55B5),
        'NIGHT' => const Color(0xFF4A5282),
        _ => const Color(0xFF8A8980),
      };

  // — Typography helpers —

  /// Instrument Sans — Ally's voice for headlines.
  static TextStyle display(double size,
          {Color? color, FontWeight w = FontWeight.w400}) =>
      TextStyle(fontFamily: 'Albert Sans', 
          fontSize: size,
          fontWeight: FontWeight.w400,
          color: color ?? ink,
          height: size >= 28 ? 1.17 : 1.35,
          letterSpacing: size >= 28 ? -0.015 * size : 0);

  /// Instrument Sans — system text, tasks, labels, action targets.
  static TextStyle text(double size,
          {Color? color,
          FontWeight w = FontWeight.w400,
          double height = 1.5,
          double letterSpacing = 0}) =>
      TextStyle(fontFamily: 'Albert Sans', 
          fontSize: size,
          fontWeight: w,
          color: color ?? ink,
          height: height,
          letterSpacing: letterSpacing);

  /// Ally's own voice: plain sans, used for the one sentence that matters.
  static TextStyle voice(double size, {Color? color}) =>
      TextStyle(fontFamily: 'Albert Sans', 
          fontSize: size,
          color: color ?? muted,
          height: size >= 28 ? 1.17 : 1.4,
          letterSpacing: 0);

  /// Small label — Instrument Sans, 500 weight, 0.04em tracking.
  static TextStyle label(
          {double size = 12,
          Color? color,
          FontWeight w = FontWeight.w500,
          double letterSpacing = 0.04}) =>
      TextStyle(fontFamily: 'Albert Sans', 
          // Older screens ask for 10 and 11, which is too small to read comfortably.
          fontSize: size < 13 ? 13 : size,
          fontWeight: w,
          color: color ?? faint,
          height: 1.2,
          letterSpacing: size * letterSpacing);

  /// Large numeral: light weight, tight tracking.
  static TextStyle numeral(double size, {Color? color}) =>
      TextStyle(fontFamily: 'Albert Sans', 
          fontSize: size,
          fontWeight: FontWeight.w400,
          color: color ?? ink,
          height: 1.1,
          letterSpacing: -0.02 * size);
}

// ─── Shared Components ────────────────────────────────────────────────────────

/// Ally's mark: three circles, peach at the centre.
class AllyOrb extends StatelessWidget {
  final double size;
  const AllyOrb({super.key, this.size = 54});

  Widget _ring(double scale, Color color, [Widget? child]) => Container(
        width: size * scale,
        height: size * scale,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        child: child,
      );

  @override
  Widget build(BuildContext context) =>
      _ring(1, G.inset, _ring(0.72, G.surfaceHigh, _ring(0.44, G.accent)));
}

/// A rounded button. [primary] is the single main action on a screen.
class GPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  const GPill(this.label, {super.key, this.onTap, this.primary = false});

  @override
  Widget build(BuildContext context) {
    final height = primary ? 66.0 : 54.0;
    return SizedBox(
      height: height,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: primary ? G.ink : G.card,
          disabledBackgroundColor: (primary ? G.ink : G.card).withValues(alpha: 0.5),
          foregroundColor: primary ? G.onInk : G.ink,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(height / 2)),
        ),
        // Three pills share a row on a 360-wide phone: shrink the word, never cut it.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: G.text(primary ? 20 : 17,
                w: primary ? FontWeight.w600 : FontWeight.w500,
                color: primary ? G.onInk : G.ink,
                height: 1.2),
          ),
        ),
      ),
    );
  }
}

/// Top bar of a pushed page: only the back arrow and any actions. The page's
/// big title ([GTitle]) sits in the body and scrolls with it.
PreferredSizeWidget gBar({List<Widget>? actions}) => AppBar(
      backgroundColor: G.bg,
      surfaceTintColor: G.bg,
      foregroundColor: G.ink,
      elevation: 0,
      actions: actions,
    );

/// A page's big title and, optionally, one plain line under it.
class GTitle extends StatelessWidget {
  final String text;
  final String? sub;
  final double size;
  const GTitle(this.text, {super.key, this.sub, this.size = 44});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: G.text(size, w: FontWeight.w600, height: 1.05, letterSpacing: -size * 0.03)),
          if (sub != null) ...[
            const SizedBox(height: 10),
            Text(sub!, style: G.text(18, color: G.muted, height: 1.35)),
          ],
        ]),
      );
}

/// A raised rounded card. Tappable when [onTap] or [onLongPress] is given.
class GCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  const GCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = const EdgeInsets.only(bottom: 10),
    this.color,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Material(
          color: color ?? G.card,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child)),
          ),
        ),
      );
}

/// One plain sentence in a card for a list with nothing in it.
class GEmpty extends StatelessWidget {
  final String text;
  const GEmpty(this.text, {super.key});

  @override
  Widget build(BuildContext context) => GCard(child: Text(text, style: G.text(18, color: G.muted, height: 1.35)));
}

/// The primary button: a full-width ivory pill, or a quiet one.
class GButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final IconData? icon;
  const GButton(this.label,
      {super.key, this.onTap, this.primary = true, this.icon});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: primary ? G.ink : G.card,
          disabledBackgroundColor: (primary ? G.ink : G.card).withValues(alpha: 0.5),
          foregroundColor: primary ? G.onInk : G.ink,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: primary ? G.onInk : G.ink),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: G.text(18,
                    w: FontWeight.w500, color: primary ? G.onInk : G.ink, height: 1.2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A thin hairline — ink sinking into dark paper.
class GLine extends StatelessWidget {
  final double opacity;
  const GLine({super.key, this.opacity = 1});
  @override
  Widget build(BuildContext context) =>
      Container(height: 0.5, color: G.lineSoft.withValues(alpha: opacity));
}

/// Top app bar — Nocturne editorial style.
/// Bedtime icon or back arrow + title (plain sans) + subtitle, trailing slot.
class GTopBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? leading;
  final bool showBack;

  const GTopBar(
    this.title, {
    super.key,
    this.subtitle,
    this.trailing,
    this.leading,
    this.showBack = false,
  });

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: G.bg,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                // Leading: back button or bedtime icon in accent
                if (leading != null)
                  leading!
                else if (showBack || Navigator.of(context).canPop())
                  IconButton(
                    icon: Icon(Icons.arrow_back_rounded, size: 24, color: G.ink),
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                else
                  const AllyOrb(size: 26),
                const SizedBox(width: 10),
                // Title + subtitle
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: G.text(21, w: FontWeight.w500, height: 1.2)),
                      if (subtitle != null)
                        Text(subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: G.text(15, color: G.muted, height: 1.25)),
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimal reassurance status capsule — a hairline border, no fill.
/// "All calm. Rest now."
class GStatusCapsule extends StatelessWidget {
  final String text;
  final String? trailingText;
  const GStatusCapsule(this.text, {super.key, this.trailingText});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: G.inset.withValues(alpha: 0.5),
        border: Border.all(color: G.lineSoft),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
              width: 6,
              height: 6,
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: G.good)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: G.voice(13.5, color: G.muted)),
          ),
          if (trailingText != null)
            Text(trailingText!,
                style: G.label(size: 11, color: G.faint)),
        ],
      ),
    );
  }
}

/// Ally's voice whisper — left accent bar, plain sans, no card boundary.
class GVoiceCard extends StatelessWidget {
  final String text;
  final String? meta;
  const GVoiceCard(this.text, {super.key, this.meta});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
          width: 2,
          height: 60,
          decoration: BoxDecoration(
              color: G.accent.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(1))),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('"$text"',
                style: G.voice(15,
                    color: G.muted)),
            if (meta != null) ...[
              const SizedBox(height: 4),
              Text(meta!, style: G.label(size: 11, color: G.faint)),
            ],
          ],
        ),
      ),
    ]);
  }
}

/// The day as a shape: one thin band per part of the day, the current one raised
/// and a marker at the minute it is now. Boundaries are the usual day (06, 9:30,
/// 19, 22) until the schedule itself is sent with the right-now answer.
class DayStrip extends StatelessWidget {
  final DateTime now;
  const DayStrip({super.key, required this.now});

  static const _parts = [
    ('MORNING', 6.0, 9.5, 'Morning'),
    ('OFFICE', 9.5, 19.0, 'Day'),
    ('EVENING', 19.0, 22.0, 'Evening'),
    ('NIGHT', 22.0, 24.0, 'Night'),
  ];

  static String partOf(DateTime t) {
    final h = t.hour + t.minute / 60;
    for (final p in _parts) {
      if (h >= p.$2 && h < p.$3) return p.$1;
    }
    return 'NIGHT';
  }

  static String partName(String p) => switch (p) {
        'MORNING' => 'Morning',
        'OFFICE' => 'Day', // the strip says Day; not everyone works in an office
        'EVENING' => 'Evening',
        _ => 'Night',
      };

  @override
  Widget build(BuildContext context) {
    final h = now.hour + now.minute / 60;
    final current = partOf(now);
    return Column(children: [
      SizedBox(
        height: 6,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < _parts.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              flex: ((_parts[i].$3 - _parts[i].$2) * 10).round(),
              child: LayoutBuilder(builder: (_, c) {
                final p = _parts[i];
                final isNow = p.$1 == current;
                final frac =
                    ((h - p.$2) / (p.$3 - p.$2)).clamp(0.0, 1.0);
                final past = h >= p.$3;
                return Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.bottomLeft,
                    children: [
                      Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: isNow
                              ? G.accentStrong.withValues(alpha: 0.7)
                              : G.part(p.$1).withValues(
                                  alpha: past ? 0.25 : 0.5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      if (isNow)
                        Positioned(
                          left: (c.maxWidth * frac).clamp(0.0,
                              c.maxWidth - 8).toDouble(),
                          bottom: -3,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: G.accent,
                            ),
                          ),
                        ),
                    ]);
              }),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 0; i < _parts.length; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            flex: ((_parts[i].$3 - _parts[i].$2) * 10).round(),
            child: Text(_parts[i].$4,
                style: G.label(
                    size: 10,
                    color: _parts[i].$1 == current
                        ? G.accent
                        : G.faint)),
          ),
        ],
      ]),
    ]);
  }
}

/// A list row: title, one muted line, and a plain-word action on the right.
/// Hairline below; no chevrons, no cards.
class GRow extends StatelessWidget {
  final String title;
  final String sub;
  final String action;
  final VoidCallback onTap;
  final bool last;
  const GRow(this.title, this.sub, this.onTap,
      {super.key, this.action = 'Open', this.last = false});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            border: Border(
                top: BorderSide(color: G.surfaceHigh),
                bottom: last
                    ? BorderSide(color: G.surfaceHigh)
                    : BorderSide.none),
          ),
          child:
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: G.text(19, height: 1.3)),
                    if (sub.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(sub,
                              style: G.text(16,
                                  color: G.muted, height: 1.35))),
                  ]),
            ),
            const SizedBox(width: 12),
            Text(action, style: G.text(16, color: G.accent, height: 1.2)),
          ]),
        ),
      );
}

/// A small section heading between groups of rows.
class GHeading extends StatelessWidget {
  final String text;
  const GHeading(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Text(text, style: G.text(17, color: G.muted, height: 1.25)));
}

/// Folded accordion section — Nocturne Plan screen pattern.
class GFoldSection extends StatefulWidget {
  final Widget header;
  final Widget content;
  final bool initiallyExpanded;

  const GFoldSection({
    super.key,
    required this.header,
    required this.content,
    this.initiallyExpanded = false,
  });

  @override
  State<GFoldSection> createState() => _GFoldSectionState();
}

class _GFoldSectionState extends State<GFoldSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _expand;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _open = widget.initiallyExpanded;
    _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 220),
        value: _open ? 1 : 0);
    _expand = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _ctrl.forward() : _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: G.inset.withValues(alpha: 0.5),
        border: Border.all(color: G.lineSoft, width: 0.5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Expanded(child: widget.header),
                RotationTransition(
                  turns: Tween(begin: 0.0, end: 0.5).animate(_expand),
                  child: Icon(Icons.keyboard_arrow_down_rounded,
                      size: 18, color: G.faint),
                ),
              ]),
            ),
          ),
          SizeTransition(
            sizeFactor: _expand,
            child: Column(children: [
              Container(height: 0.5, color: G.lineSoft),
              Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: widget.content),
            ]),
          ),
        ],
      ),
    );
  }
}
