import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/notifications/moment_backoff.dart';
import 'package:lifeos_mobile/design/components.dart';
import 'package:lifeos_mobile/features/firstrun/setup_store.dart';
import 'package:lifeos_mobile/features/you/moments_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<int> _open(WidgetTester t, {Size size = const Size(360, 800), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  var synced = 0;
  await t.pumpWidget(MaterialApp(home: MomentsPage(resync: () async => synced++)));
  await t.pump();
  await t.pump(const Duration(seconds: 1));
  return synced;
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('every message has a switch; turning one off is kept and rescheduled', (t) async {
    SharedPreferences.setMockInitialValues({});
    var synced = 0;
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: MomentsPage(resync: () async => synced++)));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    for (final s in ['Morning message', 'Free time', 'Things you asked for']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.byType(AllySwitch), findsNWidgets(3));
    await t.tap(find.byType(AllySwitch).at(1));
    await t.pump(const Duration(milliseconds: 400));
    expect(SetupStore.allows(await SetupStore.moments(), 'FREE'), isFalse);
    expect(SetupStore.allows(await SetupStore.moments(), 'MORNING'), isTrue);
    expect(synced, 1);
  });

  testWidgets('one that stopped after going unanswered says so, and turning it on starts afresh', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = MomentState.empty()..stopped.add('FREE');
    await MomentBackoff.save(s);
    await _open(t);
    expect(find.text('Resting, since it went unanswered. Turn it on to start again.'), findsOneWidget);
    await t.tap(find.byType(AllySwitch).at(1));
    await t.pump(const Duration(milliseconds: 400));
    expect((await MomentBackoff.load()).stopped, isEmpty);
    expect(find.text('Resting, since it went unanswered. Turn it on to start again.'), findsNothing);
  });

  testWidgets('fits a small phone at large text', (t) async {
    SharedPreferences.setMockInitialValues({});
    await _open(t, size: const Size(320, 640), textScale: 1.5);
    expect(t.takeException(), isNull);
  });
}
