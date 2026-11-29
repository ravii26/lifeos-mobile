import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/design/appearance.dart';
import 'package:lifeos_mobile/features/today/day_shape.dart';
import 'package:lifeos_mobile/features/today/quiet_notes.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _themed(Widget child) => MaterialApp(
      home: Builder(builder: (ctx) => Theme(data: AllyAppearance.themeOf(ctx), child: Scaffold(body: ListView(children: [child])))),
    );

TodayItem _i(String t, bool done) => TodayItem(id: t, type: 'HABIT', title: t, block: 'EVENING', done: done);

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('at night: what got done, wins only, nothing to set (NT2)', (t) async {
    await t.pumpWidget(_themed(NightCard(items: [_i('Walk', true), _i('Read', false)], now: DateTime(2026, 11, 30, 22))));
    expect(find.text('Today, done'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Read'), findsNothing);
    expect(find.textContaining('Nothing to set now'), findsOneWidget);
  });

  testWidgets('a quieter day says rest counts; daytime shows nothing', (t) async {
    await t.pumpWidget(_themed(NightCard(items: [_i('Read', false)], now: DateTime(2026, 11, 30, 23))));
    expect(find.text('A quieter day. Rest counts too.'), findsOneWidget);
    await t.pumpWidget(_themed(NightCard(items: [_i('Walk', true)], now: DateTime(2026, 11, 30, 15))));
    expect(find.text('Today, done'), findsNothing);
  });

  testWidgets('notifications off: said once, then never again (TC4)', (t) async {
    await t.pumpWidget(_themed(NotificationsOffNote(allowed: () async => false)));
    await t.pump();
    await t.pump();
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    await t.pumpWidget(_themed(NotificationsOffNote(key: const ValueKey('again'), allowed: () async => false)));
    await t.pump();
    await t.pump();
    expect(find.textContaining('Notifications are off'), findsNothing);
  });

  testWidgets('notifications on: nothing', (t) async {
    await t.pumpWidget(_themed(NotificationsOffNote(allowed: () async => true)));
    await t.pump();
    expect(find.textContaining('Notifications are off'), findsNothing);
  });
}
