import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/appearance.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import 'give_screen.dart';
import 'given_item.dart';

/// What Ally keeps from what the person gave, by part of life. One-off things
/// to do are in the to-do lists, not here. Each one can be removed, with Undo.
class KeptScreen extends StatefulWidget {
  final LifeRepository repo;
  const KeptScreen({super.key, required this.repo});

  @override
  State<KeptScreen> createState() => _KeptScreenState();
}

class _KeptScreenState extends State<KeptScreen> {
  List<GivenItem>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final rows = await widget.repo.keptEntries();
      if (mounted) setState(() => _items = [for (final r in rows) GivenItem.fromJson(r)]);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.isNotFound ? 'Your server needs the latest update before this works.' : e.message);
    }
  }

  Future<void> _remove(BuildContext themed, GivenItem item) async {
    try {
      final id = await widget.repo.removeEntry(item.id!);
      if (!mounted) return;
      setState(() => _items!.remove(item));
      if (themed.mounted) {
        showAllyToast(
          themed,
          'Removed.',
          onUndo: id == null
              ? null
              : () async {
                  try {
                    await widget.repo.undo(id);
                    await _load();
                  } on ApiException catch (_) {}
                },
        );
      }
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(data: AllyAppearance.themeOf(context), child: Builder(builder: _page));

  Widget _page(BuildContext themed) {
    final c = themed.ac;
    final items = _items;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(backgroundColor: c.bg, foregroundColor: c.ink, elevation: 0, scrolledUnderElevation: 0),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Sp.side, 0, Sp.side, Sp.x6),
          children: [
            Text('What Ally keeps', style: AllyType.h1(color: c.ink)),
            const SizedBox(height: Sp.x4),
            if (_error != null) ...[AllyNote(_error!), const SizedBox(height: Sp.x3), AllyButton('Try again', kind: AllyButtonKind.secondary, onPressed: _load)],
            if (items == null && _error == null) const AllySkeleton(height: 160, radius: Rad.card),
            if (items != null && items.isEmpty) Text('Nothing yet. What you give Ally shows up here.', style: AllyType.body(color: c.muted)),
            if (items != null)
              for (final group in byTopic(items).entries) ...[
                const SizedBox(height: Sp.x4),
                Text(group.key, style: AllyType.h2(color: c.ink)),
                const SizedBox(height: Sp.x2),
                AllyCard(
                  padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x1, Sp.x1, Sp.x1),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var k = 0; k < group.value.length; k++) ...[
                        if (k > 0) Divider(color: c.line, height: 1),
                        GivenRow(
                          item: group.value[k],
                          trailing: IconButton(tooltip: 'Remove ${group.value[k].title}', icon: Icon(Icons.close_rounded, color: c.faint), onPressed: () => _remove(themed, group.value[k])),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}
