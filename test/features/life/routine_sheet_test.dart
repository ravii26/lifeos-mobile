import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/life/day_learning.dart';
import 'package:lifeos_mobile/core/life/health.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/features/life/routine_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo implements LifeRepository {
  final List<String> calls = [];
  bool stepping = true;

  @override
  Future<Map<String, dynamic>> proposeRoutine(String text) async {
    calls.add('propose:$text');
    return {
      'wake': '06:00',
      'lightsOut': '23:00',
      'current': {'wake': '08:30', 'lightsOut': '01:30'},
      'items': [
        {'title': 'Walk', 'time': '06:30', 'days': ['MON', 'WED', 'FRI'], 'topic': 'Routine', 'quote': 'walk 6:30'},
      ],
      'lines': stepping ? ["Lights out moves from 1:30 to 23:00. That won't hold overnight, so Ally moves it 30 minutes at a time, once each step holds."] : [],
      'today': stepping ? {'wake': '08:00', 'lightsOut': '01:00'} : {'wake': '06:00', 'lightsOut': '23:00'},
      'target': stepping ? '23:00' : null,
    };
  }

  @override
  Future<Map<String, dynamic>> applyRoutine({required String text, required String wake, required String lightsOut, required List<Map<String, dynamic>> items}) async {
    calls.add('apply:$wake:$lightsOut:${items.length}');
    return {'message': 'Your new day is set, with 1 planned thing.', 'activityId': 'act-1'};
  }

  @override
  Future<void> undo(String activityId) async => calls.add('undo:$activityId');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _open(WidgetTester t, _Repo repo, {Size size = const Size(360, 900), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (ctx) => Center(child: TextButton(onPressed: () => openRoutineSheet(ctx, repo, text: 'wake 6, walk 6:30 Mon Wed Fri, lights out 23:00'), child: const Text('open')))))));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text));
  await t.pump();
  await t.tap(find.text(text));
  await t.pumpAndSettle();
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the new day on one card, the honest check, then the first step with Undo', (t) async {
    final repo = _Repo();
    await _open(t, repo);
    await _tap(t, 'Show my new day');
    expect(find.text('Your new day'), findsOneWidget);
    for (final s in ['06:00', 'Wake', 'Walk', 'Mon, Wed, Fri', 'Lights out', 'From today: up at 08:00, lights out at 01:00. Then 30 minutes at a time.']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining("won't hold overnight"), findsOneWidget);
    await _tap(t, 'Use this');
    expect(repo.calls.last, 'apply:08:00:01:00:1');
    // Bedtime keeps moving towards 23:00, and wake towards 6:00.
    expect(await DayLearning.target(), 23 * 60);
    expect(await DayLearning.wakeTarget(), 6 * 60);
    expect(find.text('Your new day is set, with 1 planned thing.'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(repo.calls.last, 'undo:act-1');
    expect(await DayLearning.target(), isNull);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('a small change applies at once, with nothing to move towards', (t) async {
    final repo = _Repo()..stepping = false;
    await _open(t, repo);
    await _tap(t, 'Show my new day');
    await _tap(t, 'Use this');
    expect(repo.calls.last, 'apply:06:00:23:00:1');
    expect(await DayLearning.target(), isNull);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('"Change something" goes back to the words', (t) async {
    await _open(t, _Repo());
    await _tap(t, 'Show my new day');
    await _tap(t, 'Change something');
    expect(find.text('Change your routine'), findsOneWidget);
  });

  testWidgets('fits a small phone at large text', (t) async {
    await _open(t, _Repo(), size: const Size(320, 640), textScale: 1.5);
    await _tap(t, 'Show my new day');
    expect(t.takeException(), isNull);
  });

  test('Talk opens it for a new day said in one go', () {
    expect(routineAsked('From tomorrow: wake 6, gym 6:30'), isTrue);
    expect(routineAsked('new routine: walk after dinner'), isTrue);
    expect(routineAsked('what is my routine'), isFalse);
  });

  test('wake moves with bedtime, never past its own target', () {
    expect(DayLearning.wakeWithStep(510, 360), 480);
    expect(DayLearning.wakeWithStep(375, 360), 360);
    expect(DayLearning.wakeWithStep(510, null), 510);
  });

  test('steps, sleep and workouts in plain words, wins only', () {
    final now = DateTime.now();
    final w = HealthWeek(
      [4000, 6000, 0, 8000, 7000, 5000, 6240],
      [Night(now.subtract(const Duration(hours: 9)), now.subtract(const Duration(hours: 2, minutes: 20)))],
      [(start: now, end: now, title: 'Run')],
    );
    expect(w.lines(), ['6,240 steps today', 'About 6,000 a day this week', 'Slept 6h 40 last night', '1 workout this week']);
    expect(const HealthWeek([0], [], []).lines(), isEmpty);
  });
}
