import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lifeos_mobile/core/api/api_exception.dart';
import 'package:lifeos_mobile/data/repositories/life_repository.dart';
import 'package:lifeos_mobile/design/components.dart';
import 'package:lifeos_mobile/features/give/file_picking.dart';
import 'package:lifeos_mobile/features/give/give_screen.dart';
import 'package:lifeos_mobile/features/give/given_item.dart';
import 'package:lifeos_mobile/features/give/kept_screen.dart';

// A shop owner's list, as the server would read it (invented).
const _read = [
  {'kind': 'LOOKUP', 'topic': 'Shop', 'title': 'Sana owes 1200', 'numbers': [{'label': 'owes', 'value': 1200.0}], 'quote': 'Sana owes 1,200'},
  {'kind': 'TODO', 'topic': 'Shop', 'title': 'Order rice bags', 'date': '2026-11-28'},
  {'kind': 'PLAN', 'topic': 'Home', 'title': 'Water the plants', 'days': ['MON', 'THU'], 'time': '07:00'},
];

class _Repo implements LifeRepository {
  final List<String> calls = [];
  ApiException? fail;
  List<Map<String, dynamic>>? saved;

  @override
  Future<Map<String, dynamic>> understandGiven(String text) async {
    calls.add('read:$text');
    if (fail != null) throw fail!;
    return {'items': _read, 'byCode': false, 'leftOut': 0};
  }

  @override
  Future<Map<String, dynamic>> saveGiven(String text, List<Map<String, dynamic>> items) async {
    if (fail != null) throw fail!;
    saved = items;
    calls.add('save');
    return {'activityId': 'act1'};
  }

  @override
  Future<Map<String, dynamic>> readGivenFile(String path, {required String filename, required String mimeType}) async {
    calls.add('file:$filename:$mimeType');
    if (fail != null) throw fail!;
    return {'text': 'Thursday: sports day', 'cut': false};
  }

  @override
  Future<void> undo(String activityId) async => calls.add('undo:$activityId');

  @override
  Future<List<Map<String, dynamic>>> keptEntries() async => [
    {'id': 'e1', ..._read.first},
  ];

  @override
  Future<String?> removeEntry(String id) async {
    calls.add('remove:$id');
    return 'act2';
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Files implements FilePicking {
  PickedFile? picked = (path: '/tmp/x.pdf', name: 'timetable.pdf', mimeType: 'application/pdf');
  @override
  Future<PickedFile?> pdf() async => picked;
  @override
  Future<PickedFile?> photo({required bool camera}) async => picked == null ? null : (path: '/tmp/x.jpg', name: 'page.jpg', mimeType: 'image/jpeg');
}

Future<void> _show(WidgetTester t, Widget screen, {Size size = const Size(360, 800), double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(MaterialApp(home: screen));
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 700));
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  test('facts say only what is known', () {
    expect(GivenItem.fromJson(_read[2]).facts, 'Mon, Thu · 07:00');
    expect(GivenItem.fromJson(_read[0]).facts, 'owes 1200');
    expect(GivenItem.fromJson(_read[1]).facts, '28 Nov');
  });

  testWidgets('give → check, change and leave out → save, with Undo', (t) async {
    final repo = _Repo();
    await _show(t, GiveScreen(repo: repo));
    expect(t.widget<AllyButton>(find.widgetWithText(AllyButton, 'Read it')).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'Sana owes 1,200. Order rice bags.');
    await _tap(t, find.text('Read it'));
    expect(find.text('Here’s what I understood'), findsOneWidget);
    expect(repo.saved, isNull, reason: 'nothing is saved before they say so');

    // Leave one out, and move one to another part of life.
    await _tap(t, find.text('Water the plants'));
    await _tap(t, find.text('Leave this out'));
    await _tap(t, find.text('Order rice bags'));
    await t.enterText(find.widgetWithText(TextFormField, 'Shop'), 'Errands');
    await _tap(t, find.widgetWithText(AllyChip, 'Plan'));
    await _tap(t, find.text('Done'));
    expect(find.text('Errands'), findsOneWidget);
    await _tap(t, find.text('Save 2 things'));
    expect(repo.saved!.map((i) => '${i['kind']}:${i['topic']}:${i['title']}'), ['LOOKUP:Shop:Sana owes 1200', 'PLAN:Errands:Order rice bags']);
    expect(find.text('Saved 2 things.'), findsOneWidget);
    await _tap(t, find.text('Undo'));
    expect(repo.calls.last, 'undo:act1');
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('a PDF or photo becomes words in the box, to check before anything', (t) async {
    final repo = _Repo();
    final files = _Files();
    await _show(t, GiveScreen(repo: repo, files: files));
    await t.enterText(find.byType(TextField), 'School');
    await _tap(t, find.text('PDF'));
    expect(repo.calls, ['file:timetable.pdf:application/pdf']);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'School\n\nThursday: sports day');
    expect(find.textContaining('This is what I could read'), findsOneWidget);
    expect(repo.saved, isNull);
    await _tap(t, find.text('Photo'));
    await _tap(t, find.text('Take a photo'));
    expect(repo.calls.last, 'file:page.jpg:image/jpeg');
    files.picked = null;
    await _tap(t, find.text('PDF'));
    expect(repo.calls.length, 2, reason: 'choosing nothing does nothing');
  });

  testWidgets('an error keeps what was typed; an old server says what it needs', (t) async {
    final repo = _Repo()..fail = const ApiException('Not found', statusCode: 404);
    await _show(t, GiveScreen(repo: repo));
    await t.enterText(find.byType(TextField), 'my timetable');
    await _tap(t, find.text('Read it'));
    expect(find.text('Your server needs the latest update before this works.'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'my timetable');
    repo.fail = const ApiException('No connection');
    await _tap(t, find.text('Read it'));
    expect(find.text('No connection'), findsOneWidget);
  });

  testWidgets('what Ally keeps: by part of life, removable with Undo', (t) async {
    final repo = _Repo();
    await _show(t, KeptScreen(repo: repo));
    expect(find.text('Shop'), findsOneWidget);
    expect(find.text('Sana owes 1200'), findsOneWidget);
    await _tap(t, find.byTooltip('Remove Sana owes 1200'));
    expect(repo.calls, ['remove:e1']);
    expect(find.text('Nothing yet. What you give Ally shows up here.'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
  });

  testWidgets('fits a small phone at large text', (t) async {
    await _show(t, GiveScreen(repo: _Repo()), size: const Size(320, 640), textScale: 1.5);
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(find.byType(TextField), 120, scrollable: find.byType(Scrollable).first);
    await t.enterText(find.byType(TextField), 'my timetable');
    await _tap(t, find.text('Read it'));
    expect(t.takeException(), isNull);
    await _tap(t, find.text('Sana owes 1200'));
    expect(t.takeException(), isNull);
  });
}
