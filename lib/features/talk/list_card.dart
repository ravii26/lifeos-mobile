import 'package:flutter/material.dart';

import '../../data/models/chat.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';

/// A list Ally showed in Talk ("show my to-dos"): tap a line to move, rename
/// or remove it. Every choice is said back to Ally as words, so it has Undo.
class TalkListCard extends StatelessWidget {
  final ChatAction a;
  final void Function(String text) onCommand;
  const TalkListCard(this.a, {super.key, required this.onCommand});

  static String _word(String kind) => switch (kind) {
        'HABIT' => 'habit',
        'REMINDER' => 'reminder',
        'PROJECT' => 'goal',
        'NOTE' => 'note',
        'AREA' => 'area',
        _ => 'to-do',
      };

  // Quotes keep words like "from" and "to" inside a title from reading as part of the sentence.
  static String _q(String t) => '"${t.replaceAll('"', "'")}"';

  /// A choice and what is said for it; no words means "ask for a new name".
  List<(String, String?)> _choices(AskOption o) {
    final kind = o.kind ?? a.kind ?? 'TASK';
    final w = _word(kind);
    final t = _q(o.title);
    if (a.kind == 'REMOVED') return [('Bring it back', 'Bring back $w: $t')];
    return switch (kind) {
      'HABIT' => [('Pause', 'Pause $w: $t'), ('Rename', null), ('Remove', 'Remove $w: $t')],
      'PROJECT' => [
          if (o.detail.contains('paused')) ('Resume', 'Bring back $w: $t') else ('Pause', 'Pause $w: $t'),
          ('Rename', null),
          ('Let go', 'Remove $w: $t'),
        ],
      'AREA' => [
          ('Make it my main area', 'Make $t my main area'),
          ('Make it secondary', 'Make $t secondary'),
          ('Maintain only', 'Make $t maintain'),
          ('Put it later', 'Make $t later'),
          ('Rename', null),
        ],
      'NOTE' => [('Rename', null), ('Remove', 'Remove $w: $t')],
      _ => [('Move to tomorrow', 'Set $w: $t to tomorrow'), ('Rename', null), ('Remove', 'Remove $w: $t')],
    };
  }

  Future<void> _open(BuildContext context, AskOption o) async {
    final picked = await showAllySheet<(String, String?)>(
      context,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(o.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AllyType.h2(color: ctx.ac.ink)),
        const SizedBox(height: Sp.x3),
        for (final choice in _choices(o)) ...[
          AllyButton(choice.$1, kind: AllyButtonKind.secondary, wide: true, onPressed: () => Navigator.of(ctx).pop(choice)),
          const SizedBox(height: Sp.x2),
        ],
      ]),
    );
    if (picked == null || !context.mounted) return;
    final command = picked.$2;
    if (command != null) return onCommand(command);
    var typed = o.title;
    final name = await showAllySheet<String>(
      context,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Rename', style: AllyType.h2(color: ctx.ac.ink)),
        const SizedBox(height: Sp.x3),
        TextFormField(
          initialValue: o.title,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          style: AllyType.body(color: ctx.ac.ink),
          onChanged: (v) => typed = v,
          onFieldSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        const SizedBox(height: Sp.x3),
        AllyButton('Rename', wide: true, onPressed: () => Navigator.of(ctx).pop(typed)),
      ]),
    );
    final clean = name?.trim() ?? '';
    if (clean.isNotEmpty && clean != o.title) {
      onCommand('Rename ${_word(o.kind ?? a.kind ?? 'TASK')}: ${_q(o.title)} to $clean');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    return Padding(
      padding: const EdgeInsets.only(top: Sp.x2),
      child: AllyCard(
        padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x2, Sp.x1),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(a.text, style: AllyType.eyebrow(color: c.faint)),
          for (final (i, o) in a.options.indexed) ...[
            if (i > 0) Divider(color: c.line, height: 1),
            Pressable(
              scale: 0.985,
              onTap: () => _open(context, o),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o.title, style: AllyType.body(color: c.ink, w: FontWeight.w600)),
                      if (o.detail.isNotEmpty) Text(o.detail, style: AllyType.small(color: c.muted)),
                    ]),
                  ),
                  Icon(Icons.more_horiz_rounded, size: 20, color: c.faint),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
