// Still on the phone late with an alarm set (plan Part J: WK6): one quiet
// line, once a night, with how much sleep the alarm leaves and a tap to set
// a later one. Ally never changes an alarm itself: "Set 8:30" opens the
// phone's clock with it filled in, and "Keep" just puts the line away.
//
// Only after midnight and before 4 AM, only when the screen is on right now,
// and only when the alarm leaves less than six hours.

class LateAlarm {
  final String title;
  final String body;

  /// The later alarm offered: an hour after the one set.
  final DateTime later;
  const LateAlarm(this.title, this.body, this.later);
}

String _clock(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

String _hours(Duration d) {
  final halves = (d.inMinutes / 30).round();
  final h = halves ~/ 2;
  return halves.isOdd ? '$h.5 hours' : (h == 1 ? '1 hour' : '$h hours');
}

LateAlarm? lateAlarm({required DateTime now, required DateTime? alarm, required bool screenOn}) {
  if (alarm == null || !screenOn || now.hour >= 4) return null;
  final left = alarm.difference(now);
  if (left < const Duration(hours: 1) || left >= const Duration(hours: 6)) return null;
  final later = alarm.add(const Duration(hours: 1));
  return LateAlarm(
    '${_clock(alarm)} gives about ${_hours(left)}',
    'Keep it, or set ${_clock(later)} instead. Your alarm stays as it is unless you change it.',
    later,
  );
}

/// The screen is on now: the newest screen event is "on" (from the last six hours).
bool screenOnNow(List<(DateTime, bool)>? events, DateTime now) {
  if (events == null || events.isEmpty) return false;
  final last = events.reduce((a, b) => a.$1.isAfter(b.$1) ? a : b);
  return last.$2 && now.difference(last.$1) <= const Duration(hours: 6);
}
