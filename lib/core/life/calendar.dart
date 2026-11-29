import 'package:flutter/services.dart';

// The phone's own calendar, read only (plan Part J: OF7, OF12, LN8). Android's
// calendar already holds Google Calendar and others, so no account is added.
//
// - A due message that falls inside a meeting comes just after it (OF12).
// - A rule of theirs that fits an event comes once, 30 minutes before (OF7, LN8).
// Titles are read on the phone; only the titles of the next day's events go
// to the server, to match them with the person's own rules.

/// One event from the calendar.
typedef CalEvent = ({String title, DateTime start, DateTime end, bool allDay, bool busy});

class CalendarAccess {
  static const _channel = MethodChannel('ally/calendar');

  static Future<bool> granted() async {
    try {
      return await _channel.invokeMethod<bool>('status') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Asks Android; the answer is read again when they come back to Ally.
  static Future<void> ask() async {
    try {
      await _channel.invokeMethod<bool>('ask');
    } catch (_) {}
  }
}

/// Meetings: timed, marked busy, and shorter than 8 hours (all-day events and
/// long blocks like "Office" don't hold messages back).
List<CalEvent> meetings(List<CalEvent> events) => [
      for (final e in events)
        if (!e.allDay && e.busy && e.end.isAfter(e.start) && e.end.difference(e.start) < const Duration(hours: 8)) e,
    ];

/// After any meeting it falls in, plus five minutes; back-to-back meetings
/// are followed to the end of the last one (OF12).
DateTime afterMeetings(DateTime at, List<CalEvent> events) {
  var t = at;
  final list = meetings(events)..sort((a, b) => a.start.compareTo(b.start));
  for (var moved = true; moved;) {
    moved = false;
    for (final e in list) {
      if (!t.isBefore(e.start) && t.isBefore(e.end)) {
        t = e.end.add(const Duration(minutes: 5));
        moved = true;
      }
    }
  }
  return t;
}

/// When the "before this event" line comes: 30 minutes before, if still ahead.
DateTime? ruleLineAt(DateTime eventStart, DateTime now) {
  final at = eventStart.subtract(const Duration(minutes: 30));
  return at.isAfter(now) ? at : (eventStart.isAfter(now.add(const Duration(minutes: 5))) ? now.add(const Duration(minutes: 1)) : null);
}

/// "Before Client call at 15:00" / the rule, and up to three of its items.
({String title, String body}) ruleLine({required String event, required DateTime start, required String rule, required List<String> items}) {
  final hm = '${start.hour}:${start.minute.toString().padLeft(2, '0')}';
  return (
    title: 'Before $event at $hm',
    body: items.isEmpty ? 'Your rule: $rule' : '$rule: ${items.take(3).join(' · ')}',
  );
}
