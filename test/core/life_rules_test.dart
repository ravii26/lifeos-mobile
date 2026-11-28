import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/life/alarm.dart';
import 'package:lifeos_mobile/core/life/day_learning.dart';

void main() {
  group('alarm help', () {
    test('understands the usual ways of asking', () {
      expect(alarmAsked('wake me at 6:30'), (hour: 6, minute: 30));
      expect(alarmAsked('Wake me up at 7'), (hour: 7, minute: 0));
      expect(alarmAsked('set an alarm for 5.45 am'), (hour: 5, minute: 45));
      expect(alarmAsked('alarm 9 pm'), (hour: 21, minute: 0));
      expect(alarmAsked('wake me at 12 am'), (hour: 0, minute: 0));
      expect(alarmAsked('alarm at 6:15 tomorrow'), (hour: 6, minute: 15));
    });

    test('leaves everything else to Talk', () {
      expect(alarmAsked('remind me at 6 to call mum'), isNull);
      expect(alarmAsked('wake me at 25'), isNull);
      expect(alarmAsked('my alarm did not ring'), isNull);
    });
  });

  group('learning the day', () {
    // Screen off around [sleep] and on at [wake] the next morning, for n nights.
    List<(DateTime, bool)> week(int n, {int sleepH = 0, int sleepM = 30, int wakeH = 7, int wakeM = 40}) => [
          for (var d = 1; d <= n; d++) ...[
            (DateTime(2026, 11, d, 21), true),
            (DateTime(2026, 11, d, 21, 30), false),
            (DateTime(2026, 11, d, 22), true),
            sleepH < 12 ? (DateTime(2026, 11, d + 1, sleepH, sleepM), false) : (DateTime(2026, 11, d, sleepH, sleepM), false),
            (DateTime(2026, 11, d + 1, wakeH, wakeM), true),
          ],
        ];

    test('a night is a long screen-off gap starting in the evening', () {
      final nights = nightsFrom(week(3));
      expect(nights, hasLength(3));
      expect(nights.first.sleep, DateTime(2026, 11, 2, 0, 30));
      expect(nights.first.wake, DateTime(2026, 11, 2, 7, 40));
      // An afternoon nap is not a night.
      expect(nightsFrom([(DateTime(2026, 11, 1, 14), false), (DateTime(2026, 11, 1, 18, 30), true)]), isEmpty);
    });

    test('says nothing before five nights, then the usual times', () {
      expect(learnedDay(nightsFrom(week(4))), isNull);
      final d = learnedDay(nightsFrom(week(6)))!;
      expect(clockOf(d.sleep), '0:30');
      expect(clockOf(d.wake), '7:40');
      expect(d.nights, 6);
      expect(differs(d.wake, 7 * 60), isTrue);
      expect(differs(d.wake, 7 * 60 + 30), isFalse);
    });

    test('bedtime moves 30 minutes earlier only after the step held on 3 of 4 nights', () {
      final heldAtMidnight = nightsFrom(week(4, sleepH: 0, sleepM: 10));
      expect(nextBedtimeStep(current: 24 * 60, target: 23 * 60, nights: heldAtMidnight), 23 * 60 + 30);
      final notHeld = nightsFrom(week(4, sleepH: 1, sleepM: 30));
      expect(nextBedtimeStep(current: 24 * 60, target: 23 * 60, nights: notHeld), isNull);
      // Never past their own target; nothing once there.
      expect(nextBedtimeStep(current: 23 * 60 + 15, target: 23 * 60, nights: nightsFrom(week(4, sleepH: 23, sleepM: 20))), 23 * 60);
      expect(nextBedtimeStep(current: 23 * 60, target: 23 * 60, nights: heldAtMidnight), isNull);
    });

    test('times read plainly', () {
      expect(clockOf(1470), '0:30');
      expect(hhmmOf(1470), '00:30');
      expect(hhmmOf(23 * 60), '23:00');
    });
  });
}
