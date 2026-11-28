import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/notifications/moment_backoff.dart';
import 'package:lifeos_mobile/core/notifications/moment_tuning.dart';

void main() {
  group('quiet times', () {
    const riding = QuietTime('Riding', 9 * 60 + 30, 10 * 60);
    const night = QuietTime('Prayer', 23 * 60 + 30, 30); // past midnight

    test('a message inside one waits until it ends; others are untouched', () {
      expect(QuietTimes.shift(DateTime(2026, 11, 28, 9, 45), [riding]), DateTime(2026, 11, 28, 10));
      expect(QuietTimes.shift(DateTime(2026, 11, 28, 10, 5), [riding]), DateTime(2026, 11, 28, 10, 5));
      expect(QuietTimes.shift(DateTime(2026, 11, 28, 9, 30), [riding]), DateTime(2026, 11, 28, 10));
    });

    test('one past midnight ends the next day', () {
      expect(QuietTimes.shift(DateTime(2026, 11, 28, 23, 45), [night]), DateTime(2026, 11, 29, 0, 30));
      expect(QuietTimes.shift(DateTime(2026, 11, 29, 0, 10), [night]), DateTime(2026, 11, 29, 0, 30));
    });

    test('back to back: waits through both', () {
      const after = QuietTime('Gym', 10 * 60, 11 * 60);
      expect(QuietTimes.shift(DateTime(2026, 11, 28, 9, 40), [riding, after]), DateTime(2026, 11, 28, 11));
    });
  });

  group('small comparisons', () {
    final free = comparisons.firstWhere((c) => c.key == 'FREE_DELAY');
    MomentRecord r(int v, MomentOutcome o, int day) => MomentRecord('2026-11-${day.toString().padLeft(2, '0')}', o, null, v);

    test('takes turns by week until one is kept', () {
      expect(MomentTuning.versionFor(free, 100, {}), 0);
      expect(MomentTuning.versionFor(free, 101, {}), 15);
      expect(MomentTuning.versionFor(free, 101, {'FREE_DELAY': 0}), 0);
    });

    test('keeps the version answered more, once each had five chances', () {
      final records = [
        for (var d = 1; d <= 5; d++) r(0, d <= 1 ? MomentOutcome.answered : MomentOutcome.ignored, d),
        for (var d = 6; d <= 9; d++) r(15, MomentOutcome.answered, d),
      ];
      expect(MomentTuning.decide(free, records), isNull); // the second has had only four
      expect(MomentTuning.decide(free, [...records, r(15, MomentOutcome.ignored, 10)]), 15);
    });

    test('a tie keeps today\'s way; skipped and pending days do not count', () {
      final records = [
        for (var d = 1; d <= 5; d++) r(0, d.isEven ? MomentOutcome.answered : MomentOutcome.ignored, d),
        for (var d = 6; d <= 10; d++) r(15, d.isOdd ? MomentOutcome.answered : MomentOutcome.ignored, d), // 2 of 5, like the first
        r(15, MomentOutcome.skipped, 11),
        r(15, MomentOutcome.scheduled, 12),
      ];
      expect(MomentTuning.decide(free, records), 0);
    });

    test('says what it learned plainly', () {
      expect(free.words(15), 'The free-time message works best about 15 minutes into your free time.');
    });
  });
}
