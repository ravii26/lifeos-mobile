import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/life/day_learning.dart';
import 'package:lifeos_mobile/core/life/wake_check.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Anyone moving their mornings earlier; nothing here is one person's day.
final _now = DateTime(2026, 11, 30, 9);
Night _night(int daysAgo, int wakeH, int wakeM) {
  final wake = DateTime(_now.year, _now.month, _now.day - daysAgo, wakeH, wakeM);
  return Night(wake.subtract(const Duration(hours: 7)), wake);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const six30 = 6 * 60 + 30;

  test('up by the new time all week: said once, it is the usual now (RC6)', () {
    final nights = [for (var d = 0; d < 7; d++) _night(d, 6, 20 + d % 3 * 5)];
    final w = wakeCheck(nights: nights, savedWake: six30, wakeTarget: six30, now: _now)!;
    expect(w.kind, WakeCheckKind.held);
    expect(w.title, 'Up by 6:30 all week');
    expect(w.line, contains('stay in the mornings for good'));
  });

  test('one late morning in the week: nothing yet', () {
    final nights = [for (var d = 0; d < 7; d++) _night(d, d == 3 ? 8 : 6, 20)];
    expect(wakeCheck(nights: nights, savedWake: six30, wakeTarget: six30, now: _now), isNull);
  });

  test('no early morning in two weeks: once, keep trying, slower or back (RC9)', () {
    final nights = [for (var d = 0; d < 12; d++) _night(d, 7, 40)];
    final w = wakeCheck(nights: nights, savedWake: six30, wakeTarget: six30, now: _now)!;
    expect(w.kind, WakeCheckKind.notYet);
    expect('${w.title} ${w.line}', isNot(matches(RegExp('missed|behind|failed|streak|overdue', caseSensitive: false))));
  });

  test('without a routine change, or without nights, nothing is asked', () {
    final nights = [for (var d = 0; d < 7; d++) _night(d, 6, 20)];
    expect(wakeCheck(nights: nights, savedWake: six30, wakeTarget: null, now: _now), isNull);
    expect(wakeCheck(nights: const [], savedWake: six30, wakeTarget: six30, now: _now), isNull);
  });

  test('asked once; "keep trying" waits two weeks', () async {
    expect(await WakeCheckStore.asked(WakeCheckKind.notYet, _now), isFalse);
    await WakeCheckStore.markAsked(WakeCheckKind.notYet, _now);
    expect(await WakeCheckStore.asked(WakeCheckKind.notYet, _now.add(const Duration(days: 3))), isTrue);
    expect(await WakeCheckStore.asked(WakeCheckKind.notYet, _now.add(const Duration(days: 15))), isFalse);
    expect(await WakeCheckStore.asked(WakeCheckKind.held, _now), isFalse);
  });
}
