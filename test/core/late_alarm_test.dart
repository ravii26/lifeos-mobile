import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/life/late_alarm.dart';

void main() {
  final at3 = DateTime(2026, 11, 30, 3, 0);
  final alarm730 = DateTime(2026, 11, 30, 7, 30);

  test('3 AM, screen on, alarm at 7:30: how much sleep it leaves, and a later one offered (WK6)', () {
    final a = lateAlarm(now: at3, alarm: alarm730, screenOn: true)!;
    expect(a.title, '7:30 gives about 4.5 hours');
    expect(a.body, 'Keep it, or set 8:30 instead. Your alarm stays as it is unless you change it.');
    expect(a.later, DateTime(2026, 11, 30, 8, 30));
    expect('${a.title} ${a.body}', isNot(matches(RegExp('should|too late|bad|missed', caseSensitive: false))));
  });

  test('nothing before midnight, after 4 AM, with the screen off, or with plenty of sleep left', () {
    expect(lateAlarm(now: DateTime(2026, 11, 29, 23, 30), alarm: alarm730, screenOn: true), isNull);
    expect(lateAlarm(now: DateTime(2026, 11, 30, 4, 10), alarm: alarm730, screenOn: true), isNull);
    expect(lateAlarm(now: at3, alarm: alarm730, screenOn: false), isNull);
    expect(lateAlarm(now: DateTime(2026, 11, 30, 0, 30), alarm: alarm730, screenOn: true), isNull); // 7 hours
    expect(lateAlarm(now: at3, alarm: null, screenOn: true), isNull);
    expect(lateAlarm(now: at3, alarm: DateTime(2026, 11, 30, 3, 40), screenOn: true), isNull); // under an hour: let it be
  });

  test('round hours read plainly', () {
    expect(lateAlarm(now: at3, alarm: DateTime(2026, 11, 30, 8), screenOn: true)!.title, '8:00 gives about 5 hours');
  });

  test('the screen is on when the newest event is "on"', () {
    final now = DateTime(2026, 11, 30, 2);
    expect(screenOnNow([(now.subtract(const Duration(hours: 2)), false), (now.subtract(const Duration(minutes: 5)), true)], now), isTrue);
    expect(screenOnNow([(now.subtract(const Duration(minutes: 5)), true), (now.subtract(const Duration(minutes: 1)), false)], now), isFalse);
    expect(screenOnNow(null, now), isFalse);
  });
}
