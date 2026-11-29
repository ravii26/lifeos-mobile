import 'day_learning.dart';

/// The morning that follows the real night (plan Part J: WK2, WK3, NT4,
/// RC4, RC5). The server plans the morning message at the usual wake time;
/// the phone, which saw when the screen went off and on, reshapes it:
///
/// - a short night (under 6 hours) or asleep after 3 AM: one thing only;
/// - up an hour or more early: sent now, with the extra hour offered;
/// - still asleep at the usual time: it waits, and comes shorter once they're up;
/// - up an hour or more late: a short morning, the rest moves to the evening.
///
/// Pure rules; the hourly background job and the app call them. Without
/// usage access nothing changes. Wins-only words: never "late" as blame.

enum MorningKind { usual, shortNight, early, late, waitForWake }

class MorningShape {
  final MorningKind kind;
  final DateTime at;
  final String title;
  final String body;
  const MorningShape(this.kind, this.at, this.title, this.body);
}

/// Last night from the last day of screen events: when the long off-gap
/// began, and when it ended (null while it hasn't).
({DateTime slept, DateTime? woke})? lastNight(List<(DateTime, bool)> events, DateTime now) {
  final sorted = [...events]..sort((a, b) => a.$1.compareTo(b.$1));
  final nights = nightsFrom(sorted);
  // Still asleep: the last event is "off", at night, at least 3 hours ago.
  if (sorted.isNotEmpty && !sorted.last.$2) {
    final off = sorted.last.$1;
    if ((off.hour >= 18 || off.hour < 6) && now.difference(off) >= const Duration(hours: 3)) return (slept: off, woke: null);
  }
  if (nights.isEmpty) return null;
  final n = nights.last;
  // Only this morning's wake counts.
  if (now.difference(n.wake) > const Duration(hours: 14)) return null;
  return (slept: n.sleep, woke: n.wake);
}

const shortNight = Duration(hours: 6);
const earlyBy = Duration(minutes: 60);
const lateBy = Duration(minutes: 60);

/// How the planned morning message should go, given last night.
MorningShape shapeMorning({
  required DateTime planned,
  required String title,
  required String body,
  required ({DateTime slept, DateTime? woke})? night,
  required DateTime now,
}) {
  final lines = body.split('\n').where((l) => l.trim().isNotEmpty).toList();
  final first = lines.isEmpty ? null : lines.first;
  final usual = MorningShape(MorningKind.usual, planned, title, body);
  if (night == null) return usual;
  final woke = night.woke;
  // Only the night before this morning: not yesterday's wake for tomorrow's message.
  final before = planned.difference(night.slept);
  if (before.isNegative || before > const Duration(hours: 14)) return usual;
  if (woke != null && woke.difference(planned).abs() > const Duration(hours: 6)) return usual;
  final asleepLate = night.slept.hour >= 3 && night.slept.hour < 6;

  if (woke == null) {
    // Still asleep at the usual time: wait; the next check sends it once they're up.
    if (!now.isBefore(planned.subtract(const Duration(minutes: 30)))) {
      return MorningShape(MorningKind.waitForWake, planned.add(const Duration(hours: 1)), title, body);
    }
    return usual;
  }

  final slept = woke.difference(night.slept);
  if (slept < shortNight || asleepLate) {
    return MorningShape(
      MorningKind.shortNight,
      _notBefore(woke.add(const Duration(minutes: 10)), now, planned),
      'Easy morning',
      [if (first != null) 'Short night. Just one thing today: $first' else 'Short night. Go easy; water and some light is plenty.'].join('\n'),
    );
  }
  if (planned.difference(woke) >= earlyBy) {
    return MorningShape(
      MorningKind.early,
      _later(woke.add(const Duration(minutes: 10)), now),
      "You're up early",
      [if (first != null) 'An extra hour, if you want it: $first' else 'An extra hour, if you want it.', ...lines.skip(1).take(2)].join('\n'),
    );
  }
  if (woke.difference(planned) >= lateBy) {
    return MorningShape(
      MorningKind.late,
      _later(woke.add(const Duration(minutes: 10)), now),
      'Good morning',
      [if (first != null) 'A short morning: $first' else 'A short morning today.', 'The rest can move to the evening.'].join('\n'),
    );
  }
  return usual;
}

DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b.add(const Duration(minutes: 1));

/// After waking, never before now; and no earlier than the planned time unless already past it.
DateTime _notBefore(DateTime wakeAt, DateTime now, DateTime planned) {
  final t = wakeAt.isBefore(planned) ? planned : wakeAt;
  return _later(t, now);
}

/// Low battery or battery saver: nothing unasked for now (GP3, TC12).
/// What they asked for (their own times, reminders) still comes.
bool holdUnasked(({int level, bool charging, bool saver})? b) => b != null && !b.charging && (b.saver || b.level <= 15);
