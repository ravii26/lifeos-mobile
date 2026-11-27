import 'package:flutter/material.dart';

import '../../core/notifications/agenda_sync.dart';
import '../../core/notifications/moment_backoff.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await SetupStore.moments();
    final b = await MomentBackoff.load();
    if (!mounted) return;
    setState(() {
      _on = {for (final r in _rows) r.$1: SetupStore.allows(m, r.$1)};
      _stopped = b.stopped;
    });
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
          Text('Reminders you set yourself always come.', style: AllyType.small(color: c.faint)),
        ],
      );
}
