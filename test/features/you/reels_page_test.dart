import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/features/you/reels_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late bool enabled, serviceOn;
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    enabled = false;
    serviceOn = false;
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ReelsPage.channel, (call) async {
      calls.add(call);
      if (call.method == 'status') return {'enabled': enabled, 'serviceOn': serviceOn, 'minutes': serviceOn ? 12 : 0};
      if (call.method == 'set') enabled = (call.arguments as Map)['enabled'] as bool;
      return true;
    });
  });

  Future<void> show(WidgetTester t, {Size size = const Size(360, 800), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(const MaterialApp(home: ReelsPage()));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('nothing happens until they agree; then Android is asked; off is one tap', (t) async {
    await show(t);
    expect(calls.map((c) => c.method), ['status']);
    expect(find.textContaining('does not read, keep or send'), findsOneWidget);
    await t.tap(find.text('I agree, turn it on'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(calls.map((c) => c.method), containsAllInOrder(['set', 'openAccessibilitySettings', 'status']));
    expect(find.text('One step left: allow it in Android.'), findsOneWidget);
    serviceOn = true;
    await t.pumpWidget(const SizedBox());
    await show(t);
    expect(find.text('The pause is on.'), findsOneWidget);
    expect(find.text('Reels and Shorts today: 12 min.'), findsOneWidget);
    await t.ensureVisible(find.text('Turn the pause off'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Turn the pause off'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(enabled, isFalse);
  });

  testWidgets('fits a small phone at large text', (t) async {
    enabled = true;
    await show(t, size: const Size(320, 640), scale: 1.5);
    expect(t.takeException(), isNull);
  });
}
