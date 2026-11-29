import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/di/service_locator.dart';
import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../places/now_cubit.dart' show placesRefresh;
import 'you_page.dart';

/// You → Food log (plan FD4): off by default, for whoever wants it. On, Talk
/// keeps what they ate with a rough protein count, Now shows "Food today", and
/// with a target an evening line comes when the day looks short. Off, nothing
/// about food shows anywhere.
class FoodPage extends StatefulWidget {
  final LifeRepository? repo;
  const FoodPage({super.key, this.repo});

  @override
  State<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends State<FoodPage> {
  late final LifeRepository _repo = widget.repo ?? getIt<LifeRepository>();
  Json? _d;
  String? _error;
  bool _busy = false;
  static const _targets = [60, 80, 100, 120, 150];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await _repo.food();
      if (mounted) setState(() => (_d = d, _error = null));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.statusCode == 404 ? 'This needs the latest server.' : e.message);
    }
  }

  Future<void> _set(BuildContext themed, {bool? on, int? target, String? said}) async {
    setState(() => _busy = true);
    try {
      final d = await _repo.setFood(on: on, target: target);
      placesRefresh.value++;
      if (mounted) setState(() => _d = d);
      if (said != null && themed.mounted) showAllyToast(themed, said);
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final on = asBool(d?['on']);
    final target = d?['target'] == null ? null : asInt(d!['target']);
    final items = ((d?['items'] as List?) ?? const []).whereType<Json>().toList();
    return YouPage(
      title: 'Food log',
      sub: 'Only if you want it. Off, nothing about food comes up anywhere.',
      loading: d == null && _error == null,
      error: _error,
      onRetry: _load,
      onRefresh: _load,
      children: (themed, c) => [
        AllyCard(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Keep what I eat', style: AllyType.body(color: c.ink, w: FontWeight.w600)),
                Text('Say it in Talk: "had 2 eggs and dal for lunch".', style: AllyType.small(color: c.muted)),
              ]),
            ),
            AllySwitch(
              value: on,
              semanticLabel: 'Keep what I eat',
              onChanged: _busy ? null : (v) => _set(themed, on: v, said: v ? 'Food log is on.' : 'Food log is off.'),
            ),
          ]),
        ),
        if (on) ...[
          const AllySectionHead('Protein a day', note: 'optional'),
          Text(
            target == null
                ? 'With a target, one quiet line on Now in the evening if the day looks short. Never a message.'
                : 'About $target g a day. A rough guide, never a score.',
            style: AllyType.small(color: c.muted),
          ),
          Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
            for (final t in _targets)
              AllyChip('$t g',
                  selected: target == t,
                  onTap: _busy ? null : () => _set(themed, target: target == t ? 0 : t, said: target == t ? 'No protein target.' : 'Protein target: $t g a day.')),
          ]),
          AllySectionHead('Today', note: items.isEmpty ? null : 'about ${asInt(d?['protein'])} g protein'),
          if (items.isEmpty)
            Text('Nothing yet today.', style: AllyType.body(color: c.muted))
          else
            AllyCard(
              padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x1),
              child: Column(children: [
                for (var k = 0; k < items.length; k++) ...[
                  if (k > 0) Divider(color: c.line, height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(asString(items[k]['title']), style: AllyType.body(color: c.ink, w: FontWeight.w500)),
                          if (items[k]['meal'] != null)
                            Text(_cap(asString(items[k]['meal'])), style: AllyType.small(color: c.faint)),
                        ]),
                      ),
                      Text('${asInt(items[k]['grams'])} g', style: AllyType.num(color: c.muted)),
                    ]),
                  ),
                ],
              ]),
            ),
        ],
      ],
    );
  }

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
