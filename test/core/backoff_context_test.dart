import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/notifications/moment_backoff.dart';

MomentRecord _r(String day, MomentOutcome o) => MomentRecord(day, o);

void main() {
  test('free time ignored on three Fridays running: Fridays stop, other days carry on (FR5)', () {
    final h = [
      _r('2026-11-13', MomentOutcome.ignored), // Fri
      _r('2026-11-16', MomentOutcome.answered), // Mon
      _r('2026-11-20', MomentOutcome.ignored), // Fri
      _r('2026-11-23', MomentOutcome.answered),
      _r('2026-11-27', MomentOutcome.ignored), // Fri
    ];
    expect(MomentBackoff.contextStops(h, '2026-12-04'), isTrue); // the next Friday
    expect(MomentBackoff.contextStops(h, '2026-11-30'), isFalse); // a Monday
    expect(MomentBackoff.contextKey('FREE', '2026-12-04'), 'FREE@5');
    expect(MomentBackoff.contextLine('2026-12-04'), "I'll leave Fridays alone for free time. Other days carry on as before.");
  });

  test('one answered Friday keeps Fridays going', () {
    final h = [_r('2026-11-13', MomentOutcome.ignored), _r('2026-11-20', MomentOutcome.answered), _r('2026-11-27', MomentOutcome.ignored)];
    expect(MomentBackoff.contextStops(h, '2026-12-04'), isFalse);
  });
}
