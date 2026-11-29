import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/design/appearance.dart';
import 'package:lifeos_mobile/design/scene.dart';
import 'package:lifeos_mobile/design/tokens.dart';
import 'package:lifeos_mobile/features/today/day_shape.dart';
import 'package:lifeos_mobile/features/today/morning_screen.dart';

class _Repo implements LifeRepository {
  @override
  Future<Map<String, dynamic>> week() async => {
        'label': '23 – 29 Nov',
        'todayKey': '2026-11-30',
        'days': [
          for (final (i, l) in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].indexed)
            {'key': '2026-11-${24 + i}', 'label': l, 'done': i.isEven ? [{'areaId': 'a', 'minutes': 20}] : [], 'planned': []},
        ],
        'routines': [],
        'areas': [],
        'story': [],
      };

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _app(Widget child, {bool dark = false}) => MaterialApp(
      theme: ThemeData(extensions: [dark ? AllyColors.dark : AllyColors.light], brightness: dark ? Brightness.dark : Brightness.light),
      home: Builder(builder: (ctx) => Theme(data: AllyAppearance.themeOf(ctx), child: child)),
    );

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  test('the scene follows the hour', () {
    expect(sceneForHour(6), SceneKind.dawn);
    expect(sceneForHour(13), SceneKind.day);
    expect(sceneForHour(18), SceneKind.evening);
    expect(sceneForHour(23), SceneKind.night);
    expect(sceneForHour(2), SceneKind.night);
  });

  for (final dark in [false, true]) {
    testWidgets('the header with its scenery fits a small phone at large text (${dark ? 'dark' : 'light'})', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      for (final k in SceneKind.values) {
        await t.pumpWidget(_app(Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: [AllyPageHeader(title: 'Good evening, Sam', sub: 'Monday, 30 Nov', scene: k)])), dark: dark));
        await t.pump();
        expect(find.text('Good evening, Sam'), findsOneWidget);
        expect(t.takeException(), isNull);
      }
    });
  }

  testWidgets('the morning: sleep, the morning to tick, the week as dots, then off you go', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final items = [TodayItem(id: 'a', type: 'HABIT', title: 'Glass of water', block: 'MORNING'), TodayItem(id: 'b', type: 'HABIT', title: 'Shoes on', block: 'MORNING')];
    final ticked = <String>[];
    await t.pumpWidget(_app(MorningScreen(
      items: items,
      sleep: (slept: '7h 03', times: 'Bed 22:52 · up 5:55', win: 'Your bedtime held'),
      onTick: (i) async => ticked.add(i.id),
      repo: _Repo(),
      clock: () => DateTime(2026, 11, 30, 6, 10),
    )));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('7h 03'), findsOneWidget);
    expect(find.text('Your bedtime held'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Glass of water'));
    await t.pump(const Duration(milliseconds: 300));
    expect(ticked, ['a']);
    await t.tap(find.text('Start the day'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Off you go.'), findsOneWidget);
    expect(find.text('Shoes on'), findsOneWidget); // the next thing
    expect(t.takeException(), isNull);
  });
}
