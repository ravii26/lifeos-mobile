import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';

/// "Something to try": anything they read, watched or learned → up to three
/// small things to try → one is tried for a week. The same sheet from the life
/// page, from what they gave Ally, and from a save. Nothing is kept until they
/// pick one. Pops with the Undo id of what was started, or null.
class TrySheet extends StatefulWidget {
  final LifeRepository repo;
  final String initialText;
  final String? topic;
  const TrySheet({super.key, required this.repo, this.initialText = '', this.topic});

  @override
  State<TrySheet> createState() => _TrySheetState();
}

class _TrySheetState extends State<TrySheet> {
  late final _text = TextEditingController(text: widget.initialText);
  final _picked = TextEditingController();
  List<String>? _tries;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _picked.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final j = await widget.repo.proposeTries(_text.text.trim());
      final tries = ((j['tries'] as List?) ?? const []).map((x) => '$x').where((x) => x.isNotEmpty).toList();
      setState(() => _tries = tries);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    final title = _picked.text.trim();
    if (title.length < 2) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final undo = await widget.repo.startTry(title, from: _text.text.trim().isEmpty ? null : _text.text.trim(), topic: widget.topic);
      if (mounted) Navigator.of(context).pop(TryStarted(title, undo));
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    final tries = _tries;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Something to try', style: AllyType.h2(color: c.ink)),
      const SizedBox(height: Sp.x1),
      Text('A line from a book, a video, or something you learned. Ally turns it into small things to try for a week.', style: AllyType.body(color: c.muted)),
      const SizedBox(height: Sp.x3),
      TextField(
        controller: _text,
        minLines: 2,
        maxLines: 6,
        maxLength: 4000,
        textCapitalization: TextCapitalization.sentences,
        style: AllyType.body(color: c.ink),
        decoration: const InputDecoration(hintText: 'What you read, watched or learned', counterText: ''),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: Sp.x3),
      if (tries == null)
        AllyButton(_busy ? 'Reading…' : 'Find things to try', wide: true, onPressed: _busy || _text.text.trim().length < 8 ? null : _find)
      else ...[
        Text('Pick one, or write your own', style: AllyType.eyebrow(color: c.faint)),
        const SizedBox(height: Sp.x2),
        for (final t in tries)
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.x2),
            child: AllyChip(t, selected: _picked.text == t, onTap: () => setState(() => _picked.text = t)),
          ),
        TextField(
          controller: _picked,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          style: AllyType.body(color: c.ink),
          decoration: const InputDecoration(hintText: 'The one thing to try this week', counterText: ''),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Sp.x3),
        AllyButton(_busy ? 'One moment…' : 'Try it for a week', wide: true, onPressed: _busy || _picked.text.trim().length < 2 ? null : _start),
        Text('On day 7, Ally asks once: keep it, change it, or drop it.', textAlign: TextAlign.center, style: AllyType.small(color: c.faint)),
      ],
      if (_error != null) ...[const SizedBox(height: Sp.x2), Text(_error!, style: AllyType.small(color: c.muted))],
    ]);
  }
}

class TryStarted {
  final String title;
  final String? undoId;
  const TryStarted(this.title, this.undoId);
}

/// Opens the sheet; shows "Trying it for a week" with Undo when one was started.
Future<bool> openTrySheet(BuildContext context, LifeRepository repo, {String text = '', String? topic, VoidCallback? onChanged}) async {
  final r = await showAllySheet<TryStarted>(context, builder: (_) => TrySheet(repo: repo, initialText: text, topic: topic));
  if (r == null || !context.mounted) return false;
  onChanged?.call();
  showAllyToast(context, 'Trying it for a week: ${r.title}.',
      onUndo: r.undoId == null
          ? null
          : () async {
              try {
                await repo.undo(r.undoId!);
                onChanged?.call();
              } on ApiException catch (e) {
                if (context.mounted) showAllyToast(context, e.message);
              }
            });
  return true;
}
