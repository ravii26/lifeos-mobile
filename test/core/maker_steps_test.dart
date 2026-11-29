import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/system/maker_steps.dart';

void main() {
  test('makers that stop apps get their own steps; others nothing (TC3)', () {
    expect(makerBatterySteps('vivo'), contains('Background power consumption'));
    expect(makerBatterySteps('Xiaomi'), contains('Autostart'));
    expect(makerBatterySteps('samsung'), contains('Unrestricted'));
    expect(makerBatterySteps('google'), isNull);
    expect(makerBatterySteps(null), isNull);
  });
}
