import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/life/day_learning.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import 'day_shape.dart';

/// The morning card on Now (plan Part J: MO1, MO2; frozen design's morning).
///
/// Before noon, the morning's own things as a short list to tick, with last
/// night's sleep when the phone knows it, in wins-only words.
/// - Everything ticked: the card goes, with one quiet line (MO1).
/// - Some ticked, or "Not today": it goes and nothing is said (MO2).
/// Nothing here is ever counted against the person.

/// The card's things: this morning's items, at most [max], in the day's order.
List<TodayItem> morningItems(List<TodayItem> items, {int max = 4}) => [
      for (final i in items)
        if (i.block == 'MORNING' || (i.at != null && i.at! < 12 * 60)) i,
    ].take(max).toList();

/// Shown from 4 AM until noon, while something is left and it wasn't put away.
bool showMorningCard({required DateTime now, required List<TodayItem> morning, required bool putAway}) =>
    !putAway && now.hour >= 4 && now.hour < 12 && morning.isNotEmpty && morning.any((i) => !i.done);

/// "Slept 7h 03" and "Bed 22:52 · up 5:55", plus a win when the bedtime they
/// are moving towards held. Null when the phone doesn't know last night.
({String slept, String times, String? win})? sleepLine(Night? n, {int? target}) {
  if (n == null) return null;
  final mins = n.wake.difference(n.sleep).inMinutes;
  if (mins < 120 || mins > 16 * 60) return null;
  String hm(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
  final win = target != null && sleepMinute(n.sleep) <= target + 15 ? 'Your bedtime held' : null;
  return (
    slept: '${mins ~/ 60}h ${(mins % 60).toString().padLeft(2, '0')}',
    times: 'Bed ${hm(n.sleep)} · up ${hm(n.wake)}',
    win: win,
  );
}

const _putAwayKey = 'ally_morning_put_away_v1';

String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

Future<bool> morningPutAway(DateTime now) async {
  try {
    return (await SharedPreferences.getInstance()).getString(_putAwayKey) == _dayKey(now);
  } catch (_) {
    return false;
  }
}

Future<void> putMorningAway(DateTime now) async {
  try {
    await (await SharedPreferences.getInstance()).setString(_putAwayKey, _dayKey(now));
  } catch (_) {}
}

/// Last night from the phone (Health Connect or screen events), if this
/// morning's wake is known. Never throws.
Future<Night?> lastNightToday(DateTime now) async {
  try {
    final nights = await DayLearning.nights(days: 2);
    if (nights == null || nights.isEmpty) return null;
    final n = nights.last;
    return now.difference(n.wake) <= const Duration(hours: 14) && n.wake.day == now.day ? n : null;
  } catch (_) {
    return null;
  }
}

class MorningCard extends StatelessWidget {
  final List<TodayItem> items;
  final ({String slept, String times, String? win})? sleep;
  final ValueChanged<TodayItem> onTick;
  final VoidCallback onNotToday;

  /// Opens the whole morning (the frozen design's morning screen).
  final VoidCallback? onOpen;

  const MorningCard({super.key, required this.items, required this.sleep, required this.onTick, required this.onNotToday, this.onOpen});

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    final left = items.where((i) => !i.done).length;
    final s = sleep;
    return AllyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AllyKick('Your morning', icon: Icons.wb_twilight_rounded, color: c.freeInk),
        if (s != null) ...[
          const SizedBox(height: Sp.x3),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(s.slept, style: AllyType.big(color: c.ink, size: 28)),
            const SizedBox(width: Sp.x2),
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text('slept', style: AllyType.small(color: c.faint)),
            ),
          ]),
          Text(s.times, style: AllyType.small(color: c.muted)),
          if (s.win != null) Text(s.win!, style: AllyType.small(color: c.done, w: FontWeight.w600)),
        ],
        const SizedBox(height: Sp.x3),
        Text(left == items.length ? (items.length == 1 ? 'One small thing' : '${_count(items.length)} small things') : '$left more', style: AllyType.small(color: c.faint)),
        const SizedBox(height: Sp.x1),
        for (var k = 0; k < items.length; k++) ...[
          if (k > 0) Divider(color: c.line, height: 1),
          _row(c, items[k]),
        ],
        const SizedBox(height: Sp.x2),
        Wrap(spacing: Sp.x2, runSpacing: Sp.x1, alignment: WrapAlignment.spaceBetween, children: [
          if (onOpen != null) AllyButton('Open the morning', kind: AllyButtonKind.secondary, onPressed: onOpen),
          AllyButton('Not today', kind: AllyButtonKind.ghost, onPressed: onNotToday),
        ]),
      ]),
    );
  }

  static String _count(int n) => switch (n) { 1 => 'One', 2 => 'Two', 3 => 'Three', _ => '$n' };

  Widget _row(AllyColors c, TodayItem i) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.x1),
        child: Row(children: [
          AllyCheck(done: i.done, semanticLabel: i.title, onTap: i.done ? null : () => onTick(i)),
          const SizedBox(width: Sp.x2),
          Expanded(
            child: Text(i.title,
                style: AllyType.body(color: i.done ? c.faint : c.ink, w: FontWeight.w500)
                    .copyWith(decoration: i.done ? TextDecoration.lineThrough : null)),
          ),
          if (i.at != null) Text(clock(i.at!), style: AllyType.num(color: c.faint)),
        ]),
      );
}
