import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/life/morning_shape.dart';

// Invented days; nothing here knows anyone's routine.
final banned = RegExp(r'missed|behind|overdue|streak|failed|lazy|overslept', caseSensitive: false);

DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);

const body = '8 am Sketching\nDue: pay rent\nTonight, if you like: call Mira';

MorningShape shape({required DateTime now, required ({DateTime slept, DateTime? woke})? night, DateTime? planned}) =>
    shapeMorning(planned: planned ?? t(28, 7), title: 'Good morning', body: body, night: night, now: now);

void main() {
  group('last night from the screen', () {
    test('a night ends at the first screen-on after a long gap', () {
      final n = lastNight([(t(27, 23, 10), false), (t(28, 6, 40), true)], t(28, 6, 50))!;
      expect(n.slept, t(27, 23, 10));
      expect(n.woke, t(28, 6, 40));
    });

    test('still asleep: the last screen-off was at night, hours ago', () {
      final n = lastNight([(t(27, 21), true), (t(27, 23, 30), false)], t(28, 6, 45))!;
      expect(n.woke, isNull);
    });

    test('nothing to say without a night', () {
      expect(lastNight([(t(28, 13), false), (t(28, 13, 20), true)], t(28, 14)), isNull);
    });
  });

  group('the morning follows the real night', () {
    test('a usual night: the usual message, at the usual time', () {
      final s = shape(now: t(28, 6, 50), night: (slept: t(27, 23), woke: t(28, 6, 45)));
      expect(s.kind, MorningKind.usual);
      expect(s.body, body);
    });

    test('a short night: one thing only', () {
      final s = shape(now: t(28, 6, 50), night: (slept: t(28, 1, 30), woke: t(28, 6, 45)));
      expect(s.kind, MorningKind.shortNight);
      expect(s.body, 'Short night. Just one thing today: 8 am Sketching');
      expect(s.at, t(28, 7));
    });

    test('asleep after 3 AM is a short morning even with enough hours', () {
      final s = shape(now: t(28, 10, 30), planned: t(28, 9), night: (slept: t(28, 3, 20), woke: t(28, 10)));
      expect(s.kind, MorningKind.shortNight);
    });

    test('up an hour early: sent now, with the extra hour offered', () {
      final s = shape(now: t(28, 5, 50), night: (slept: t(27, 22), woke: t(28, 5, 40)));
      expect(s.kind, MorningKind.early);
      expect(s.at, t(28, 5, 51)); // a minute after now, never in the past
      expect(s.body.split('\n').first, 'An extra hour, if you want it: 8 am Sketching');
    });

    test('still asleep at the usual time: it waits', () {
      final s = shape(now: t(28, 6, 45), night: (slept: t(27, 23), woke: null));
      expect(s.kind, MorningKind.waitForWake);
      expect(s.at, t(28, 8));
    });

    test('up late: a short morning, the rest moves to the evening', () {
      final s = shape(now: t(28, 8, 35), night: (slept: t(27, 23, 30), woke: t(28, 8, 30)));
      expect(s.kind, MorningKind.late);
      expect(s.body, 'A short morning: 8 am Sketching\nThe rest can move to the evening.');
    });

    test("yesterday's wake never shapes tomorrow's message", () {
      final s = shape(now: t(28, 20), planned: t(29, 7), night: (slept: t(27, 23), woke: t(28, 7)));
      expect(s.kind, MorningKind.usual);
    });

    test('words stay kind in every shape', () {
      for (final n in [
        (slept: t(28, 1, 30), woke: t(28, 6, 45)),
        (slept: t(27, 22), woke: t(28, 5, 40)),
        (slept: t(27, 23, 30), woke: t(28, 8, 30)),
      ]) {
        final s = shape(now: t(28, 5, 50), night: n);
        expect('${s.title} ${s.body}', isNot(matches(banned)));
      }
    });
  });

  test('low battery or battery saver holds what is unasked', () {
    expect(holdUnasked((level: 12, charging: false, saver: false)), isTrue);
    expect(holdUnasked((level: 60, charging: false, saver: true)), isTrue);
    expect(holdUnasked((level: 12, charging: true, saver: false)), isFalse);
    expect(holdUnasked((level: 60, charging: false, saver: false)), isFalse);
    expect(holdUnasked(null), isFalse);
  });
}
