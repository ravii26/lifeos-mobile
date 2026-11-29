import 'package:flutter/material.dart';

import 'highlight.dart';

import '../../core/api/api_exception.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/appearance.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../talk/voice_input.dart';
import 'file_picking.dart';
import 'given_item.dart';

/// "Give Ally something": a few words or a whole document, any subject →
/// what Ally understood, to check → saved, with Undo. Nothing is saved before
/// the person says so, and what they typed is never lost on an error.
class GiveScreen extends StatefulWidget {
  final LifeRepository repo;
  final VoiceInput? voice;
  final FilePicking files;
  const GiveScreen({super.key, required this.repo, this.voice, this.files = const FilePicking()});

  @override
  State<GiveScreen> createState() => _GiveScreenState();
}

class _GiveScreenState extends State<GiveScreen> {
  static const _max = 24000;

  final _text = TextEditingController();
  late final VoiceInput _voice = widget.voice ?? PhoneVoiceInput();
  bool _listening = false;
  bool _busy = false;
  String? _error;

  /// Said under the box after reading a file.
  String? _fromFile;
  // A book page's line worth trying (CP5), after a photo is read.
  String? _highlight;

  /// Null while typing; the list once read.
  List<GivenItem>? _items;
  bool _byCode = false;
  int _leftOut = 0;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _voice.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } on ApiException catch (e) {
      // A server from before this feature has no such address.
      if (mounted) setState(() => _error = e.isNotFound ? 'Your server needs the latest update before this works.' : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _read() => _run(() async {
    if (_listening) await _stopListening();
    FocusManager.instance.primaryFocus?.unfocus();
    final r = await widget.repo.understandGiven(_text.text.trim());
    if (!mounted) return;
    setState(() {
      _items = [for (final j in (r['items'] as List)) GivenItem.fromJson((j as Map).cast<String, dynamic>())];
      _byCode = r['byCode'] == true;
      _leftOut = (r['leftOut'] as int?) ?? 0;
    });
  });

  Future<void> _save() => _run(() async {
    final items = _items!;
    final r = await widget.repo.saveGiven(_text.text.trim(), [for (final i in items) i.toSave()]);
    if (!mounted) return;
    final id = r['activityId'] as String?;
    final repo = widget.repo;
    setState(() {
      _items = null;
      _fromFile = null;
      _text.clear();
    });
    showAllyToast(
      context,
      'Saved ${items.length} thing${items.length == 1 ? '' : 's'}.',
      onUndo: id == null
          ? null
          : () async {
              try {
                await repo.undo(id);
              } on ApiException catch (_) {
                // It stays; it can be removed from "What Ally keeps".
              }
            },
    );
  });

  /// A PDF or photo → its words in the box, for them to check and correct first.
  /// Take one now, or choose one already on the phone.
  Future<void> _photo(BuildContext themed) async {
    final camera = await showAllySheet<bool>(
      themed,
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AllyButton('Take a photo', wide: true, icon: Icons.photo_camera_outlined, onPressed: () => Navigator.of(ctx).pop(true)),
        const SizedBox(height: Sp.x2),
        AllyButton('Choose from phone', kind: AllyButtonKind.secondary, wide: true, icon: Icons.image_outlined, onPressed: () => Navigator.of(ctx).pop(false)),
      ]),
    );
    if (camera == null || !mounted) return;
    await _attach(() => widget.files.photo(camera: camera));
  }

  Future<void> _attach(Future<PickedFile?> Function() pick) => _run(() async {
    final PickedFile? file;
    try {
      file = await pick();
    } catch (_) {
      if (mounted) setState(() => _error = 'Couldn’t open that here. You can type or paste the text.');
      return;
    }
    if (file == null) return;
    final r = await widget.repo.readGivenFile(file.path, filename: file.name, mimeType: file.mimeType);
    if (!mounted) return;
    final before = _text.text.trim();
    final read = '${before.isEmpty ? '' : '$before\n\n'}${r['text']}';
    setState(() {
      _highlight = pageHighlight('${r['text']}');
      _text.text = read.length > _max ? read.substring(0, _max) : read;
      _fromFile = r['cut'] == true || read.length > _max ? 'Only the first part fitted. Send the rest separately.' : 'This is what I could read. Check it, then tap “Read it”.';
    });
  });

  Future<void> _listen() async {
    final base = _text.text.trim().isEmpty ? '' : '${_text.text.trimRight()} ';
    setState(() => _listening = true);
    final lang = await VoiceLang.load();
    final ok = await _voice.dictate(
      locale: lang.locale,
      onWords: (w) {
        _text.text = '$base$w';
        _text.selection = TextSelection.collapsed(offset: _text.text.length);
      },
      onEnd: () {
        if (mounted) setState(() => _listening = false);
      },
    );
    if (!ok && mounted) {
      setState(() {
        _listening = false;
        _error = 'Voice typing is not available on this phone. Typing works.';
      });
    }
  }

  Future<void> _stopListening() async {
    await _voice.stop();
    if (mounted) setState(() => _listening = false);
  }

  Future<void> _edit(BuildContext themed, GivenItem item) async {
    var title = item.title, topic = item.topic, kind = item.kind;
    var days = [...item.days];
    String? time = item.time, date = item.date;
    final done = await showAllySheet<String>(
      themed,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Change it', style: AllyType.h2(color: ctx.ac.ink)),
            if (item.quote != null) Text('From: “${item.quote}”', style: AllyType.small(color: ctx.ac.faint)),
            const SizedBox(height: Sp.x3),
            TextFormField(
              initialValue: title,
              maxLength: 200,
              style: AllyType.body(color: ctx.ac.ink),
              decoration: const InputDecoration(labelText: 'What it is', counterText: ''),
              onChanged: (v) => set(() => title = v),
            ),
            const SizedBox(height: Sp.x3),
            TextFormField(
              initialValue: topic,
              maxLength: 60,
              style: AllyType.body(color: ctx.ac.ink),
              decoration: const InputDecoration(labelText: 'Part of your life', counterText: ''),
              onChanged: (v) => topic = v,
            ),
            const SizedBox(height: Sp.x3),
            Wrap(
              spacing: Sp.x2,
              runSpacing: Sp.x2,
              children: [for (final k in givenKinds.entries) AllyChip(k.value, selected: kind == k.key, onTap: () => set(() => kind = k.key))],
            ),
            // When: days for a plan, a time for a plan or to-do, a date for anything dated.
            if (kind == 'PLAN') ...[
              const SizedBox(height: Sp.x4),
              Text('On these days', style: AllyType.eyebrow(color: ctx.ac.faint)),
              const SizedBox(height: Sp.x2),
              Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
                for (final d in dayNames.entries)
                  AllyChip(d.value, selected: days.contains(d.key), onTap: () => set(() => days.contains(d.key) ? days.remove(d.key) : days.add(d.key))),
                AllyChip('Every day', selected: days.length == 7, onTap: () => set(() => days = days.length == 7 ? [] : [...dayNames.keys])),
              ]),
            ],
            const SizedBox(height: Sp.x3),
            Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
              if (kind == 'PLAN' || kind == 'TODO')
                AllyChip(time == null ? 'Set a time' : 'At $time', selected: time != null, onTap: () async {
                  final now = time == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay(hour: int.parse(time!.split(':')[0]), minute: int.parse(time!.split(':')[1]));
                  final picked = await showTimePicker(context: ctx, initialTime: now);
                  if (picked != null) set(() => time = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
                }),
              if (time != null && (kind == 'PLAN' || kind == 'TODO')) AllyChip('No time', onTap: () => set(() => time = null)),
              if (kind != 'LOOKUP')
                AllyChip(date == null ? (kind == 'HAPPENED' ? 'Set the day' : 'Set a date') : 'On ${_shortDate(date!)}', selected: date != null, onTap: () async {
                  final today = DateTime.now();
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: DateTime.tryParse(date ?? '') ?? today,
                    firstDate: today.subtract(const Duration(days: 365 * 3)),
                    lastDate: today.add(const Duration(days: 365 * 3)),
                  );
                  if (picked != null) set(() => date = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
                }),
              if (date != null && kind != 'LOOKUP') AllyChip('No date', onTap: () => set(() => date = null)),
            ]),
            const SizedBox(height: Sp.x4),
            AllyButton('Done', wide: true, onPressed: title.trim().isEmpty ? null : () => Navigator.of(ctx).pop('done')),
            AllyButton('Leave this out', kind: AllyButtonKind.ghost, wide: true, onPressed: () => Navigator.of(ctx).pop('remove')),
          ],
        ),
      ),
    );
    if (done == null || !mounted) return;
    setState(() {
      if (done == 'remove') {
        _items!.remove(item);
        if (_items!.isEmpty) _items = null;
        return;
      }
      item
        ..title = title.trim()
        ..topic = topic.trim().isEmpty ? 'Other' : topic.trim()
        ..kind = kind
        // What a kind can't have is dropped (the server checks the same).
        ..days = kind == 'PLAN' ? days : []
        ..time = kind == 'PLAN' || kind == 'TODO' ? time : null
        ..date = kind == 'LOOKUP' ? null : date;
    });
  }

  static String _shortDate(String key) {
    final d = DateTime.tryParse(key);
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return d == null ? key : '${d.day} ${m[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) => Theme(data: AllyAppearance.themeOf(context), child: Builder(builder: _page));

  Widget _page(BuildContext themed) {
    final c = themed.ac;
    final items = _items;
    return PopScope(
      // Back from the check returns to the words, not out of the screen.
      canPop: items == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _items = null);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(backgroundColor: c.bg, foregroundColor: c.ink, elevation: 0, scrolledUnderElevation: 0),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(Sp.side, 0, Sp.side, Sp.x4),
                  children: items == null ? _typing(themed, c) : _check(themed, c, items),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.side, Sp.x2, Sp.side, Sp.x4),
                child: items == null
                    ? AllyButton(_busy ? 'Reading…' : 'Read it', wide: true, onPressed: _busy || _text.text.trim().length < 3 ? null : _read)
                    : AllyButton(_busy ? 'Saving…' : 'Save ${items.length} thing${items.length == 1 ? '' : 's'}', wide: true, onPressed: _busy ? null : _save),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _typing(BuildContext themed, AllyColors c) => [
    Text('Give Ally something', style: AllyType.h1(color: c.ink)),
    const SizedBox(height: Sp.x2),
    Text('A few words, a photo or a PDF, about anything. You check what it understood before it is saved.', style: AllyType.body(color: c.muted)),
    const SizedBox(height: Sp.x4),
    if (_error != null) ...[AllyNote(_error!), const SizedBox(height: Sp.x3)],
    if (_fromFile != null && !_busy) ...[AllyNote(_fromFile!), const SizedBox(height: Sp.x3)],
    if (_highlight != null && !_busy) ...[
      AllyCard(
        strong: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const AllyKick('From this page', icon: Icons.format_quote_rounded),
          const SizedBox(height: Sp.x3),
          Text('“$_highlight”', style: AllyType.body(color: c.ink, w: FontWeight.w500)),
        ]),
      ),
      const SizedBox(height: Sp.x3),
    ],
    if (_busy)
      const AllySkeleton(height: 160, radius: Rad.card)
    else ...[
      TextField(
        controller: _text,
        minLines: 8,
        maxLines: 14,
        maxLength: _max,
        // The limit is only worth showing when it is near.
        buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
            currentLength > _max * 0.9 ? Text('$currentLength/$_max', style: AllyType.small(color: c.faint)) : null,
        textCapitalization: TextCapitalization.sentences,
        style: AllyType.body(color: c.ink),
        decoration: const InputDecoration(hintText: 'Paste or type: a timetable, a list, a plan, notes…'),
      ),
      Wrap(
        spacing: Sp.x2,
        runSpacing: Sp.x2,
        children: [
          AllyButton('Photo', kind: AllyButtonKind.secondary, icon: Icons.photo_camera_outlined, onPressed: () => _photo(themed)),
          AllyButton('PDF', kind: AllyButtonKind.secondary, icon: Icons.picture_as_pdf_outlined, onPressed: () => _attach(widget.files.pdf)),
          AllyButton(_listening ? 'Stop' : 'Speak', kind: AllyButtonKind.secondary, icon: _listening ? Icons.stop_rounded : Icons.mic_rounded, onPressed: _listening ? _stopListening : _listen),
        ],
      ),
    ],
  ];

  List<Widget> _check(BuildContext themed, AllyColors c, List<GivenItem> items) => [
    Text('Here’s what I understood', style: AllyType.h1(color: c.ink)),
    const SizedBox(height: Sp.x2),
    Text('Tap anything to change it or leave it out.', style: AllyType.body(color: c.muted)),
    if (_byCode) ...[const SizedBox(height: Sp.x3), const AllyNote('Read without AI, so it is kept line by line. Check the kinds.')],
    if (_leftOut > 0) ...[const SizedBox(height: Sp.x3), AllyNote('$_leftOut more did not fit in one go. Send that part again by itself.')],
    for (final group in byTopic(items).entries) ...[
      const SizedBox(height: Sp.x5),
      Text(group.key, style: AllyType.h2(color: c.ink)),
      const SizedBox(height: Sp.x2),
      AllyCard(
        padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var k = 0; k < group.value.length; k++) ...[
              if (k > 0) Divider(color: c.line, height: 1),
              GivenRow(item: group.value[k], onTap: () => _edit(themed, group.value[k])),
            ],
          ],
        ),
      ),
    ],
    if (_error != null) ...[const SizedBox(height: Sp.x3), AllyNote(_error!)],
  ];
}

/// One item: what it is, then its kind, days, time, date and numbers.
class GivenRow extends StatelessWidget {
  final GivenItem item;
  final VoidCallback? onTap;
  final Widget? trailing;
  const GivenRow({super.key, required this.item, this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    final facts = item.facts;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.x3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: AllyType.body(color: c.ink)),
                if (item.detail != null) Text(item.detail!, style: AllyType.small(color: c.muted)),
                Text([givenKinds[item.kind] ?? item.kind, if (facts.isNotEmpty) facts].join(' · '), style: AllyType.small(color: c.faint)),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    return onTap == null ? row : Pressable(scale: 0.985, onTap: onTap, child: row);
  }
}
