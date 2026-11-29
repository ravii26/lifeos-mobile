import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/life/calendar.dart';

CalEvent _e(String t, int h1, int m1, int h2, int m2, {bool allDay = false, bool busy = true}) =>
    (title: t, start: DateTime(2026, 11, 30, h1, m1), end: DateTime(2026, 11, 30, h2, m2), allDay: allDay, busy: busy);

void main() {
  test('a due message inside a meeting comes just after it, also after back-to-back ones (OF12)', () {
    final cal = [_e('Client call', 15, 0, 16, 0), _e('Standup', 16, 0, 16, 30)];
    expect(afterMeetings(DateTime(2026, 11, 30, 15, 20), cal), DateTime(2026, 11, 30, 16, 35));
    expect(afterMeetings(DateTime(2026, 11, 30, 14, 0), cal), DateTime(2026, 11, 30, 14, 0));
  });

  test('all-day, free and long blocks hold nothing back', () {
    final cal = [_e('Holiday', 0, 0, 23, 59, allDay: true), _e('Lunch (free)', 13, 0, 14, 0, busy: false), _e('Office', 9, 0, 18, 0)];
    expect(afterMeetings(DateTime(2026, 11, 30, 13, 30), cal), DateTime(2026, 11, 30, 13, 30));
  });

  test('a rule before an event: 30 minutes before, said plainly (OF7, LN8)', () {
    final start = DateTime(2026, 11, 30, 15, 0);
    expect(ruleLineAt(start, DateTime(2026, 11, 30, 10, 0)), DateTime(2026, 11, 30, 14, 30));
    expect(ruleLineAt(start, DateTime(2026, 11, 30, 14, 58)), isNull);
    final l = ruleLine(event: 'Client call', start: start, rule: 'Before a client call', items: ['Agenda first', 'Ask, then pitch']);
    expect(l.title, 'Before Client call at 15:00');
    expect(l.body, 'Before a client call: Agenda first · Ask, then pitch');
  });
}
