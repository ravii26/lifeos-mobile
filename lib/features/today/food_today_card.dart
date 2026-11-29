import 'package:flutter/material.dart';

import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../places/now_cubit.dart' show placesRefresh;
import '../you/food_page.dart';

/// "Food today" on Now, only for someone who turned the food log on (FD4):
/// the rough protein so far and, in the evening with a target, one quiet line
/// with foods they already eat. Absent when the log is off, offline, or on an
/// older server: nothing about food shows for anyone who didn't ask.
class FoodTodayCard extends StatefulWidget {
  final LifeRepository repo;
  const FoodTodayCard({super.key, required this.repo});

  @override
  State<FoodTodayCard> createState() => _FoodTodayCardState();
}

class _FoodTodayCardState extends State<FoodTodayCard> {
  Json? _d;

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
      final d = await widget.repo.food();
      if (mounted) setState(() => _d = d);
    } catch (_) {
      // Quietly absent.
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null || !asBool(d['on'])) return const SizedBox.shrink();
    final c = context.ac;
    final protein = asInt(d['protein']);
    final target = d['target'] == null ? null : asInt(d['target']);
    final hint = asStringOrNull(d['hint']);
    final n = ((d['items'] as List?) ?? const []).length;
    return AllyCard(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => FoodPage(repo: widget.repo)))
          .then((_) => _load()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AllyKick('Food today', icon: Icons.restaurant_outlined),
        const SizedBox(height: Sp.x3),
        Text(
          n == 0
              ? 'Nothing kept yet. Say it in Talk when you like.'
              : 'About $protein g protein${target == null ? '' : ' of $target'}, from $n ${n == 1 ? 'thing' : 'things'}.',
          style: AllyType.body(color: c.ink),
        ),
        if (hint != null) ...[
          const SizedBox(height: Sp.x1),
          Text(hint, style: AllyType.small(color: c.muted)),
        ],
      ]),
    );
  }
}
