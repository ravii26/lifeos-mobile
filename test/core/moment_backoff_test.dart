import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/notifications/moment_backoff.dart';
import 'package:shared_preferences/shared_preferences.dart';

MomentRecord _r(String day, MomentOutcome o) => MomentRecord(day, o);

void main() {
  const ig = MomentOutcome.ignored, ans = MomentOutcome.answered, sk = MomentOutcome.skipped;

  group('backing off', () {
    MomentPlan plan(List<MomentRecord> h, {bool stopped = false, bool told = false}) => MomentBackoff.plan(h, stopped: stopped, told: told);

    test('answered or new: send', () {
      expect(plan([]), MomentPlan.send);
      expect(plan([_r('2026-11-20', ig), _r('2026-11-21', ans)]), MomentPlan.send);
      expect(plan([_r('2026-11-21', ig)]), MomentPlan.send);
    });

    test('ignored twice: one quiet day, then it tries again', () {
      final h = [_r('2026-11-20', ig), _r('2026-11-21', ig)];
      expect(plan(h), MomentPlan.skip);
      expect(plan([...h, _r('2026-11-22', sk)]), MomentPlan.send);
    });

    test('ignored three times: it stops and says so once, then stays off', () {
      final h = [_r('2026-11-20', ig), _r('2026-11-21', ig), _r('2026-11-22', sk), _r('2026-11-23', ig)];
      expect(MomentBackoff.ignoredInARow(h), 3);
      expect(plan(h), MomentPlan.tellStopped);
      expect(plan(h, stopped: true, told: true), MomentPlan.off);
    });

    test('an answer in between starts the count again', () {
      expect(plan([_r('2026-11-20', ig), _r('2026-11-21', ig), _r('2026-11-22', ans), _r('2026-11-23', ig)]), MomentPlan.send);
    });

    test('the stop line is kind and says how to turn it back on', () {
      for (final k in MomentBackoff.unasked) {
        final line = MomentBackoff.stoppedLine(k);
        expect(line, contains('Turn it back on'));
        expect(line, isNot(matches(RegExp('missed|ignored|behind|streak', caseSensitive: false))));
      }
    });
  });

  group('the record', () {
    test('a scheduled message that passed with no answer counts as ignored', () {
      final s = MomentState.empty();
      s.mark('FREE', '2026-11-27', MomentOutcome.scheduled, at: DateTime(2026, 11, 27, 19));
      s.settle(DateTime(2026, 11, 27, 18));
      expect(s.of('FREE').single.outcome, MomentOutcome.scheduled);
      s.settle(DateTime(2026, 11, 27, 20));
      expect(s.of('FREE').single.outcome, ig);
    });

    test('an answer wins, even after it was counted as ignored', () {
      final s = MomentState.empty();
      s.mark('MORNING', '2026-11-27', ig);
      s.mark('MORNING', '2026-11-27', ans);
      s.mark('MORNING', '2026-11-27', ig);
      expect(s.of('MORNING').single.outcome, ans);
    });

    test('keeps only the last few days, and survives a round trip', () {
      final s = MomentState.empty();
      for (var d = 1; d <= 20; d++) {
        s.mark('FREE', '2026-11-${d.toString().padLeft(2, '0')}', ig);
      }
      s.stopped.add('FREE');
      final back = MomentState.fromJson(s.toJson());
      expect(back.of('FREE').length, MomentBackoff.keep);
      expect(back.of('FREE').last.day, '2026-11-20');
      expect(back.stopped, {'FREE'});
    });

    test('answering on the phone and turning it back on in You', () async {
      SharedPreferences.setMockInitialValues({});
      await MomentBackoff.answered('FREE', '2026-11-27');
      await MomentBackoff.answered('DUE', '2026-11-27'); // asked for: not tracked
      var s = await MomentBackoff.load();
      expect(s.of('FREE').single.outcome, ans);
      expect(s.of('DUE'), isEmpty);
      s.stopped.add('FREE');
      await MomentBackoff.save(s);
      await MomentBackoff.reset('FREE');
      s = await MomentBackoff.load();
      expect(s.stopped, isEmpty);
      expect(s.of('FREE'), isEmpty);
    });
  });
}
