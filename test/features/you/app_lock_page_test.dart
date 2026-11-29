import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/life/app_lock.dart';
import 'package:lifeos_mobile/design/components.dart';
import 'package:lifeos_mobile/features/you/app_lock_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(WidgetTester t, Widget page, {Size size = const Size(360, 800), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(MaterialApp(home: page));
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('turning it on asks for the lock once, then keeps it', (t) async {
    var asked = 0;
    await _open(t, AppLockPage(available: () async => true, confirm: () async => ++asked > 0));
    await t.tap(find.byType(AllySwitch));
    await t.pump(const Duration(milliseconds: 500));
    expect(asked, 1);
    expect(await AppLock.enabled(), isTrue);
  });

  testWidgets('a wrong unlock leaves it off', (t) async {
    await _open(t, AppLockPage(available: () async => true, confirm: () async => false));
    await t.tap(find.byType(AllySwitch));
    await t.pump(const Duration(milliseconds: 500));
    expect(await AppLock.enabled(), isFalse);
  });

  testWidgets('no screen lock on the phone: it says so and stays off', (t) async {
    await _open(t, AppLockPage(available: () async => false, confirm: () async => true));
    expect(find.text('Set a screen lock on your phone first'), findsOneWidget);
    await t.tap(find.byType(AllySwitch));
    await t.pump(const Duration(milliseconds: 500));
    expect(await AppLock.enabled(), isFalse);
  });

  testWidgets('fits a small phone at large text', (t) async {
    await _open(t, AppLockPage(available: () async => true, confirm: () async => true), size: const Size(320, 640), textScale: 1.5);
    expect(t.takeException(), isNull);
  });
}
