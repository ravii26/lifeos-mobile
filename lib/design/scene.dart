import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';
import 'type.dart';

/// The drawn scenery at the top of each screen, from the frozen design
/// (design/prototype/ally-v8.html, `scene()`): a soft sky, the sun or the
/// moon, a cloud, three hills and a few trees, fading out to the left so the
/// title reads. It follows the moment: dawn, day, evening, night, or quiet
/// (a calm screen like Life or a different day).
enum SceneKind { dawn, day, evening, night, quiet }

/// The moment of the day for [hour]: 5–10 dawn, 10–17 day, 17–20 evening, else night.
SceneKind sceneForHour(int hour) => hour >= 5 && hour < 10
    ? SceneKind.dawn
    : hour >= 10 && hour < 17
        ? SceneKind.day
        : hour >= 17 && hour < 20
            ? SceneKind.evening
            : SceneKind.night;

class _Palette {
  final Color s1, s2, sun, glow, mist;
  final List<Color> hills;
  final Color t1, t2, t3;
  const _Palette(this.s1, this.s2, this.sun, this.glow, this.hills, this.t1, this.t2, this.t3, this.mist);
}

const _light = {
  SceneKind.dawn: _Palette(Color(0xFFF7D9BE), Color(0xFFFBEBD8), Color(0xFFF6C977), Color(0xFFFFE6BC), [Color(0xFFE9D6BC), Color(0xFFD8C1A1), Color(0xFFC5AE8C)], Color(0xFF7F9A6C), Color(0xFF9AB284), Color(0xFFB6C8A2), Color(0xFFFFF6EA)),
  SceneKind.day: _Palette(Color(0xFFE8EFE4), Color(0xFFF7F4EC), Color(0xFFF3D896), Color(0xFFFFF1CF), [Color(0xFFDDE6D0), Color(0xFFC9D7B8), Color(0xFFB4C6A0)], Color(0xFF6F8C5E), Color(0xFF88A475), Color(0xFFA8BF95), Color(0xFFFFFFFF)),
  SceneKind.evening: _Palette(Color(0xFFF3CBB0), Color(0xFFF9E3CF), Color(0xFFF2A86F), Color(0xFFFFD8B3), [Color(0xFFE6C7AC), Color(0xFFD3AD8E), Color(0xFFBE9676)], Color(0xFF9A7F66), Color(0xFFB09479), Color(0xFFC6AD92), Color(0xFFFFF0E2)),
  SceneKind.night: _Palette(Color(0xFFCFC8E6), Color(0xFFE8E3F3), Color(0xFFFFFFFF), Color(0xFFF2EEFF), [Color(0xFFD3CCE6), Color(0xFFBCB3D9), Color(0xFFA69CCB)], Color(0xFF827AAE), Color(0xFF968EC0), Color(0xFFABA4D0), Color(0xFFF5F2FF)),
  SceneKind.quiet: _Palette(Color(0xFFE4ECDA), Color(0xFFF4F5EC), Color(0xFFEFE2B4), Color(0xFFFBF4DA), [Color(0xFFDCE5CF), Color(0xFFC8D6B7), Color(0xFFB3C59E)], Color(0xFF6F8C5E), Color(0xFF8CA77A), Color(0xFFAFC39C), Color(0xFFFFFFFF)),
};

const _dark = {
  SceneKind.dawn: _Palette(Color(0xFF43302C), Color(0xFF594034), Color(0xFFE8B46E), Color(0xFFF0C48A), [Color(0xFF3A2E26), Color(0xFF30261F), Color(0xFF261E19)], Color(0xFF4F6243), Color(0xFF5E7350), Color(0xFF6E8560), Color(0xFF6A5548)),
  SceneKind.day: _Palette(Color(0xFF26352F), Color(0xFF304237), Color(0xFFE3CB8A), Color(0xFFEAD9A8), [Color(0xFF2B3A2C), Color(0xFF243125), Color(0xFF1D281E)], Color(0xFF4F6A45), Color(0xFF5D7A52), Color(0xFF6D8B60), Color(0xFF4A5A50)),
  SceneKind.evening: _Palette(Color(0xFF44292A), Color(0xFF573A31), Color(0xFFE39A66), Color(0xFFEEB487), [Color(0xFF3A2A22), Color(0xFF2F221C), Color(0xFF251B16)], Color(0xFF5A4A3C), Color(0xFF6B5847), Color(0xFF7C6855), Color(0xFF6A4E42)),
  SceneKind.night: _Palette(Color(0xFF211D36), Color(0xFF2C2744), Color(0xFFF4F1FF), Color(0xFFCFC8F5), [Color(0xFF2A2540), Color(0xFF221E35), Color(0xFF1A172A)], Color(0xFF3E3858), Color(0xFF4A4368), Color(0xFF575079), Color(0xFF3A3552)),
  SceneKind.quiet: _Palette(Color(0xFF222D22), Color(0xFF2A372A), Color(0xFFE0D4A6), Color(0xFFE8DFB8), [Color(0xFF253122), Color(0xFF1F291C), Color(0xFF192217)], Color(0xFF5E7A4F), Color(0xFF6F8C5E), Color(0xFF7F9C6E), Color(0xFF3E4A3B)),
};

/// The scenery, 270 × 176 at its design size, fading to the left and bottom.
class AllyScene extends StatelessWidget {
  final SceneKind kind;
  final double width;
  const AllyScene({super.key, required this.kind, this.width = 270});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark || context.ac.bg.computeLuminance() < 0.2;
    final p = (dark ? _dark : _light)[kind]!;
    // Fades to nothing on the left and at the bottom, so it melts into the page
    // (the frozen design's oval mask, as two soft edges).
    return ExcludeSemantics(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x00FFFFFF), Color(0x99FFFFFF), Colors.white],
          stops: [0, 0.38, 0.62],
        ).createShader(r),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
            stops: [0, 0.6, 1],
          ).createShader(r),
          child: SizedBox(
            width: width,
            height: width * 176 / 270,
            child: CustomPaint(painter: _ScenePainter(p, kind)),
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  final _Palette p;
  final SceneKind kind;
  _ScenePainter(this.p, this.kind);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 270;
    canvas.scale(k);
    const w = 270.0, h = 176.0;
    // Sky.
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.s1, p.s2]).createShader(const Rect.fromLTWH(0, 0, w, h)),
    );
    final night = kind == SceneKind.night;
    // Stars at night.
    if (night) {
      final star = Paint()..color = Colors.white.withValues(alpha: 0.85);
      for (final (i, s) in const [(150.0, 40.0), (176.0, 26.0), (238.0, 34.0), (120.0, 62.0), (258.0, 70.0), (200.0, 18.0)].indexed) {
        canvas.drawCircle(Offset(s.$1, s.$2), i.isOdd ? 1 : 1.4, star);
      }
    }
    // The sun, or the moon.
    const c = Offset(205, 78);
    const r = 18.0;
    canvas.drawCircle(c, r * 2.6, Paint()..shader = RadialGradient(colors: [p.glow.withValues(alpha: 0.95), p.glow.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r * 2.6)));
    if (night) {
      canvas.drawCircle(c, r * 0.72, Paint()..color = p.sun);
      canvas.drawCircle(c + const Offset(r * 0.34, -r * 0.22), r * 0.62, Paint()..color = p.s1);
    } else {
      canvas.drawCircle(c, r, Paint()..color = p.sun);
    }
    // A cloud.
    final cloud = Path()
      ..moveTo(120, 60)
      ..quadraticBezierTo(126, 50, 138, 53)
      ..quadraticBezierTo(144, 45, 154, 49)
      ..quadraticBezierTo(166, 49, 166, 60)
      ..close();
    canvas.drawPath(cloud, Paint()..color = p.mist.withValues(alpha: night ? 0.55 : 0.8));
    // Birds at dawn and in the day.
    if (kind == SceneKind.dawn || kind == SceneKind.day) {
      final bird = Paint()
        ..color = p.t1.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round;
      for (final b in const [(150.0, 44.0, 4.0), (168.0, 34.0, 3.0)]) {
        canvas.drawPath(
          Path()
            ..moveTo(b.$1, b.$2)
            ..quadraticBezierTo(b.$1 + b.$3, b.$2 - b.$3, b.$1 + b.$3 * 2, b.$2)
            ..quadraticBezierTo(b.$1 + b.$3 * 3, b.$2 - b.$3, b.$1 + b.$3 * 4, b.$2),
          bird,
        );
      }
    }
    // Three hills.
    canvas.drawPath(
      Path()
        ..moveTo(0, h)
        ..cubicTo(40, 128, 110, 112, 190, 120)
        ..quadraticBezierTo(230, 124, 270, 126)
        ..lineTo(270, h)
        ..close(),
      Paint()..color = p.hills[0],
    );
    canvas.drawPath(
      Path()
        ..moveTo(70, h)
        ..cubicTo(120, 138, 190, 132, 270, 142)
        ..lineTo(270, h)
        ..close(),
      Paint()..color = p.hills[1],
    );
    canvas.drawPath(
      Path()
        ..moveTo(150, h)
        ..cubicTo(200, 154, 240, 152, 270, 158)
        ..lineTo(270, h)
        ..close(),
      Paint()..color = p.hills[2],
    );
    // A few trees.
    void tree(double x, double y, double s, Color a, Color b, Color cc) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(s);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-1.6, -4, 3.2, 22), const Radius.circular(1.6)), Paint()..color = a.withValues(alpha: 0.55));
      canvas.drawOval(Rect.fromCenter(center: const Offset(0, -14), width: 26, height: 34), Paint()..color = a);
      canvas.drawOval(Rect.fromCenter(center: const Offset(-3.5, -18), width: 18, height: 24), Paint()..color = b);
      canvas.drawOval(Rect.fromCenter(center: const Offset(-5, -22), width: 9, height: 12), Paint()..color = cc.withValues(alpha: 0.8));
      canvas.restore();
    }

    if (kind == SceneKind.quiet) {
      // A small sprout instead of trees on a calm screen.
      final stem = Paint()
        ..color = p.t1
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(Path()..moveTo(226, 168)..quadraticBezierTo(228, 146, 236, 128), stem);
      canvas.drawOval(Rect.fromCenter(center: const Offset(224, 142), width: 12, height: 8), Paint()..color = p.t2);
      canvas.drawOval(Rect.fromCenter(center: const Offset(241, 136), width: 14, height: 7), Paint()..color = p.t2);
      canvas.drawOval(Rect.fromCenter(center: const Offset(239, 122), width: 7, height: 14), Paint()..color = p.t3);
    } else {
      tree(222, 134, 1.05, p.t1, p.t2, p.t3);
      tree(244, 142, 0.75, p.t2, p.t3, p.t3);
      tree(192, 146, 0.7, p.t2, p.t3, p.t3);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.kind != kind || old.p != p;
}

/// The top of a screen, as in the frozen design: the scenery on the right,
/// the Ally leaf (or Back), an optional action, then the title and a line.
class AllyPageHeader extends StatelessWidget {
  final String title;
  final String? sub;
  final SceneKind scene;
  final bool back;
  final Widget? trailing;
  const AllyPageHeader({super.key, required this.title, this.sub, required this.scene, this.back = false, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    return SizedBox(
      width: double.infinity,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(right: -Sp.side, top: -6, child: AllyScene(kind: scene, width: math.min(270, MediaQuery.sizeOf(context).width * 0.72))),
        Padding(
          padding: const EdgeInsets.only(bottom: Sp.x4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              height: 40,
              child: Row(children: [
                if (back)
                  IconButton(
                    tooltip: 'Back',
                    padding: EdgeInsets.zero,
                    alignment: Alignment.centerLeft,
                    icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                else ...[
                  Icon(Icons.spa_rounded, size: 20, color: c.accentInk),
                  const SizedBox(width: Sp.x2),
                  Text('Ally', style: AllyType.h3(color: c.ink).copyWith(fontSize: 19)),
                ],
                const Spacer(),
                if (trailing != null) trailing!,
              ]),
            ),
            const SizedBox(height: 14),
            Text(title, style: AllyType.h1(color: c.ink)),
            if (sub != null) ...[
              const SizedBox(height: 2),
              Text(sub!, style: AllyType.body(color: c.muted)),
            ],
          ]),
        ),
      ]),
    );
  }
}
