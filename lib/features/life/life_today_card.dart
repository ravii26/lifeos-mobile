import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../places/now_cubit.dart' show placesRefresh;
import '../../core/life/day_learning.dart';
import '../today/day_shape.dart' show blocksForWeekday;
import '../you/day_learning_page.dart';
import 'life_page.dart';

/// On Today, at most one line from your life page: something you are trying
/// (and, on day 7, one tap to keep it), or an idea whose day came. Nothing
/// shows when there is nothing, offline, or on an older server.
class LifeTodayCard extends StatefulWidget {
  final LifeRepository repo;
  const LifeTodayCard({super.key, required this.repo});

  @override
  State<LifeTodayCard> createState() => _LifeTodayCardState();
}

class _LifeTodayCardState extends State<LifeTodayCard> {
  Json? _try;
  Json? _idea;
  // A bedtime step that is ready (day_learning.dart), as "0:00".
  String? _step;
  // One of their rules that meets today's plans.
  String? _rule;
  bool _gone = false;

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
    try {
      final d = await widget.repo.life();
      if (!mounted) return;
      final tries = ((d['trying'] as List?) ?? const []).whereType<Json>().toList();
      final ideas = ((d['ideas'] as List?) ?? const []).whereType<Json>().where((i) => i['due'] == true).toList();
      setState(() {
        _try = tries.where((t) => t['ready'] == true).firstOrNull ?? tries.firstOrNull;
        _idea = ideas.firstOrNull;
        _rule = (d['ruleToday'] as Json?)?['title'] as String?;
      });
    } catch (_) {
      // Quiet: Today works without it.
    }
    await _bedtime();
  }

  /// Only when they picked a bedtime to move towards and allowed usage access.
  Future<void> _bedtime() async {
    try {
      final target = await DayLearning.target();
      if (target == null || !await DayLearning.hasAccess()) return;
      final nights = await DayLearning.nights() ?? const <Night>[];
      final today = blocksForWeekday(await widget.repo.daySchedule(), DateTime.now().weekday % 7);
      if (today.isEmpty) return;
      final end = today.last.end;
      final step = nextBedtimeStep(current: end < 12 * 60 ? end + 24 * 60 : end, target: target, nights: nights);
      if (mounted) setState(() => _step = step == null ? null : clockOf(step));
    } catch (_) {}
  }

  Future<void> _decide(String choice) async {
    final t = _try!;
    try {
      final r = await widget.repo.decideTry('${t['id']}', choice);
      if (!mounted) return;
      setState(() => _gone = true);
      final undo = r['activityId'] as String?;
      showAllyToast(context, '${r['message']}',
          onUndo: undo == null
              ? null
              : () async {
                  await widget.repo.undo(undo);
                  if (mounted) setState(() => _gone = false);
                  await _load();
                });
    } on ApiException catch (e) {
      if (mounted) showAllyToast(context, e.message);
    }
  }

  void _open() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LifePage(repo: widget.repo))).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    final t = _try, i = _idea;
    if (_gone || (t == null && i == null && _step == null && _rule == null)) return const SizedBox.shrink();
    if (_rule != null && t == null && i == null && _step == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.x1),
        child: Row(children: [
          Icon(Icons.bookmark_border_rounded, size: 18, color: c.muted),
          const SizedBox(width: Sp.x2),
          Expanded(child: Text('Your rule for today: $_rule', style: AllyType.small(color: c.muted))),
        ]),
      );
    }
    if (_step != null && (t == null || t['ready'] != true)) {
      return Pressable(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DayLearningPage(repo: widget.repo))).then((_) => _load()),
        semanticLabel: 'Bedtime step ready: $_step. Opens your day',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Sp.x1),
          child: Row(children: [
            Icon(Icons.bedtime_outlined, size: 18, color: c.muted),
            const SizedBox(width: Sp.x2),
            Expanded(child: Text('Your bedtime held. Next step, if you like: $_step', style: AllyType.small(color: c.muted))),
            Icon(Icons.chevron_right_rounded, color: c.faint),
          ]),
        ),
      );
    }
    if (t != null && t['ready'] == true) {
      return AllyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${t['line']}', style: AllyType.body(color: c.ink)),
          const SizedBox(height: Sp.x2),
          Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
            AllyChip('Keep it', onTap: () => _decide('KEEP')),
            AllyChip('Drop it', onTap: () => _decide('DROP')),
            AllyChip('Not now', onTap: () => setState(() => _gone = true)),
          ]),
        ]),
      );
    }
    final line = t != null ? '${t['line']}' : 'An idea you parked is back: ${i!['title']}';
    return Pressable(
      onTap: _open,
      semanticLabel: '$line. Opens your life page',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.x1),
        child: Row(children: [
          Icon(t != null ? Icons.lightbulb_outline_rounded : Icons.inventory_2_outlined, size: 18, color: c.muted),
          const SizedBox(width: Sp.x2),
          Expanded(child: Text(line, style: AllyType.small(color: c.muted))),
          Icon(Icons.chevron_right_rounded, color: c.faint),
        ]),
      ),
    );
  }
}
