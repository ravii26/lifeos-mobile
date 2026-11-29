import 'package:flutter/material.dart';

import '../../data/repositories/life_repository.dart';
import '../../design/appearance.dart';
import '../../design/components.dart';
import '../../design/rings.dart';
import '../../design/scene.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../week/week_data.dart';
import 'day_shape.dart';

/// The morning, as in the frozen design (`morningScreen`): last night as a
/// ring, the morning's own small things to tick, this week's days as dots,
/// then "Start the day" or "Not today". Done: "Off you go." and the next thing.
/// Wins-only words throughout; nothing counts against the person.
class MorningScreen extends StatefulWidget {
  final List<TodayItem> items;
  final ({String slept, String times, String? win})? sleep;

  /// Ticks one thing; the screen shows it at once.
  final Future<void> Function(TodayItem item) onTick;
  final LifeRepository repo;
  final DateTime Function()? clock;

  const MorningScreen({super.key, required this.items, required this.sleep, required this.onTick, required this.repo, this.clock});

  @override
  State<MorningScreen> createState() => _MorningScreenState();
}

class _MorningScreenState extends State<MorningScreen> {
  bool _started = false;
  List<bool>? _week;
  List<String> _weekLabels = const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  int _todayIndex = -1;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  static const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  @override
  void initState() {
    super.initState();
    _loadWeek();
  }

  /// Days this week they started something: one dot each.
  Future<void> _loadWeek() async {
    try {
      final d = WeekData.fromJson(await widget.repo.week());
      if (!mounted) return;
      setState(() {
        _week = [for (final day in d.days) day.done.isNotEmpty];
        _weekLabels = [for (final day in d.days) day.label.isEmpty ? '' : day.label.substring(0, 1)];
        _todayIndex = d.days.indexWhere((x) => x.key == d.todayKey);
      });
    } catch (_) {
      // Quietly absent.
    }
  }

  @override
  Widget build(BuildContext context) => Theme(data: AllyAppearance.themeOf(context), child: Builder(builder: _page));

  Widget _page(BuildContext themed) {
    final c = themed.ac;
    final now = _now;
    final left = widget.items.where((i) => !i.done).length;
    final next = widget.items.where((i) => !i.done).firstOrNull;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Sp.side, Sp.x2, Sp.side, Sp.x5),
              children: _started
                  ? [
                      AllyPageHeader(
                        title: 'Off you go.',
                        sub: left < widget.items.length ? '${widget.items.length - left} of ${widget.items.length} done. The rest of the morning is yours.' : 'The rest of the morning is yours.',
                        scene: SceneKind.dawn,
                        back: true,
                      ),
                      if (next != null)
                        AllyCard(
                          strong: true,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            AllyKick(next.at == null ? 'Next' : 'Next · ${clock(next.at!)}', icon: Icons.arrow_forward_rounded),
                            const SizedBox(height: Sp.x3),
                            Text(next.title, style: AllyType.h2(color: c.ink)),
                          ]),
                        ),
                    ]
                  : [
                      AllyPageHeader(
                        title: 'Good morning',
                        sub: '${_weekdays[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}',
                        scene: SceneKind.dawn,
                        back: true,
                      ),
                      if (widget.sleep != null) _sleepCard(c, widget.sleep!),
                      const SizedBox(height: Sp.x5),
                      AllySectionHead('Your morning', note: widget.items.length == 1 ? 'one small thing' : '${widget.items.length} small things'),
                      const SizedBox(height: Sp.x2),
                      AllyCard(
                        padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x1),
                        child: Column(children: [
                          for (var k = 0; k < widget.items.length; k++) ...[
                            if (k > 0) Divider(color: c.line, height: 1),
                            _row(c, widget.items[k]),
                          ],
                        ]),
                      ),
                      if (_week != null && _week!.length == 7) ...[
                        const SizedBox(height: Sp.x5),
                        const AllySectionHead('This week', note: 'days you started something'),
                        const SizedBox(height: Sp.x2),
                        _weekDots(c),
                      ],
                    ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.side, Sp.x2, Sp.side, Sp.x3),
            child: _started
                ? AllyButton('Back to now', wide: true, onPressed: () => Navigator.of(themed).pop())
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    AllyButton('Start the day', wide: true, onPressed: () => setState(() => _started = true)),
                    AllyButton('Not today', kind: AllyButtonKind.ghost, wide: true, onPressed: () => Navigator.of(themed).pop(false)),
                  ]),
          ),
        ]),
      ),
    );
  }

  Widget _sleepCard(AllyColors c, ({String slept, String times, String? win}) s) {
    // "7h 03" → hours, for the ring against a 9-hour night.
    final m = RegExp(r'(\d+)h (\d+)').firstMatch(s.slept);
    final hours = m == null ? 0.0 : int.parse(m.group(1)!) + int.parse(m.group(2)!) / 60;
    return AllyCard(
      child: Row(children: [
        ProgressRing(value: (hours / 9).clamp(0, 1).toDouble(), color: c.accent, size: 84, stroke: 9, child: Icon(Icons.nightlight_round, color: c.accentInk)),
        const SizedBox(width: Sp.x4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Slept', style: AllyType.eyebrow(color: c.faint)),
            Text(s.slept, style: AllyType.big(color: c.ink, size: 30)),
            const SizedBox(height: 2),
            Text(s.times, style: AllyType.small(color: c.muted)),
            if (s.win != null) Text(s.win!, style: AllyType.small(color: c.accentInk, w: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }

  Widget _row(AllyColors c, TodayItem i) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.x1),
        child: Row(children: [
          AllyCheck(
            done: i.done,
            semanticLabel: i.title,
            onTap: i.done
                ? null
                : () async {
                    setState(() => i.done = true);
                    await widget.onTick(i);
                    if (mounted) setState(() {});
                  },
          ),
          const SizedBox(width: Sp.x2),
          Expanded(child: Text(i.title, style: AllyType.body(color: i.done ? c.faint : c.ink, w: FontWeight.w500))),
          if (i.at != null) Text(clock(i.at!), style: AllyType.num(color: c.faint)),
        ]),
      );

  Widget _weekDots(AllyColors c) => Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Column(children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _week![i] ? c.accentSoft : c.raised,
                  border: i == _todayIndex ? Border.all(color: c.ink, width: 1.5) : null,
                ),
                child: _week![i] ? Center(child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent))) : null,
              ),
              const SizedBox(height: Sp.x1),
              Text(i < _weekLabels.length ? _weekLabels[i] : '', style: AllyType.eyebrow(color: c.faint)),
            ]),
          ),
      ]);
}
