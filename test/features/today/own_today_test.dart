import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/api/api_exception.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/features/today/own_today_card.dart';

class _Repo implements LifeRepository {
  _Repo(this.plans, {this.fail = false});
  List<Map<String, dynamic>> plans;
  final bool fail;
  final List<String> calls = [];

  @override
  Future<Map<String, dynamic>> ownToday() async {
    if (fail) throw const ApiException('Not found', statusCode: 404);
    return {'now': plans.isEmpty ? null : 'Next, at 20:00: waves practice.', 'plans': plans};
  }

  @override
  Future<String?> markPlanDone(String title, String? topic) async {
    calls.add('done:$title:$topic');
    plans = [for (final p in plans) {...p, 'done': true}];
    return 'act1';
  }

  @override
  Future<void> undo(String activityId) async => calls.add('undo:$activityId');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _show(WidgetTester t, _Repo repo, {Size size = const Size(360, 760), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: OwnTodayCard(repo: repo)))));
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

const _plan = {'title': 'waves practice', 'topic': 'Physics', 'time': '20:00', 'done': false};

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('shows today\'s own things; Done keeps it, with Undo', (t) async {
    final repo = _Repo([_plan]);
    await _show(t, repo);
    expect(find.text('FROM WHAT YOU GAVE ALLY'), findsOneWidget);
    expect(find.text('20:00 · Physics'), findsOneWidget);
    await t.tap(find.text('Done'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(repo.calls, ['done:waves practice:Physics']);
    expect(find.text('20:00 · Physics · Done'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(repo.calls.last, 'undo:act1');
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('nothing of theirs, or an older server: nothing shows', (t) async {
    await _show(t, _Repo([]));
    expect(find.text('FROM WHAT YOU GAVE ALLY'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await _show(t, _Repo([_plan], fail: true));
    expect(find.text('FROM WHAT YOU GAVE ALLY'), findsNothing);
  });

  testWidgets('fits a small phone at large text', (t) async {
    await _show(t, _Repo([_plan, {'title': 'a much longer thing to do that wraps over lines', 'topic': 'Something long', 'time': null, 'done': false}]),
        size: const Size(320, 640), textScale: 1.5);
    expect(t.takeException(), isNull);
  });
}
