import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/di/service_locator.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/appearance.dart';
import '../../design/components.dart';
import '../../design/rings.dart';
import '../../design/tokens.dart';
import '../../design/scene.dart';
import '../../design/type.dart';
import '../chat/starters.dart' show talkRequest;
import '../places/now_cubit.dart' show placesRefresh;
import '../today/day_shape.dart' show duration;
import '../life/life_page.dart';
import 'area_page.dart';
import 'areas_overview.dart';
import 'to_sort_card.dart';

/// Life (the second tab): every part of the person's life on one wheel, the
/// areas in focus first, the rest kept alive. One screen should answer
/// "where am I with everything?".
class AreasHomeScreen extends StatefulWidget {
  /// For tests.
  final LifeRepository? repo;
  const AreasHomeScreen({super.key, this.repo});

  @override
  State<AreasHomeScreen> createState() => _AreasHomeScreenState();
}

class _AreasHomeScreenState extends State<AreasHomeScreen> {
  late final LifeRepository _repo = widget.repo ?? getIt<LifeRepository>();
  AreasOverview? _data;
  // Ideas parked for later (the frozen design's "Parked ideas"), best effort.
  List<({String title, String? when})> _ideas = const [];
  String? _error;
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    placesRefresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    placesRefresh.removeListener(_load);
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await loadAreasOverview(_repo);
      _loadIdeas();
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted && _data == null) setState(() => _error = e.message);
    }
  }

  Future<void> _loadIdeas() async {
    try {
      final d = await _repo.life();
      final ideas = ((d['ideas'] as List?) ?? const []).whereType<Map<String, dynamic>>().take(3).map((i) => (title: '${i['title']}', when: i['when'] == null ? null : 'Back ${i['when']}')).toList();
      if (mounted) setState(() => _ideas = ideas);
    } catch (_) {}
  }

  Future<void> _open(BuildContext themed, int index) async {
    final data = _data;
    if (data == null) return;
    final area = data.areas[index];
    final gone = await Navigator.of(themed).push(MaterialPageRoute<AreaLetGo>(
      builder: (_) => AreaPage(area: area, colorIndex: index, canSetTime: data.full, repo: _repo),
    ));
    await _load();
    // The area page closes when its area is let go; the way back is offered here.
    if (gone == null || !themed.mounted) return;
    showAllyToast(themed, 'Let go of ${gone.name}. Nothing in it was deleted.', onUndo: () async {
      try {
        await _repo.updateArea(gone.id, isActive: true);
        placesRefresh.value++;
        await _load();
      } on ApiException catch (e) {
        if (themed.mounted) showAllyToast(themed, e.message);
      }
    });
  }

  Future<void> _add(BuildContext themed) async {
    _name.clear();
    final name = await showAllySheet<String>(
      themed,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Add an area', style: AllyType.h2(color: ctx.ac.ink)),
          const SizedBox(height: Sp.x1),
          Text('A part of your life you want to keep an eye on.', style: AllyType.body(color: ctx.ac.muted)),
          const SizedBox(height: Sp.x3),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 40,
            style: AllyType.body(color: ctx.ac.ink),
            decoration: const InputDecoration(hintText: 'For example: Health', counterText: ''),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
          const SizedBox(height: Sp.x3),
          AllyButton('Add', wide: true, onPressed: () => Navigator.of(ctx).pop(_name.text)),
        ],
      ),
    );
    final clean = name?.trim() ?? '';
    if (clean.isEmpty || !themed.mounted) return;
    try {
      // The server keeps a colour per area; the app colours by position, so any value does.
      await _repo.createArea(name: clean, color: '#8B909C', tier: AreaMode.maintain.tier);
      placesRefresh.value++;
      if (themed.mounted) showAllyToast(themed, '$clean added. It starts in Maintain.');
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(data: AllyAppearance.themeOf(context), child: Builder(builder: _page));
  }

  Widget _page(BuildContext themed) {
    final c = themed.ac;
    final data = _data;
    return ColoredBox(
      color: c.bg,
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: c.ink,
          backgroundColor: c.raised,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Sp.side, Sp.x2, Sp.side, Sp.x6),
            children: [
              if (data == null && _error == null)
                const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AllySkeleton(height: 34, width: 180),
                  SizedBox(height: Sp.x5),
                  Center(child: AllySkeleton(height: 220, width: 220, radius: 110)),
                  SizedBox(height: Sp.x5),
                  AllySkeleton(height: 210, radius: Rad.card),
                ])
              else if (data == null)
                AllyCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text("Couldn't load your areas", style: AllyType.h2(color: c.ink)),
                    const SizedBox(height: Sp.x1),
                    Text(_error!, style: AllyType.body(color: c.muted)),
                    const SizedBox(height: Sp.x4),
                    AllyButton('Try again', onPressed: _load),
                  ]),
                )
              else
                Stagger(children: _content(themed, c, data)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext themed, AllyColors c, AreasOverview data) {
    final focus = [for (var i = 0; i < data.areas.length; i++) if (data.areas[i].mode == AreaMode.push) i];
    final alive = [for (var i = 0; i < data.areas.length; i++) if (data.areas[i].mode != AreaMode.push) i];
    final sub = data.areas.isEmpty
        ? 'Every part of your life, in one place'
        : focus.isEmpty
            ? 'Everything kept alive'
            : '${focus.length == 1 ? 'One area' : '${focus.length} areas'} in focus, the rest kept alive';
    final header = AllyPageHeader(title: 'Life', sub: sub, scene: SceneKind.quiet);
    // Everything on one page: your picture, what you're trying, ideas, wins.
    final whole = AllyCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LifePage(repo: _repo))),
      child: Row(children: [
        Icon(Icons.auto_stories_outlined, color: c.muted),
        const SizedBox(width: Sp.x3),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('See your whole life', style: AllyType.body(color: c.ink, w: FontWeight.w600)),
            Text("Your picture, what you're trying, parked ideas and wins", style: AllyType.small(color: c.faint)),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: c.faint),
      ]),
    );
    if (data.areas.isEmpty) {
      return [
        header,
        AllyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Nothing here yet', style: AllyType.h2(color: c.ink)),
            const SizedBox(height: Sp.x1),
            Text('Add the parts of your life you want to keep moving: work, health, a skill, people. Ally tracks each one.',
                style: AllyType.body(color: c.muted)),
            const SizedBox(height: Sp.x4),
            AllyButton('Add an area', wide: true, onPressed: () => _add(themed)),
            const SizedBox(height: Sp.x1),
            AllyButton('Tell Ally instead', kind: AllyButtonKind.ghost, wide: true, onPressed: () => talkRequest.value++),
          ]),
        ),
        whole,
      ];
    }
    final active = data.areas.where((a) => a.mode != AreaMode.rest).length;
    return [
      header,
      LifeWheel(
        spokes: [
          for (var i = 0; i < data.areas.length; i++)
            WheelSpoke(data.areas[i].name, c.area(i), data.areas[i].value, note: data.areas[i].mode == AreaMode.rest ? 'Resting' : null),
        ],
        onTap: (i) => _open(themed, i),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('$active', style: AllyType.h2(color: c.ink)),
          Text('active', style: AllyType.eyebrow(color: c.faint)),
        ]),
      ),
      Text('This week. A fuller petal had more of you.', textAlign: TextAlign.center, style: AllyType.small(color: c.faint)),
      if (data.capacityNote != null)
        AllyBanner(data.capacityNote!, icon: Icons.balance_rounded)
      else if (data.full && data.neededMinutes > 0 && data.freeMinutes > 0)
        Text('This week asks for ${duration(data.neededMinutes)}. You have about ${duration(data.freeMinutes)} free.',
            textAlign: TextAlign.center, style: AllyType.small(color: c.faint)),
      ToSortCard(repo: _repo, areas: [for (final a in data.areas) if (a.mode != AreaMode.rest) (id: a.id, name: a.name)]),
      if (focus.isNotEmpty) ...[
        const AllySectionHead('In focus'),
        for (final i in focus) _focusCard(themed, c, data.areas[i], i),
      ],
      if (alive.isNotEmpty) ...[
        AllySectionHead(focus.isEmpty ? 'Your areas' : 'Kept alive'),
        AllyCard(
          padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x1),
          child: Column(children: [
            for (var k = 0; k < alive.length; k++) ...[
              if (k > 0) Divider(color: c.line, height: 1),
              _row(themed, c, data.areas[alive[k]], alive[k]),
            ],
          ]),
        ),
      ],
      if (_ideas.isNotEmpty) ...[
        const AllySectionHead('Parked ideas', note: 'safe for later'),
        AllyCard(
          padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x1),
          child: Column(children: [
            for (var k = 0; k < _ideas.length; k++) ...[
              if (k > 0) Divider(color: c.line, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                child: Row(children: [
                  Expanded(child: Text(_ideas[k].title, style: AllyType.body(color: c.ink, w: FontWeight.w600))),
                  if (_ideas[k].when != null) Text(_ideas[k].when!, style: AllyType.small(color: c.faint)),
                ]),
              ),
            ],
          ]),
        ),
      ],
      whole,
      AllyButton('Add an area', kind: AllyButtonKind.secondary, icon: Icons.add_rounded, wide: true, onPressed: () => _add(themed)),
    ];
  }

  /// An area in focus: a bigger ring, what it is for, and where it stands.
  Widget _focusCard(BuildContext themed, AllyColors c, AreaStanding a, int i) => AllyCard(
        onTap: () => _open(themed, i),
        child: Semantics(
          label: '${a.name}, ${a.mode.label}, ${a.progressLine == null ? '' : '${a.progressLine}, '}${a.status}${a.latest == null ? '' : ', ${a.latest}'}',
          excludeSemantics: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              ProgressRing(
                value: a.value,
                color: c.area(i),
                size: 52,
                stroke: 6,
                child: Text('${(a.value * 100).round()}%', style: AllyType.num(color: c.muted, size: 11)),
              ),
              const SizedBox(width: Sp.x3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: Sp.x2, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(a.name, style: AllyType.h3(color: c.ink)),
                    ModeTag(a.mode.label),
                  ]),
                  if (a.goals.isNotEmpty)
                    Text(a.goals.first, maxLines: 2, overflow: TextOverflow.ellipsis, style: AllyType.small(color: c.muted)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: c.faint),
            ]),
            const SizedBox(height: Sp.x3),
            Divider(color: c.line, height: 1),
            const SizedBox(height: Sp.x3),
            Text(a.progressLine ?? a.status, style: AllyType.small(color: c.ink, w: FontWeight.w500)),
            if (a.progressLine != null) Text(a.status, style: AllyType.small(color: c.faint)),
            if (a.latest != null) Text(a.latest!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AllyType.small(color: c.faint)),
          ]),
        ),
      );

  Widget _row(BuildContext themed, AllyColors c, AreaStanding a, int i) => Pressable(
        scale: 0.985,
        semanticLabel: '${a.name}, ${a.mode.label}, ${a.progressLine == null ? '' : '${a.progressLine}, '}${a.status}${a.latest == null ? '' : ', ${a.latest}'}',
        onTap: () => _open(themed, i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Sp.x3),
          child: Row(children: [
            ExcludeSemantics(child: ProgressRing(value: a.value, color: c.area(i))),
            const SizedBox(width: Sp.x3),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: Sp.x2, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(a.name, style: AllyType.body(color: c.ink, w: FontWeight.w500)),
                  ModeTag(a.mode.label),
                ]),
                if (a.progressLine != null) Text(a.progressLine!, style: AllyType.small(color: c.muted)),
                Text(a.status, style: AllyType.small(color: c.faint)),
                if (a.latest != null) Text(a.latest!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AllyType.small(color: c.faint)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: c.faint),
          ]),
        ),
      );
}
