import 'package:flutter/material.dart';

import '../../core/life/calendar.dart';

import '../../core/notifications/agenda_sync.dart';
import '../../core/notifications/moment_backoff.dart';
import '../../core/notifications/moment_tuning.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../firstrun/setup_store.dart';
import 'you_page.dart';

/// "When Ally speaks up": the messages Ally sends, each with a switch. The same
/// switches as first-time setup, changeable any time. A message that stopped
/// after being ignored says so here, and turning it on starts it afresh.
class MomentsPage extends StatefulWidget {
  /// For tests: skip rescheduling the phone's messages.
  final Future<void> Function()? resync;
  const MomentsPage({super.key, this.resync});

  @override
  State<MomentsPage> createState() => _MomentsPageState();
}

class _MomentsPageState extends State<MomentsPage> {
  static const _rows = [
    ('MORNING', 'Morning message', "Today's planned things, at your wake time"),
    ('FREE', 'Free time', 'Asks your energy, then offers one thing or rest'),
    ('DUE', 'Things you asked for', 'Your planned things at their time, and what is due'),
  ];

  Map<String, bool>? _on;
  Set<String> _stopped = const {};
  List<QuietTime> _quiet = const [];
  List<String> _learned = const [];
  // The phone's calendar, read only (OF7, OF12, LN8).
  bool? _calendar;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await SetupStore.moments();
    final b = await MomentBackoff.load();
    final q = await QuietTimes.load();
    final l = await MomentTuning.learned();
    // The calendar's status never holds the page back.
    CalendarAccess.granted().then((cal) {
      if (mounted) setState(() => _calendar = cal);
    });
    if (!mounted) return;
    setState(() {
      _on = {for (final r in _rows) r.$1: SetupStore.allows(m, r.$1)};
      _stopped = b.stopped;
      _quiet = q;
      _learned = l;
    });
  }

  static String _hm(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';

  Future<void> _addQuiet(BuildContext themed) async {
    var label = 'Riding';
    final from = await showTimePicker(context: themed, initialTime: const TimeOfDay(hour: 9, minute: 30), helpText: 'Quiet from');
    if (from == null || !themed.mounted) return;
    final to = await showTimePicker(context: themed, initialTime: TimeOfDay(hour: (from.hour + 1) % 24, minute: from.minute), helpText: 'Until');
    if (to == null || !themed.mounted) return;
    final named = await showAllySheet<String>(
      themed,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('What is this time?', style: AllyType.h2(color: ctx.ac.ink)),
        const SizedBox(height: Sp.x3),
        TextFormField(initialValue: label, maxLength: 40, style: AllyType.body(color: ctx.ac.ink), decoration: const InputDecoration(counterText: ''), onChanged: (v) => label = v),
        const SizedBox(height: Sp.x3),
        AllyButton('Keep it', wide: true, onPressed: () => Navigator.of(ctx).pop(label.trim().isEmpty ? 'Quiet' : label.trim())),
      ]),
    );
    if (named == null) return;
    final list = [..._quiet, QuietTime(named, from.hour * 60 + from.minute, to.hour * 60 + to.minute)];
    await QuietTimes.save(list);
    setState(() => _quiet = list);
    await (widget.resync ?? AgendaSync.now)();
  }

  Future<void> _removeQuiet(QuietTime q) async {
    final list = [..._quiet]..remove(q);
    await QuietTimes.save(list);
    setState(() => _quiet = list);
    await (widget.resync ?? AgendaSync.now)();
  }

  Future<void> _set(String kind, bool on) async {
    setState(() {
      _on = {...?_on, kind: on};
      if (on) _stopped = {..._stopped}..remove(kind);
    });
    await SetupStore.setMoment(SetupStore.switchFor(kind)!, on);
    if (on) await MomentBackoff.reset(kind);
    await (widget.resync ?? AgendaSync.now)();
  }

  @override
  Widget build(BuildContext context) => YouPage(
        title: 'When Ally speaks up',
        sub: 'At most three messages a day that you didn’t ask for. Fewer when you don’t answer.',
        loading: _on == null,
        children: (themed, c) => [
          youRows(c, [
            for (final r in _rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.$2, style: AllyType.body(color: c.ink, w: FontWeight.w500)),
                      Text(
                        _stopped.contains(r.$1) && _on![r.$1] == true ? 'Resting, since it went unanswered. Turn it on to start again.' : r.$3,
                        style: AllyType.small(color: c.muted),
                      ),
                    ]),
                  ),
                  const SizedBox(width: Sp.x3),
                  AllySwitch(
                    value: _on![r.$1] == true && !_stopped.contains(r.$1),
                    semanticLabel: r.$2,
                    onChanged: (v) => _set(r.$1, v),
                  ),
                ]),
              ),
          ]),
          AllyCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Your calendar', style: AllyType.eyebrow(color: c.faint)),
              const SizedBox(height: Sp.x1),
              Text(
                _calendar == true
                    ? 'On, read only. Messages wait until a meeting ends, and a rule of yours that fits an event comes 30 minutes before it.'
                    : 'Read only, from this phone. Messages would wait until a meeting ends, and a rule of yours that fits an event would come before it.',
                style: AllyType.body(color: c.muted),
              ),
              if (_calendar == false) ...[
                const SizedBox(height: Sp.x3),
                AllyButton('Allow the calendar', kind: AllyButtonKind.secondary, wide: true, onPressed: () async {
                  await CalendarAccess.ask();
                  await Future<void>.delayed(const Duration(seconds: 2));
                  await _load();
                }),
              ],
            ]),
          ),
          AllyCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Quiet times', style: AllyType.eyebrow(color: c.faint)),
              const SizedBox(height: Sp.x1),
              Text('Riding, prayer, the gym: messages wait until these end.', style: AllyType.body(color: c.muted)),
              for (final q in _quiet)
                Row(children: [
                  Expanded(child: Text('${q.label}, ${_hm(q.from)} to ${_hm(q.to)}', style: AllyType.body(color: c.ink))),
                  IconButton(tooltip: 'Remove', icon: Icon(Icons.close_rounded, color: c.faint), onPressed: () => _removeQuiet(q)),
                ]),
              const SizedBox(height: Sp.x2),
              AllyButton('Add a quiet time', kind: AllyButtonKind.ghost, icon: Icons.add_rounded, onPressed: () => _addQuiet(themed)),
            ]),
          ),
          if (_learned.isNotEmpty)
            AllyCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('What Ally learned', style: AllyType.eyebrow(color: c.faint)),
                const SizedBox(height: Sp.x2),
                for (final l in _learned) Padding(padding: const EdgeInsets.only(bottom: Sp.x1), child: Text(l, style: AllyType.body(color: c.ink))),
              ]),
            ),
          Text('Reminders you set yourself always come. Ally also tries small changes, a week each, and keeps what you answer more.', style: AllyType.small(color: c.faint)),
        ],
      );
}
