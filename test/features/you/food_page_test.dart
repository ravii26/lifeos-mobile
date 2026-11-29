import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/design/appearance.dart';
import 'package:lifeos_mobile/design/components.dart';
import 'package:lifeos_mobile/features/today/food_today_card.dart';
import 'package:lifeos_mobile/features/you/food_page.dart';

// Invented meals; nothing here is anyone's diet.
class _Repo implements LifeRepository {
  bool on = false;
  int? target;
  final calls = <String>[];

  Map<String, dynamic> get _day => on
      ? {
          'on': true,
          'target': target,
          'protein': 21,
          'items': [
            {'id': 'f1', 'title': '2 eggs and dal', 'meal': 'lunch', 'grams': 21},
          ],
          'hint': target == null ? null : 'About 21 g protein so far today. Paneer or curd with dinner would help.',
        }
      : {'on': false, 'target': null, 'items': [], 'protein': 0, 'hint': null};

  @override
  Future<Map<String, dynamic>> food() async => _day;

  @override
  Future<Map<String, dynamic>> setFood({bool? on, int? target}) async {
    calls.add('on=$on target=$target');
    if (on != null) this.on = on;
    if (target != null) this.target = target == 0 ? null : target;
    return _day;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _themed(Widget child) => MaterialApp(
      home: Builder(builder: (ctx) => Theme(data: AllyAppearance.themeOf(ctx), child: Scaffold(body: child))),
    );

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('off by default: Now shows nothing about food', (t) async {
    await t.pumpWidget(_themed(ListView(children: [FoodTodayCard(repo: _Repo())])));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Food today'), findsNothing);
  });

  testWidgets('on: Now shows the rough protein, and the evening line with a target', (t) async {
    final repo = _Repo()
      ..on = true
      ..target = 120;
    await t.pumpWidget(_themed(ListView(children: [FoodTodayCard(repo: repo)])));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Food today'), findsOneWidget);
    expect(find.text('About 21 g protein of 120, from 1 thing.'), findsOneWidget);
    expect(find.textContaining('Paneer or curd'), findsOneWidget);
  });

  testWidgets('You → Food log: turn it on, pick a target, see today', (t) async {
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = _Repo();
    await t.pumpWidget(_themed(FoodPage(repo: repo)));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Protein a day'), findsNothing);
    await t.tap(find.byType(AllySwitch));
    await t.pump(const Duration(milliseconds: 500));
    expect(repo.calls, ['on=true target=null']);
    expect(find.text('2 eggs and dal'), findsOneWidget);
    await t.tap(find.text('120 g'));
    await t.pump(const Duration(milliseconds: 500));
    expect(repo.calls.last, 'on=null target=120');
    await t.pump(const Duration(seconds: 6));
    expect(t.takeException(), isNull);
  });
}
