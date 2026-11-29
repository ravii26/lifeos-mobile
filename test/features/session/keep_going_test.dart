import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/api/api_exception.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/features/session/focus_session_screen.dart';

// "Last time" and "where I stopped", for any activity.
class _Repo implements LifeRepository {
  Map<String, dynamic> last = {'last': 'Wed 25 Nov: Song 2', 'stoppedAt': 'the chorus', 'lastTitle': 'Song 2', 'steady': null};
  String? best;
  final List<String> sets = [];

  @override
  Future<Map<String, dynamic>> keepDone(String title, String? topic) async {
    sets.add(title);
    return {'activityId': 'act-set', 'best': best};
  }

  @override
  Future<void> undo(String activityId) async => sets.add('undo:$activityId');
  bool offline = false;
  final List<String> kept = [];

  @override
  Future<Map<String, dynamic>> lastFor(String about) async {
    if (offline) throw const ApiException('No connection');
    return last;
  }

  @override
  Future<String?> keepStopped(String about, String note, {String? topic}) async {
    kept.add('$about|$note|$topic');
    return 'act-1';
  }

  @override
  Future<Map<String, dynamic>> stepBrief(String id) async => throw const ApiException('Not found', statusCode: 404);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

FocusOutcome? _out;

Future<void> _open(WidgetTester t, _Repo repo, DateTime Function() clock, {Size size = const Size(360, 800), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  _out = null;
  final key = GlobalKey<NavigatorState>();
  await t.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold(body: SizedBox())));
  key.currentState!
      .push<FocusOutcome>(MaterialPageRoute(builder: (_) => FocusSessionScreen(title: 'Song 2', minutes: 20, areaName: 'Guitar', repo: repo, clock: clock)))
      .then((o) => _out = o);
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text));
  await t.pump();
  await t.tap(find.text(text));
  await t.pump(const Duration(milliseconds: 600));
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('shows last time and where they stopped', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    await _open(t, _Repo(), () => now);
    expect(find.text('Last time'), findsOneWidget);
    expect(find.text('Wed 25 Nov: Song 2'), findsOneWidget);
    expect(find.text('You stopped at: the chorus'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('nothing known, or offline: no card, and the screen still works', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    await _open(t, _Repo()..offline = true, () => now);
    expect(find.text('Last time'), findsNothing);
    await _open(t, _Repo()..last = {'last': null, 'stoppedAt': null}, () => now);
    expect(find.text('Last time'), findsNothing);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('at two minutes: "Keep going?"; stopping there counts and the thing stays', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    await _open(t, _Repo(), () => now);
    expect(find.text('Two minutes in. Keep going?'), findsNothing);
    now = now.add(const Duration(minutes: 2, seconds: 5));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Two minutes in. Keep going?'), findsOneWidget);
    await _tap(t, 'Stop here, it counts');
    expect(_out!.end, FocusEnd.done);
    expect(_out!.smaller, isTrue);
    expect(_out!.minutes, 2);
  });

  testWidgets('"Keep going" puts the question away for good', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    await _open(t, _Repo(), () => now);
    now = now.add(const Duration(minutes: 2, seconds: 5));
    await t.pump(const Duration(seconds: 1));
    await _tap(t, 'Keep going');
    expect(find.text('Two minutes in. Keep going?'), findsNothing);
    now = now.add(const Duration(minutes: 5));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Two minutes in. Keep going?'), findsNothing);
  });

  testWidgets('not asked when already well past two minutes', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    await _open(t, _Repo(), () => now);
    now = now.add(const Duration(minutes: 9));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Two minutes in. Keep going?'), findsNothing);
  });

  testWidgets('"where I stopped" is kept for next time when written', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    final repo = _Repo();
    await _open(t, repo, () => now);
    await t.ensureVisible(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'second verse');
    now = now.add(const Duration(minutes: 10));
    await t.pump(const Duration(seconds: 1));
    await _tap(t, 'Done');
    expect(repo.kept, ['Song 2|second verse|Guitar']);
    expect(_out!.end, FocusEnd.done);
  });

  testWidgets('nothing written: nothing kept', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    final repo = _Repo();
    await _open(t, repo, () => now);
    await _tap(t, 'Done');
    expect(repo.kept, isEmpty);
  });

  testWidgets('fits a small phone at large text, with the question showing', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    await _open(t, _Repo(), () => now, size: const Size(320, 640), textScale: 1.5);
    now = now.add(const Duration(minutes: 2, seconds: 5));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Two minutes in. Keep going?'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('"Same as last time" keeps one more in one tap, and says a new best once', (t) async {
    var now = DateTime(2026, 11, 27, 21);
    final repo = _Repo()
      ..last = {'last': 'Wed 25 Nov: Squat 30 kg x 10', 'stoppedAt': null, 'lastTitle': 'Squat 30 kg x 10', 'steady': 'Same for 2 weeks. A lighter week, or a different version, often moves it again.'};
    await _open(t, repo, () => now);
    expect(find.textContaining('Same for 2 weeks'), findsOneWidget);
    await _tap(t, 'Same as last time');
    expect(repo.sets, ['Squat 30 kg x 10']);
    expect(find.text('1 kept today'), findsOneWidget);
    repo.best = 'New best: 32.5 kg.';
    await _tap(t, 'Same as last time');
    expect(find.text('New best: 32.5 kg.'), findsOneWidget);
    expect(find.text('2 kept today'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
  });
}
