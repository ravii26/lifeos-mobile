import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/design/appearance.dart';
import 'package:lifeos_mobile/features/today/errands_card.dart';

// Invented errands; nothing here is one person's week.
class _Repo implements LifeRepository {
  final answered = <String>[];

  @override
  Future<Map<String, dynamic>> errands() async => {
        'groups': [
          {
            'place': 'Market',
            'items': [
              {'id': 't1', 'title': 'Buy batteries at the market'},
              {'id': 't2', 'title': 'Get onions at the market'},
            ],
          },
          {
            'place': 'Library',
            'items': [
              {'id': 't3', 'title': 'Return the book to the library'},
            ],
          },
        ],
      };

  @override
  Future<String?> respondNow(String sourceType, String sourceId, String action, {int? minutes, int? count, String? reason}) async {
    answered.add('$sourceType:$sourceId:$action');
    return 'act1';
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Repo> _open(WidgetTester t, DateTime at) async {
  t.view.physicalSize = const Size(360, 760);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = _Repo();
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Theme(
        data: AllyAppearance.themeOf(ctx),
        child: Scaffold(body: ListView(children: [ErrandsCard(repo: repo, clock: () => at)])),
      ),
    ),
  ));
  await t.pump(const Duration(milliseconds: 500));
  return repo;
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('Saturday: errands grouped by place, ticks count (WE4)', (t) async {
    final repo = await _open(t, DateTime(2026, 12, 5, 10)); // a Saturday
    expect(find.text('Errands, by place'), findsOneWidget);
    expect(find.text('Market'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Get onions at the market'));
    await t.pump(const Duration(milliseconds: 400));
    expect(repo.answered, ['TASK:t2:DONE']);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('a weekday: nothing', (t) async {
    await _open(t, DateTime(2026, 12, 2, 10)); // a Wednesday
    expect(find.text('Errands, by place'), findsNothing);
  });
}
