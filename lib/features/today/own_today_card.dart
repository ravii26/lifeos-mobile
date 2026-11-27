import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';

/// Today's planned things from what the person gave Ally (any subject), with
/// the line about this moment. Nothing shows at night, when there is nothing,
/// offline, or on a server from before this.
class OwnTodayCard extends StatefulWidget {
  final LifeRepository repo;
  const OwnTodayCard({super.key, required this.repo});

  @override
  State<OwnTodayCard> createState() => _OwnTodayCardState();
}

class _OwnTodayCardState extends State<OwnTodayCard> {
  String? _now;
  List<Json> _plans = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await widget.repo.ownToday();
      if (!mounted) return;
      setState(() {
        _now = asStringOrNull(r['now']);
        _plans = ((r['plans'] as List?) ?? const []).whereType<Json>().toList();
      });
    } on ApiException catch (_) {
    } catch (_) {}
  }

  Future<void> _done(Json plan) async {
    try {
      final id = await widget.repo.markPlanDone(asString(plan['title']), asStringOrNull(plan['topic']));
      await _load();
      if (!mounted) return;
      showAllyToast(
        context,
        'Kept: ${asString(plan['title'])}.',
        onUndo: id == null
            ? null
            : () async {
                try {
                  await widget.repo.undo(id);
                  await _load();
                } on ApiException catch (_) {}
              },
      );
    } on ApiException catch (e) {
      if (mounted) showAllyToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_plans.isEmpty && _now == null) return const SizedBox.shrink();
    final c = context.ac;
    return AllyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('FROM WHAT YOU GAVE ALLY', style: AllyType.eyebrow(color: c.faint)),
          if (_now != null) ...[const SizedBox(height: Sp.x1), Text(_now!, style: AllyType.body(color: c.ink, w: FontWeight.w600))],
          for (final plan in _plans)
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.x2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asString(plan['title']), style: AllyType.body(color: plan['done'] == true ? c.faint : c.ink)),
                        Text(
                          [?asStringOrNull(plan['time']), if (asString(plan['topic']) != 'Other') asString(plan['topic']), if (plan['done'] == true) 'Done'].join(' · '),
                          style: AllyType.small(color: c.faint),
                        ),
                      ],
                    ),
                  ),
                ),
                if (plan['done'] != true) AllyButton('Done', kind: AllyButtonKind.ghost, semanticLabel: 'Done: ${asString(plan['title'])}', onPressed: () => _done(plan)),
              ],
            ),
        ],
      ),
    );
  }
}
