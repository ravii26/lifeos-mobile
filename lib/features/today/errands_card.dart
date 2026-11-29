import 'package:flutter/material.dart';

import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../places/now_cubit.dart' show placesRefresh;

/// Errands, by place (plan Part J: WE4): on a Saturday or Sunday, open
/// to-dos that name a place, grouped so one trip covers several. Ticks count
/// like anywhere else. Absent on weekdays, when there is nothing, offline, or
/// on an older server.
class ErrandsCard extends StatefulWidget {
  final LifeRepository repo;
  final DateTime Function()? clock;
  const ErrandsCard({super.key, required this.repo, this.clock});

  @override
  State<ErrandsCard> createState() => _ErrandsCardState();
}

class _ErrandsCardState extends State<ErrandsCard> {
  List<({String place, List<Json> items})> _groups = const [];
  final Set<String> _ticked = {};

  bool get _weekend => (widget.clock ?? DateTime.now)().weekday >= DateTime.saturday;

  @override
  void initState() {
    super.initState();
    placesRefresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    placesRefresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!_weekend) return;
    try {
      final r = await widget.repo.errands();
      final groups = [
        for (final g in ((r['groups'] as List?) ?? const []).whereType<Json>())
          (place: asString(g['place']), items: ((g['items'] as List?) ?? const []).whereType<Json>().toList()),
      ];
      if (mounted) setState(() => _groups = groups);
    } catch (_) {
      // Quietly absent.
    }
  }

  Future<void> _tick(Json item) async {
    final id = asString(item['id']);
    setState(() => _ticked.add(id));
    try {
      final undo = await widget.repo.respondNow('TASK', id, 'DONE');
      if (mounted) {
        showAllyToast(context, 'Done', onUndo: undo == null
            ? null
            : () async {
                try {
                  await widget.repo.undo(undo);
                  if (mounted) setState(() => _ticked.remove(id));
                } catch (_) {}
              });
      }
    } catch (_) {
      if (mounted) setState(() => _ticked.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_weekend || _groups.isEmpty) return const SizedBox.shrink();
    final c = context.ac;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const AllySectionHead('Errands, by place', note: 'one trip each'),
      const SizedBox(height: Sp.x2),
      AllyCard(
        padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x2, Sp.x2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var k = 0; k < _groups.length; k++) ...[
            if (k > 0) ...[const SizedBox(height: Sp.x2), Divider(color: c.line, height: 1), const SizedBox(height: Sp.x2)],
            Row(children: [
              Icon(Icons.place_outlined, size: 18, color: c.muted),
              const SizedBox(width: Sp.x2),
              Expanded(child: Text(_groups[k].place, style: AllyType.body(color: c.ink, w: FontWeight.w600))),
            ]),
            for (final i in _groups[k].items)
              Row(children: [
                const SizedBox(width: 26),
                Expanded(
                  child: Text(asString(i['title']),
                      style: AllyType.small(color: _ticked.contains(asString(i['id'])) ? c.faint : c.muted)
                          .copyWith(decoration: _ticked.contains(asString(i['id'])) ? TextDecoration.lineThrough : null)),
                ),
                AllyCheck(
                  done: _ticked.contains(asString(i['id'])),
                  semanticLabel: asString(i['title']),
                  onTap: _ticked.contains(asString(i['id'])) ? null : () => _tick(i),
                ),
              ]),
          ],
        ]),
      ),
    ]);
  }
}
