import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/life/day_learning.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/design/components.dart';
import 'package:lifeos_mobile/features/places/now_cubit.dart';
import 'package:lifeos_mobile/features/today/day_shape.dart';
import 'package:lifeos_mobile/features/today/morning_card.dart';
import 'package:lifeos_mobile/features/today/today_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Anyone's morning: a glass of water, shoes on, a short walk. Nothing personal.
class _Repo implements LifeRepository {
  final answered = <String>[];

  // Like the server: a tick stays ticked when Now loads again.
  bool _done(String id) => answered.contains('HABIT:$id:DONE');

  @override
  bool get showingSaved => false;

  @override
  Future<Map<String, dynamic>?> nowSaved({bool smallest = false}) async => null;

  @override
  Future<Map<String, dynamic>> now({bool smallest = false, int? minutes}) async => {'kind': 'REST', 'message': '', 'options': []};

  @override
  Future<List<Map<String, dynamic>>> daySchedule() async => [];

  @override
  Future<Map<String, dynamic>> plan() async => <String, dynamic>{
        'today': {
          'blocks': [
            {
              'block': 'MORNING',
              'items': [
                {'id': 'h1', 'type': 'HABIT', 'title': 'Glass of water', 'block': 'MORNING', 'done': _done('h1')},
                {'id': 'h2', 'type': 'HABIT', 'title': 'Shoes on', 'block': 'MORNING', 'done': _done('h2')},
              ],
            },
            {
              'block': 'EVENING',
              'items': [
                {'id': 't1', 'type': 'TASK', 'title': 'Call the bank', 'block': 'EVENING', 'done': false},
              ],
            },
          ],
        },
      };

  @override
  Future<String?> respondNow(String sourceType, String sourceId, String action, {int? minutes, int? count, String? reason}) async {
    answered.add('$sourceType:$sourceId:$action');
    return 'act1';
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Repo> _open(WidgetTester t, DateTime at, {Size size = const Size(360, 760), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final repo = _Repo();
  final cubit = NowCubit(repo);
  addTearDown(cubit.close);
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: BlocProvider.value(value: cubit, child: TodayScreen(firstName: 'Sam', repo: repo, clock: () => at)),
    ),
  ));
  await cubit.load();
  await t.pump(const Duration(seconds: 2));
  return repo;
}

TodayItem _item(String id, {String block = 'MORNING', int? at, bool done = false}) =>
    TodayItem(id: id, type: 'HABIT', title: id, block: block, at: at, done: done);

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('rules', () {
    test("the morning's things: morning ones and anything set before noon, at most four", () {
      final items = [_item('a'), _item('b', block: 'EVENING'), _item('c', block: 'ANYTIME', at: 7 * 60), for (var i = 0; i < 5; i++) _item('m$i')];
      final m = morningItems(items);
      expect(m.map((i) => i.id), ['a', 'c', 'm0', 'm1']);
    });

    test('shown from 4 AM to noon, while something is left and it was not put away', () {
      final some = [_item('a'), _item('b', done: true)];
      expect(showMorningCard(now: DateTime(2026, 11, 30, 6), morning: some, putAway: false), isTrue);
      expect(showMorningCard(now: DateTime(2026, 11, 30, 3), morning: some, putAway: false), isFalse);
      expect(showMorningCard(now: DateTime(2026, 11, 30, 12), morning: some, putAway: false), isFalse);
      expect(showMorningCard(now: DateTime(2026, 11, 30, 6), morning: some, putAway: true), isFalse);
      expect(showMorningCard(now: DateTime(2026, 11, 30, 6), morning: [_item('a', done: true)], putAway: false), isFalse);
      expect(showMorningCard(now: DateTime(2026, 11, 30, 6), morning: const [], putAway: false), isFalse);
    });

    test('sleep in plain words, a win only when the bedtime held, nothing when unknown', () {
      final n = Night(DateTime(2026, 11, 29, 22, 52), DateTime(2026, 11, 30, 5, 55));
      final s = sleepLine(n, target: 23 * 60)!;
      expect(s.slept, '7h 03');
      expect(s.times, 'Bed 22:52 · up 5:55');
      expect(s.win, 'Your bedtime held');
      expect(sleepLine(n, target: 22 * 60)!.win, isNull); // never a "missed"
      expect(sleepLine(n)!.win, isNull);
      expect(sleepLine(null), isNull);
      // A nap or a broken record is not a night.
      expect(sleepLine(Night(DateTime(2026, 11, 30, 14), DateTime(2026, 11, 30, 15))), isNull);
    });
  });

  testWidgets('7 AM: the morning on a card, and it is not repeated in the list', (t) async {
    await _open(t, DateTime(2026, 11, 30, 7));
    expect(find.text('Your morning'), findsOneWidget);
    expect(find.text('Two small things'), findsOneWidget);
    expect(find.text('Glass of water'), findsOneWidget);
    expect(find.text('Call the bank'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('ticking everything ends the morning with one quiet line, and the card goes (MO1)', (t) async {
    final repo = await _open(t, DateTime(2026, 11, 30, 7));
    await t.tap(find.bySemanticsLabel('Glass of water'));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('1 more'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Shoes on'));
    await t.pump(const Duration(milliseconds: 600));
    expect(repo.answered, ['HABIT:h1:DONE', 'HABIT:h2:DONE']);
    expect(find.text('Morning done. The rest of it is yours.'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(find.text('Your morning'), findsNothing);
  });

  testWidgets('"Not today" puts it away and says nothing (MO2)', (t) async {
    final repo = await _open(t, DateTime(2026, 11, 30, 7));
    await t.tap(find.bySemanticsLabel('Glass of water'));
    await t.pump(const Duration(seconds: 6));
    await t.tap(find.widgetWithText(AllyButton, 'Not today'));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Your morning'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(repo.answered, ['HABIT:h1:DONE']);
    // Still put away when Now opens again later that morning.
    expect(await morningPutAway(DateTime(2026, 11, 30, 9)), isTrue);
    expect(await morningPutAway(DateTime(2026, 12, 1, 7)), isFalse);
  });

  testWidgets('afternoon: no card, the morning things are back in the list', (t) async {
    await _open(t, DateTime(2026, 11, 30, 15));
    expect(find.text('Your morning'), findsNothing);
    expect(find.text('Glass of water'), findsOneWidget);
  });

  testWidgets('fits a small phone at large text', (t) async {
    await _open(t, DateTime(2026, 11, 30, 7), size: const Size(320, 640), textScale: 1.5);
    for (var i = 0; i < 4; i++) {
      await t.drag(find.byType(ListView), const Offset(0, -300));
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(t.takeException(), isNull);
  });
}
