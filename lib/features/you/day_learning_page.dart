import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/di/service_locator.dart';
import '../../core/life/alarm.dart';
import '../../core/life/day_learning.dart';
import '../../core/life/health.dart';
import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../places/now_cubit.dart' show placesRefresh;
import '../today/day_shape.dart';
import 'you_page.dart';

/// Your day, as it really is: Ally reads only when the screen went on and off
/// (with usage access, which the person turns on in Android's settings), offers
/// the times it saw, and moves bedtime earlier in 30-minute steps once each step
/// held. Nothing changes until they tap. Nothing leaves the phone except the
/// times they choose to use.
class DayLearningPage extends StatefulWidget {
  final LifeRepository? repo;
  const DayLearningPage({super.key, this.repo});

  @override
  State<DayLearningPage> createState() => _DayLearningPageState();
}

class _DayLearningPageState extends State<DayLearningPage> with WidgetsBindingObserver {
  late final LifeRepository _repo = widget.repo ?? getIt<LifeRepository>();
  bool? _access;
  String _health = 'unavailable';
  List<Night> _nights = const [];
  List<Json> _schedule = const [];
  int? _target;
  bool _busy = false;

  // Choices for the bedtime they are moving towards (minutes; past 24:00 after midnight).
  static const _targets = [22 * 60, 22 * 60 + 30, 23 * 60, 23 * 60 + 30, 24 * 60, 24 * 60 + 30];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's settings: look again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final access = await DayLearning.hasAccess();
    final health = await Health.status();
    final nights = access ? await DayLearning.nights() ?? const <Night>[] : const <Night>[];
    final target = await DayLearning.target();
    List<Json> schedule = _schedule;
    try {
      schedule = await _repo.daySchedule();
    } on ApiException {
      // Offline: the learned times still show; saving waits.
    }
    if (!mounted) return;
    setState(() {
      _access = access;
      _health = health;
      _nights = nights;
      _target = target;
      _schedule = schedule;
    });
  }

  /// Today's saved day, from the server's schedule.
  ({int wake, int sleep, List<int> officeDays, String? officeStart, String? officeEnd})? get _saved {
    final today = blocksForWeekday(_schedule, DateTime.now().weekday % 7);
    if (today.isEmpty) return null;
    final days = <int>[];
    DayBlockInfo? office;
    for (var w = 0; w < 7; w++) {
      final o = blocksForWeekday(_schedule, w).where((b) => b.block == 'OFFICE').firstOrNull;
      if (o != null) {
        days.add(w);
        office ??= o;
      }
    }
    final end = today.last.end;
    return (
      wake: today.first.start,
      sleep: end < 12 * 60 ? end + 24 * 60 : end,
      officeDays: days,
      officeStart: office == null ? null : hhmmOf(office.start),
      officeEnd: office == null ? null : hhmmOf(office.end),
    );
  }

  Future<void> _use(BuildContext themed, {int? wake, int? sleep, required String said}) async {
    final s = _saved;
    if (s == null) return;
    setState(() => _busy = true);
    try {
      await _repo.setDayBasics(
        wake: hhmmOf(wake ?? s.wake),
        sleep: hhmmOf(sleep ?? s.sleep),
        officeDays: s.officeDays,
        officeStart: s.officeStart,
        officeEnd: s.officeEnd,
      );
      placesRefresh.value++;
      await _load();
      if (themed.mounted) showAllyToast(themed, said);
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => YouPage(
        title: 'Your day, learned',
        sub: 'From Health Connect sleep, or when your screen goes on and off. No apps or content are read, and nothing changes until you say.',
        loading: _access == null,
        onRefresh: _load,
        children: (themed, c) {
          final learned = learnedDay(_nights);
          final saved = _saved;
          // Without usage access Ally can't see whether a step held, so the next one is theirs to take.
          final blind = _access != true;
          final step = saved == null || _target == null
              ? null
              : blind
                  ? (saved.sleep > _target! ? (saved.sleep - stepMinutes < _target! ? _target! : saved.sleep - stepMinutes) : null)
                  : nextBedtimeStep(current: saved.sleep, target: _target!, nights: _nights);
          return [
            if (_access != true)
              AllyCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Let Ally see your nights', style: AllyType.h2(color: c.ink)),
                  const SizedBox(height: Sp.x1),
                  Text('Either is enough. Health Connect gives sleep from a watch or a sleep app; usage access gives when your screen goes on and off.', style: AllyType.body(color: c.muted)),
                  const SizedBox(height: Sp.x3),
                  if (_health != 'unavailable') ...[
                    AllyButton('Use Health Connect', wide: true, onPressed: () async {
                      await Health.ask();
                      await _load();
                    }),
                    const SizedBox(height: Sp.x2),
                  ],
                  AllyButton('Open usage access', kind: _health != 'unavailable' ? AllyButtonKind.secondary : AllyButtonKind.main, wide: true, onPressed: DayLearning.openSettings),
                  const SizedBox(height: Sp.x2),
                  // Android blocks this for apps installed outside the Play Store (TC6), once.
                  Text(
                    'If Android says "Restricted setting": open App info for Ally, tap ⋮ at the top right, then "Allow restricted settings", and try again.',
                    style: AllyType.small(color: c.faint),
                  ),
                ]),
              )
            else if (learned == null)
              AllyNote('Ally needs about five nights before it can say. Come back in a few days.')
            else
              AllyCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Your last ${learned.nights} nights', style: AllyType.eyebrow(color: c.faint)),
                  const SizedBox(height: Sp.x2),
                  Text('You usually sleep around ${clockOf(learned.sleep)} and wake around ${clockOf(learned.wake)}.', style: AllyType.body(color: c.ink)),
                  if (saved != null) ...[
                    const SizedBox(height: Sp.x1),
                    Text('Ally has ${clockOf(saved.wake)} to ${clockOf(saved.sleep)}.', style: AllyType.small(color: c.muted)),
                    if (differs(learned.wake, saved.wake) || differs(learned.sleep, saved.sleep)) ...[
                      const SizedBox(height: Sp.x3),
                      AllyButton('Use these times', wide: true, onPressed: _busy ? null : () => _use(themed, wake: learned.wake, sleep: learned.sleep, said: 'Your day now starts at ${clockOf(learned.wake)} and ends at ${clockOf(learned.sleep)}.')),
                    ],
                  ],
                ]),
              ),
            AllyCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Bedtime, a little earlier', style: AllyType.eyebrow(color: c.faint)),
                const SizedBox(height: Sp.x2),
                Text(
                  _target == null
                      ? 'Pick where you want bedtime to be. Ally moves it 30 minutes at a time, only after the last step held on 3 of 4 nights.'
                      : 'Moving towards ${clockOf(_target!)}, 30 minutes at a time.',
                  style: AllyType.body(color: c.ink),
                ),
                const SizedBox(height: Sp.x3),
                Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
                  for (final t in _targets)
                    AllyChip(clockOf(t), selected: _target == t, onTap: () async {
                      final v = _target == t ? null : t;
                      await DayLearning.setTarget(v);
                      setState(() => _target = v);
                    }),
                ]),
                if (step != null) ...[
                  const SizedBox(height: Sp.x3),
                  Text(blind ? 'When you feel ready, the next step: ${clockOf(step)}.' : 'Bedtime at ${clockOf(saved!.sleep)} held. Next step: ${clockOf(step)}?', style: AllyType.body(color: c.ink)),
                  const SizedBox(height: Sp.x2),
                  AllyButton('Move to ${clockOf(step)}', wide: true, onPressed: _busy ? null : () async {
                    final wake = DayLearning.wakeWithStep(saved!.wake, await DayLearning.wakeTarget());
                    if (themed.mounted) await _use(themed, sleep: step, wake: wake, said: 'Lights out at ${clockOf(step)} from today${wake != saved.wake ? ', up at ${clockOf(wake)}' : ''}.');
                  }),
                ],
              ]),
            ),
            if (saved != null)
              AllyButton('Set an alarm for ${clockOf(saved.wake)}', kind: AllyButtonKind.secondary, icon: Icons.alarm_rounded, wide: true, onPressed: () async {
                final ok = await openAlarm(saved.wake ~/ 60, saved.wake % 60);
                if (!ok && themed.mounted) showAllyToast(themed, "Couldn't open your clock.");
              }),
          ];
        },
      );
}
