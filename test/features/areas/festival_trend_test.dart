import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/features/areas/areas_overview.dart';

void main() {
  test('a rise right after a festival is met calmly (FD7)', () {
    const n = TrackedNumber(projectId: 'p', name: 'Weight', unit: 'kg', start: 80, latest: 81, target: 75, trend: 'AWAY', afterFestival: true);
    expect(n.trendWords, 'Festival week. It usually settles in a few days.');
    const m = TrackedNumber(projectId: 'p', name: 'Weight', unit: 'kg', start: 80, latest: 81, target: 75, trend: 'AWAY');
    expect(m.trendWords, 'Drifting the other way lately. That happens.');
  });
}
