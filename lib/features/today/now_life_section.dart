import 'package:flutter/material.dart';

import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/rings.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../areas/area_page.dart';
import '../areas/areas_overview.dart';
import '../chat/starters.dart' show lifeTabRequest;
import '../places/now_cubit.dart' show placesRefresh;

/// "Your life" on Now: the areas in focus, each a ring with where it stands,
/// and a way to the Life tab (the frozen design's Now). Hidden when there is
/// nothing to show or the areas can't load: Now never waits on it.
class NowLifeSection extends StatefulWidget {
  final LifeRepository repo;
  const NowLifeSection({super.key, required this.repo});

  @override
  State<NowLifeSection> createState() => _NowLifeSectionState();
}

class _NowLifeSectionState extends State<NowLifeSection> {
  AreasOverview? _data;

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
      final d = await loadAreasOverview(widget.repo);
      if (mounted) setState(() => _data = d);
    } catch (_) {
      // Quietly absent (offline, an older server): the Life tab says what went wrong.
    }
  }

  /// The areas in focus; with none, the two that moved most this week.
  static List<int> shown(List<AreaStanding> areas) {
    final focus = [for (var i = 0; i < areas.length; i++) if (areas[i].mode == AreaMode.push) i];
    if (focus.isNotEmpty) return focus.take(3).toList();
    final rest = [for (var i = 0; i < areas.length; i++) if (areas[i].mode != AreaMode.rest) i]
      ..sort((a, b) => areas[b].value.compareTo(areas[a].value));
    return rest.take(2).toList();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null || d.areas.isEmpty) return const SizedBox.shrink();
    final c = context.ac;
    final rows = shown(d.areas);
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AllySectionHead('Your life', action: 'Explore', onAction: () => lifeTabRequest.value++),
      const SizedBox(height: Sp.x2),
      AllyCard(
        padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x1),
        child: Column(children: [
          for (var k = 0; k < rows.length; k++) ...[
            if (k > 0) Divider(color: c.line, height: 1),
            _row(context, c, d, rows[k]),
          ],
        ]),
      ),
    ]);
  }

  Widget _row(BuildContext context, AllyColors c, AreasOverview d, int i) {
    final a = d.areas[i];
    final line = a.progressLine ?? a.status;
    return Pressable(
      scale: 0.985,
      semanticLabel: '${a.name}${a.mode == AreaMode.push ? ', in focus' : ''}, $line',
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute<AreaLetGo>(
          builder: (_) => AreaPage(area: a, colorIndex: i, canSetTime: d.full, repo: widget.repo),
        ));
        placesRefresh.value++;
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.x3),
        child: Row(children: [
          ExcludeSemantics(child: ProgressRing(value: a.value, color: c.area(i), size: 36, stroke: 4.5)),
          const SizedBox(width: Sp.x3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: a.name, style: AllyType.body(color: c.ink, w: FontWeight.w600)),
                if (a.mode == AreaMode.push) TextSpan(text: '  in focus', style: AllyType.small(color: c.faint, w: FontWeight.w600)),
              ])),
              Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: AllyType.small(color: c.muted)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.faint),
        ]),
      ),
    );
  }
}
