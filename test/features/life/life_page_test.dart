import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/api/api_exception.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/features/life/life_page.dart';
import 'package:lifeos_mobile/features/life/life_today_card.dart';
import 'package:lifeos_mobile/features/life/try_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

// An invented shop owner: nothing about gym, study or the founder.
Map<String, dynamic> _life({bool rare = false, bool ready = false, bool idea = false, bool still = true}) => {
      'vision': {'id': 'v', 'text': 'A second shop by 2028'},
      'areas': [
        {'id': 'a', 'name': 'Shop', 'mode': 'PUSH', 'status': 'Moved on 3 days this week', 'progressLine': null, 'latest': 'Yesterday: Raj paid 500', 'value': 0.7},
      ],
      'trying': [
        {'id': 't1', 'title': 'Greet each customer by name', 'line': ready ? 'Trying: Greet each customer by name. A week in: keep it?' : 'Trying: Greet each customer by name · day 3 of 7', 'ready': ready},
      ],
      'rules': [
        {'id': 'r1', 'title': 'Check the stock list before ordering', 'topic': 'Shop'},
      ],
      'ruleToday': null,
      'ideas': [
        {'id': 'i1', 'title': 'Sell online too', 'topic': 'Other', 'lookAgain': '2026-12-28', 'due': idea, 'when': idea ? 'Today' : 'Mon 28 Dec'},
      ],
      'wins': [
        {'id': 'w1', 'title': 'Fixed the shutter myself', 'topic': 'Shop', 'when': 'Yesterday'},
      ],
      'stillWant': still ? [{'id': 'g1', 'title': 'Learn accounting', 'areaName': 'Shop'}] : [],
      'fading': [],
      'rare': rare ? [{'id': 'h9', 'title': 'Evening stretch', 'line': 'Evening stretch has found little room since you added it. Keep it, or let it go for now?'}] : [],
      'lighter': null,
    };

class _Repo implements LifeRepository {
  final List<String> calls = [];
  bool ready = false, idea = false, still = true, offline = false, rare = false;

  @override
  Future<Map<String, dynamic>> life() async {
    if (offline) throw const ApiException('No connection');
    return _life(ready: ready, idea: idea, still: still, rare: rare);
  }

  @override
  Future<Map<String, dynamic>> stillWant(String goalId, String choice) async {
    calls.add('still:$goalId:$choice');
    still = false;
    return {'message': 'Kept: Learn accounting.', 'activityId': null};
  }

  @override
  Future<Map<String, dynamic>> rareRoutine(String habitId, String choice) async {
    calls.add('rare:$habitId:$choice');
    rare = false;
    return {'message': 'Let go of Evening stretch for now. Add it again any time.', 'activityId': 'act-9'};
  }

  @override
  Future<Map<String, dynamic>> decideTry(String id, String choice, {String? title}) async {
    calls.add('decide:$id:$choice');
    return {'message': 'Kept as one of your rules: Greet each customer by name.', 'activityId': 'act-1'};
  }

  @override
  Future<Map<String, dynamic>> ideaAction(String id, String action) async {
    calls.add('idea:$id:$action');
    return {'message': 'Made it a step: Sell online too.', 'activityId': 'act-2'};
  }

  @override
  Future<Map<String, dynamic>> proposeTries(String text) async {
    calls.add('propose');
    return {'tries': ['Greet the next customer by name', 'Ask one customer what they wish you stocked'], 'byCode': false};
  }

  @override
  Future<String?> startTry(String title, {String? from, String? topic}) async {
    calls.add('start:$title');
    return 'act-3';
  }

  @override
  Future<List<Map<String, dynamic>>> daySchedule() async => [];

  @override
  Future<void> undo(String activityId) async => calls.add('undo:$activityId');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _size(WidgetTester t, {Size size = const Size(360, 900), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
}

Future<void> _open(WidgetTester t, _Repo repo) async {
  await t.pumpWidget(MaterialApp(home: LifePage(repo: repo)));
  await t.pump();
  await t.pump(const Duration(seconds: 2));
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('one page: picture, the one question, trying, areas, rules, ideas, wins', (t) async {
    await _size(t, size: const Size(360, 2400));
    await _open(t, _Repo());
    for (final s in [
      'A second shop by 2028',
      'Still want this?',
      'Trying: Greet each customer by name · day 3 of 7',
      'Shop',
      'Yesterday: Raj paid 500',
      'Check the stock list before ordering',
      'Sell online too',
      'Back Mon 28 Dec',
      'Fixed the shutter myself',
    ]) {
      expect(find.text(s), findsWidgets, reason: s);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('"Still want this?": any answer is kept, and it goes away', (t) async {
    await _size(t, size: const Size(360, 2400));
    final repo = _Repo();
    await _open(t, repo);
    await t.tap(find.text('Yes, keep it'));
    await t.pump(const Duration(seconds: 1));
    expect(repo.calls, contains('still:g1:KEEP'));
    expect(find.text('Still want this?'), findsNothing);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('a new routine that found little room: asked once, keep or let it go (RC7)', (t) async {
    await _size(t, size: const Size(360, 2400));
    final repo = _Repo()
      ..rare = true
      ..still = false;
    await _open(t, repo);
    expect(find.text('Keep Evening stretch?'), findsOneWidget);
    await t.tap(find.text('Let it go for now'));
    await t.pump(const Duration(seconds: 1));
    expect(repo.calls, contains('rare:h9:LET_GO'));
    expect(find.text('Keep Evening stretch?'), findsNothing);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('"Not now" puts the question away for this visit', (t) async {
    await _size(t, size: const Size(360, 2400));
    final repo = _Repo();
    await _open(t, repo);
    await t.tap(find.text('Not now'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Still want this?'), findsNothing);
    expect(repo.calls, isEmpty);
  });

  testWidgets('day 7: keep, change or drop; an idea whose day came: make it a step', (t) async {
    await _size(t, size: const Size(360, 2400));
    final repo = _Repo()
      ..ready = true
      ..idea = true
      ..still = false;
    await _open(t, repo);
    await t.tap(find.text('Keep it'));
    await t.pump(const Duration(seconds: 1));
    expect(repo.calls, contains('decide:t1:KEEP'));
    await t.ensureVisible(find.text('Make it a step'));
    await t.pump();
    await t.tap(find.text('Make it a step'));
    await t.pump(const Duration(seconds: 1));
    expect(repo.calls, contains('idea:i1:STEP'));
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('offline: says so, with Try again', (t) async {
    await _size(t);
    await _open(t, _Repo()..offline = true);
    expect(find.text('No connection'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('fits a small phone at large text', (t) async {
    await _size(t, size: const Size(320, 640), textScale: 1.5);
    await _open(t, _Repo());
    expect(t.takeException(), isNull);
  });

  testWidgets('something to try: ideas from the text, pick one, try it for a week', (t) async {
    await _size(t);
    final repo = _Repo();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (ctx) => Center(child: TextButton(onPressed: () => openTrySheet(ctx, repo, text: 'Customers come back when you remember them.'), child: const Text('open')))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Find things to try'));
    await t.pump();
    await t.tap(find.text('Find things to try'));
    await t.pumpAndSettle();
    expect(find.text('Greet the next customer by name'), findsOneWidget);
    await t.tap(find.text('Greet the next customer by name'));
    await t.pump();
    await t.ensureVisible(find.text('Try it for a week'));
    await t.tap(find.text('Try it for a week'));
    await t.pump(const Duration(seconds: 1));
    expect(repo.calls, ['propose', 'start:Greet the next customer by name']);
    expect(find.textContaining('Trying it for a week'), findsOneWidget);
    await t.pump(const Duration(seconds: 8)); // the toast's timer
  });

  testWidgets('Today: a quiet line while trying; one tap on day 7; nothing when there is nothing', (t) async {
    await _size(t);
    final repo = _Repo();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: LifeTodayCard(repo: repo))));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Trying: Greet each customer by name · day 3 of 7'), findsOneWidget);

    final ready = _Repo()..ready = true;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: LifeTodayCard(key: UniqueKey(), repo: ready))));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Keep it'));
    await t.pump(const Duration(seconds: 1));
    expect(ready.calls, contains('decide:t1:KEEP'));
    await t.pump(const Duration(seconds: 8));

    await t.pumpWidget(MaterialApp(home: Scaffold(body: LifeTodayCard(key: UniqueKey(), repo: _Repo()..offline = true))));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(Text), findsNothing);
  });
}
