import 'package:flutter/material.dart';

import '../../core/notifications/agenda_sync.dart';
import '../../core/notifications/moment_backoff.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../firstrun/setup_store.dart';
import '../today/day_shape.dart';

/// The top of You, as in the frozen design (`youScreen`): "When Ally comes to
/// you" with a switch for each moment, then "Your day shape" (up, office,
/// lights out), learned rather than asked. Each opens its full page.
class YouTop extends StatefulWidget {
  final LifeRepository repo;
  final VoidCallback onMoments;
  final VoidCallback onDayShape;
  const YouTop({super.key, required this.repo, required this.onMoments, required this.onDayShape});

  @override
  State<YouTop> createState() => _YouTopState();
}

class _YouTopState extends State<YouTop> {
  static const _rows = [
    ('MORNING', 'Morning message', 'At your wake time'),
    ('FREE', 'Free time', 'When a free window opens'),
    ('DUE', 'Things you asked for', 'At their time, never repeated'),
  ];

  Map<String, bool>? _on;
  Set<String> _stopped = const {};
  ({int wake, int? officeFrom, int? officeTo, int sleep})? _shape;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await SetupStore.moments();
      final b = await MomentBackoff.load();
      if (mounted) setState(() => (_on = {for (final r in _rows) r.$1: SetupStore.allows(m, r.$1)}, _stopped = b.stopped));
    } catch (_) {}
    try {
      final blocks = blocksForWeekday(await widget.repo.daySchedule(), DateTime.now().weekday % 7);
      if (blocks.isEmpty || !mounted) return;
      final office = blocks.where((b) => b.block == 'OFFICE').firstOrNull;
      setState(() => _shape = (wake: blocks.first.start, officeFrom: office?.start, officeTo: office?.end, sleep: blocks.last.end));
    } catch (_) {}
  }

  Future<void> _set(String kind, bool on) async {
    setState(() {
      _on = {...?_on, kind: on};
      if (on) _stopped = {..._stopped}..remove(kind);
    });
    await SetupStore.setMoment(SetupStore.switchFor(kind)!, on);
    if (on) await MomentBackoff.reset(kind);
    await AgendaSync.now();
  }

  static String _h(int m) => m % 60 == 0 ? '${(m ~/ 60) % 24}' : clock(m % (24 * 60));

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    final on = _on;
    final shape = _shape;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AllySectionHead('When Ally comes to you', action: 'More', onAction: widget.onMoments),
      const SizedBox(height: Sp.x2),
      AllyCard(
        padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x1),
        child: Column(children: [
          for (var i = 0; i < _rows.length; i++) ...[
            if (i > 0) Divider(color: c.line, height: 1),
            Row(children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Sp.x2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_rows[i].$2, style: AllyType.body(color: c.ink, w: FontWeight.w600)),
                    Text(_rows[i].$3, style: AllyType.small(color: c.muted)),
                  ]),
                ),
              ),
              AllySwitch(
                value: on != null && on[_rows[i].$1] == true && !_stopped.contains(_rows[i].$1),
                semanticLabel: _rows[i].$2,
                onChanged: on == null ? null : (v) => _set(_rows[i].$1, v),
              ),
            ]),
          ],
        ]),
      ),
      const SizedBox(height: Sp.x2),
      Text('At most 3 a day. Anything you ignore comes less often.', style: AllyType.small(color: c.faint)),
      if (shape != null) ...[
        const SizedBox(height: Sp.x5),
        const AllySectionHead('Your day shape', note: 'learned, not asked'),
        const SizedBox(height: Sp.x2),
        AllyCard(
          onTap: widget.onDayShape,
          child: Row(children: [
            Expanded(child: _stat(c, 'Up', clock(shape.wake))),
            if (shape.officeFrom != null && shape.officeTo != null) Expanded(child: _stat(c, 'Office', '${_h(shape.officeFrom!)} – ${_h(shape.officeTo!)}')),
            Expanded(child: _stat(c, 'Lights out', clock(shape.sleep % (24 * 60)))),
          ]),
        ),
      ],
    ]);
  }

  Widget _stat(AllyColors c, String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: AllyType.eyebrow(color: c.faint)),
        Text(value, style: AllyType.h3(color: c.ink).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      ]);
}
