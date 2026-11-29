import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../core/life/private_store.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import 'you_page.dart';

/// Private writing and recordings: for a heavy evening, or a two-minute
/// explanation out loud to practise speaking. Kept on this phone only; Ally
/// never reads, sends or analyses them.
class PrivatePage extends StatefulWidget {
  const PrivatePage({super.key});

  @override
  State<PrivatePage> createState() => _PrivatePageState();
}

class _PrivatePageState extends State<PrivatePage> {
  final _text = TextEditingController();
  List<PrivateNote>? _notes;
  List<File> _recs = const [];
  bool _recording = false;
  DateTime? _recSince;
  Timer? _tick;
  final _player = AudioPlayer();
  String? _playing;

  @override
  void initState() {
    super.initState();
    _load();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = null);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    if (_recording) PrivateStore.stopRecording();
    _player.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final n = await PrivateStore.notes();
    final r = await PrivateStore.recordings();
    if (mounted) setState(() => (_notes = n, _recs = r));
  }

  Future<void> _save(BuildContext themed) async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    await PrivateStore.addNote(t);
    _text.clear();
    await _load();
    if (themed.mounted) showAllyToast(themed, 'Kept, only on this phone.');
  }

  Future<void> _remove(BuildContext themed, PrivateNote n) async {
    await PrivateStore.removeNote(n.id);
    await _load();
    if (!themed.mounted) return;
    showAllyToast(themed, 'Removed.', onUndo: () async {
      await PrivateStore.restoreNote(n);
      await _load();
    });
  }

  Future<void> _record(BuildContext themed) async {
    if (_recording) {
      _tick?.cancel();
      final f = await PrivateStore.stopRecording();
      setState(() => (_recording = false, _recSince = null));
      await _load();
      if (themed.mounted) showAllyToast(themed, f == null ? 'Nothing was kept.' : 'Kept, only on this phone.');
      return;
    }
    final r = await PrivateStore.startRecording();
    if (!themed.mounted) return;
    if (r != 'recording') {
      showAllyToast(themed, r == 'needsPermission' ? 'Allow the microphone, then tap Record again.' : "Couldn't start recording.");
      return;
    }
    setState(() => (_recording = true, _recSince = DateTime.now()));
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _play(File f) async {
    if (_playing == f.path) {
      await _player.stop();
      setState(() => _playing = null);
      return;
    }
    await _player.play(DeviceFileSource(f.path));
    setState(() => _playing = f.path);
  }

  Future<void> _deleteRec(BuildContext themed, File f) async {
    if (_playing == f.path) await _player.stop();
    if (!themed.mounted) return;
    final ok = await showAllySheet<bool>(
      themed,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Delete this recording?', style: AllyType.h2(color: ctx.ac.ink)),
        const SizedBox(height: Sp.x1),
        Text("It can't be brought back.", style: AllyType.body(color: ctx.ac.muted)),
        const SizedBox(height: Sp.x3),
        AllyButton('Delete', wide: true, onPressed: () => Navigator.of(ctx).pop(true)),
        AllyButton('Keep it', kind: AllyButtonKind.ghost, wide: true, onPressed: () => Navigator.of(ctx).pop(false)),
      ]),
    );
    if (ok != true) return;
    try {
      await f.delete();
    } catch (_) {}
    await _load();
  }

  static String _when(DateTime t) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${t.day} ${m[t.month - 1]}, ${t.hour}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => YouPage(
        title: 'Private',
        sub: 'Only on this phone. Ally never reads, sends or analyses what is here. Signing out removes it.',
        loading: _notes == null,
        children: (themed, c) {
          final secs = _recSince == null ? 0 : DateTime.now().difference(_recSince!).inSeconds;
          return [
            AllyCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Write it out', style: AllyType.eyebrow(color: c.faint)),
                const SizedBox(height: Sp.x2),
                TextField(
                  controller: _text,
                  minLines: 3,
                  maxLines: 10,
                  textCapitalization: TextCapitalization.sentences,
                  style: AllyType.body(color: c.ink),
                  decoration: const InputDecoration(hintText: 'Whatever is on your mind'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: Sp.x3),
                AllyButton('Keep it here', wide: true, onPressed: _text.text.trim().isEmpty ? null : () => _save(themed)),
              ]),
            ),
            AllyCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Say it out loud', style: AllyType.eyebrow(color: c.faint)),
                const SizedBox(height: Sp.x1),
                Text('Explain something you learned in two minutes. Good practice for speaking, and it can become a video later.', style: AllyType.body(color: c.muted)),
                const SizedBox(height: Sp.x3),
                AllyButton(_recording ? 'Stop · ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}' : 'Record',
                    icon: _recording ? Icons.stop_rounded : Icons.mic_rounded, wide: true, onPressed: () => _record(themed)),
                for (final f in _recs)
                  Padding(
                    padding: const EdgeInsets.only(top: Sp.x2),
                    child: Row(children: [
                      IconButton(
                        tooltip: _playing == f.path ? 'Stop' : 'Play',
                        icon: Icon(_playing == f.path ? Icons.stop_rounded : Icons.play_arrow_rounded, color: c.ink),
                        onPressed: () => _play(f),
                      ),
                      Expanded(child: Text(_when(PrivateStore.recordedAt(f)), style: AllyType.body(color: c.ink))),
                      IconButton(tooltip: 'Delete', icon: Icon(Icons.delete_outline_rounded, color: c.faint), onPressed: () => _deleteRec(themed, f)),
                    ]),
                  ),
              ]),
            ),
            if (_notes!.isNotEmpty)
              youRows(c, [
                for (final n in _notes!)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_when(n.at), style: AllyType.small(color: c.faint)),
                          const SizedBox(height: Sp.x1),
                          Text(n.text, style: AllyType.body(color: c.ink)),
                        ]),
                      ),
                      IconButton(tooltip: 'Remove', icon: Icon(Icons.close_rounded, color: c.faint), onPressed: () => _remove(themed, n)),
                    ]),
                  ),
              ]),
          ];
        },
      );
}
