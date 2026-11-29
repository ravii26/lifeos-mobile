import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/api_client.dart' show QueuedOfflineException;
import '../../core/api/api_exception.dart';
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
import 'areas_overview.dart';
import '../session/done_choice.dart';
import '../session/completion_screen.dart';
import '../session/focus_session_screen.dart';
import 'concrete_goal_screen.dart';
import 'milestones.dart';
import '../../design/trend_line.dart';
import 'number_sheets.dart';
import 'plan_mode_sheet.dart';
import 'rename_sheet.dart';
import 'step_sheet.dart';
import '../routines/new_routine_screen.dart';
import '../routines/routine_page.dart';
import 'tastes_sheet.dart';

/// What the area page pops with when its area was let go, so the list can offer Undo.
class AreaLetGo {
  final String id;
  final String name;
  const AreaLetGo(this.id, this.name);
}

/// One area: where it stands this week, its mode, the time it gets, and what
/// is next in it.
class AreaPage extends StatefulWidget {
  final AreaStanding area;

  /// Its position in the person's list, which decides its colour.
  final int colorIndex;

  /// False on a server that cannot store weekly time yet.
  final bool canSetTime;
  final LifeRepository repo;

  /// Opens this step's edit sheet as soon as the page shows (from Search).
  final String? openStepId;

  const AreaPage({super.key, required this.area, required this.colorIndex, required this.canSetTime, required this.repo, this.openStepId});

  @override
  State<AreaPage> createState() => _AreaPageState();
}

class _AreaPageState extends State<AreaPage> {
  // Refreshed after a step changes, so the page always shows what is true.
  late AreaStanding _area = widget.area;
  late AreaMode _mode = widget.area.mode;
  late int? _weekly = widget.area.weeklyMinutes;
  bool _saving = false;

  // Weekly time moves in half hours, up to 40 hours.
  static const _step = 30;
  static const _max = 2400;

  Future<void> _setMode(BuildContext themed, AreaMode next) async {
    if (next == _mode || _saving) return;
    final before = _mode;
    setState(() {
      _mode = next;
      _saving = true;
    });
    try {
      await widget.repo.updateArea(widget.area.id, tier: next.tier);
      placesRefresh.value++;
      if (themed.mounted) {
        showAllyToast(themed, '${widget.area.name} is now ${next.label}.', onUndo: () => _setMode(themed, before));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mode = before);
      if (themed.mounted) showAllyToast(themed, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Rename the area, or let it go (kept, not deleted; Undo on the Areas list).
  Future<void> _editArea(BuildContext themed) async {
    if (_saving) return;
    final was = _area.name;
    final answer = await showAllySheet<EditAnswer>(
      themed,
      builder: (_) => RenameSheet(
        heading: 'Edit area',
        name: was,
        letGoLabel: 'Let this area go',
        letGoNote: 'Letting go takes it off your areas. Nothing in it is deleted, and you can undo it.',
      ),
    );
    if (answer == null || !mounted) return;
    setState(() => _saving = true);
    try {
      switch (answer) {
        case EditRename(:final name):
          await _rename(themed, name, was);
        case EditLetGo():
          await widget.repo.updateArea(_area.id, isActive: false);
          placesRefresh.value++;
          if (themed.mounted) Navigator.of(themed).pop(AreaLetGo(_area.id, was));
      }
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _rename(BuildContext themed, String name, String was) async {
    await widget.repo.updateArea(_area.id, name: name);
    placesRefresh.value++;
    await _reload();
    if (!themed.mounted) return;
    showAllyToast(themed, 'Renamed to $name.', onUndo: () async {
      try {
        await widget.repo.updateArea(_area.id, name: was);
        placesRefresh.value++;
        await _reload();
      } on ApiException catch (e) {
        if (themed.mounted) showAllyToast(themed, e.message);
      }
    });
  }

  /// Rename a goal, or let it go (its steps stay; Undo brings the goal back).
  Future<void> _editGoal(BuildContext themed, String id, String title) async {
    final answer = await showAllySheet<EditAnswer>(
      themed,
      builder: (_) => RenameSheet(
        heading: 'Edit goal',
        name: title,
        letGoLabel: 'Let this goal go',
        letGoNote: 'Letting go takes the goal off this area. You can undo it.',
      ),
    );
    if (answer == null || !mounted) return;
    final repo = widget.repo;
    Future<void> apply({String? name, String? status}) async {
      await repo.updateGoal(id, title: name, status: status);
      placesRefresh.value++;
      await _reload();
    }

    try {
      final (message, undo) = switch (answer) {
        EditRename(:final name) => ('Renamed to $name.', () => apply(name: title)),
        EditLetGo() => ('Let go of $title.', () => apply(status: 'ACTIVE')),
      };
      await (answer is EditRename ? apply(name: answer.name) : apply(status: 'ABANDONED'));
      if (!themed.mounted) return;
      showAllyToast(themed, message, onUndo: () async {
        try {
          await undo();
        } on ApiException catch (e) {
          if (themed.mounted) showAllyToast(themed, e.message);
        }
      });
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  // Narrow, still 48 tall: a step row holds two of these beside its tick.
  static const _iconBox = BoxConstraints(minWidth: 36, minHeight: 48);

  Widget _editIcon(AllyColors c, String label, VoidCallback? onTap) => IconButton(
        onPressed: onTap,
        tooltip: label,
        padding: EdgeInsets.zero,
        constraints: _iconBox,
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: Icon(Icons.edit_outlined, size: 20, color: c.muted),
      );

  Future<void> _setWeekly(BuildContext themed, int? next) async {
    if (_saving) return;
    final before = _weekly;
    setState(() {
      _weekly = next;
      _saving = true;
    });
    try {
      await widget.repo.updateArea(widget.area.id, weeklyMinutes: next, clearWeeklyMinutes: next == null);
      placesRefresh.value++;
    } on ApiException catch (e) {
      if (mounted) setState(() => _weekly = before);
      if (themed.mounted) showAllyToast(themed, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _tick(BuildContext themed, AreaStep step) async {
    if (step.done) return;
    setState(() => step.done = true);
    try {
      final id = await widget.repo.respondNow('TASK', step.id, 'DONE');
      placesRefresh.value++;
      if (!themed.mounted) return;
      showAllyToast(
        themed,
        'Done',
        onUndo: id == null
            ? null
            : () async {
                try {
                  await widget.repo.undo(id);
                  placesRefresh.value++;
                  if (mounted) setState(() => step.done = false);
                } on ApiException catch (e) {
                  if (themed.mounted) showAllyToast(themed, e.message);
                }
              },
      );
    } on QueuedOfflineException {
      if (themed.mounted) showAllyToast(themed, "Saved offline. It'll sync when you're back online.");
    } on ApiException catch (e) {
      if (mounted) setState(() => step.done = false);
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(data: AllyAppearance.themeOf(context), child: Builder(builder: _page));
  }

  bool _autoOpened = false;
  bool _settings = false;

  Widget _page(BuildContext themed) {
    final want = widget.openStepId;
    if (want != null && !_autoOpened) {
      _autoOpened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !themed.mounted) return;
        for (final s in _area.nextSteps) {
          if (s.id == want && !s.done) {
            _openStep(themed, s);
            return;
          }
        }
      });
    }
    final c = themed.ac;
    final a = _area;
    final color = c.area(widget.colorIndex);
    final resting = _mode == AreaMode.rest;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(Sp.side, Sp.x2, Sp.side, Sp.x6),
        children: [
          Stagger(children: [
            AllyPageHeader(
              title: a.name,
              sub: [_mode.label == 'Push' ? 'In focus' : _mode.label, if (a.goals.isNotEmpty) a.goals.first].join(' · '),
              scene: resting ? SceneKind.quiet : SceneKind.dawn,
              back: true,
              trailing: _editIcon(c, 'Edit area', _saving ? null : () => _editArea(themed)),
            ),
            if (a.goalDetails.any((g) => g.milestones.isNotEmpty))
              _milestoneBar(c, a.goalDetails.firstWhere((g) => g.milestones.isNotEmpty), a.status, color)
            else
            Row(children: [
              ProgressRing(
                value: resting ? 0 : a.value,
                color: color,
                size: 76,
                stroke: 8,
                semanticLabel: 'This week',
                child: Text('${(a.value * 100).round()}%', style: AllyType.num(color: c.ink)),
              ),
              const SizedBox(width: Sp.x4),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Where the goal stands first, then time this week against plan.
                  if (a.progressLine != null) Text(a.progressLine!, style: AllyType.body(color: c.ink)),
                  Text(a.status, style: AllyType.body(color: c.muted)),
                ]),
              ),
            ]),
            if (a.tastes != null || (_mode == AreaMode.explore && a.goals.isEmpty)) _tastesCard(themed, c, a),
            if (a.numbers.isNotEmpty || (_settings && !resting))
              _section(c, a.numbers.length > 1 ? 'Tracked numbers' : 'Tracked number', [
                for (final n in a.numbers) ...[
                  _numberCard(themed, c, n, color),
                  const SizedBox(height: Sp.x2),
                ],
                if (!resting)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AllyButton(a.numbers.isEmpty ? 'Track a number' : 'Track another number',
                        kind: AllyButtonKind.ghost, icon: Icons.show_chart_rounded, onPressed: () => _trackNumber(themed)),
                  ),
              ]),
            _section(c, 'Next steps', [
              if (a.reworking && a.nextSteps.isNotEmpty && !_reworkHidden) ...[
                _reworkCard(themed, c, a),
                const SizedBox(height: Sp.x3),
              ],
              if (a.nextSteps.isEmpty)
                Text(resting ? 'Resting. Nothing is asked here.' : 'Nothing lined up.', style: AllyType.body(color: c.muted))
              else
                AllyCard(
                  padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x1, Sp.x1, Sp.x1),
                  child: Column(children: [
                    for (var i = 0; i < a.nextSteps.length; i++) ...[
                      if (i > 0) Divider(color: c.line, height: 1),
                      _stepRow(themed, c, a.nextSteps[i]),
                    ],
                  ]),
                ),
              if (!resting) ...[
                const SizedBox(height: Sp.x3),
                AllyButton('Add a step',
                    kind: AllyButtonKind.secondary, icon: Icons.add_rounded, wide: true, onPressed: () => _openStep(themed, null)),
                if (a.nextSteps.isEmpty) ...[
                  const SizedBox(height: Sp.x2),
                  AllyButton(
                    a.goals.isEmpty ? 'Tell Ally what you want here' : 'Ask Ally for the next step',
                    kind: AllyButtonKind.ghost,
                    wide: true,
                    onPressed: () {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      talkRequest.value++;
                    },
                  ),
                ],
              ],
            ]),
            if (a.routines.isNotEmpty || !resting)
              _section(c, 'Routines', [
                for (final r in a.routines)
                  Pressable(
                    scale: 0.985,
                    onTap: () => _openRoutine(themed, r.id, color),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Sp.x2),
                      child: Row(children: [
                        Expanded(child: Text(r.title, style: AllyType.body(color: c.ink))),
                        Text('${r.doneThisWeek}× this week', style: AllyType.num(color: c.faint)),
                        Icon(Icons.chevron_right_rounded, color: c.faint),
                      ]),
                    ),
                  ),
                if (!resting)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AllyButton('Add a routine', kind: AllyButtonKind.ghost, icon: Icons.add_rounded, onPressed: () => _addRoutine(themed)),
                  ),
              ]),
            _section(c, 'Goal', [
              if (a.goals.isEmpty)
                Text('No goal here yet.', style: AllyType.body(color: c.muted))
              else
                for (final (i, g) in a.goals.indexed) ...[
                  if (i > 0) const SizedBox(height: Sp.x3),
                  Row(children: [
                    Expanded(child: Text(g, style: AllyType.body(color: c.ink, w: FontWeight.w500))),
                    if (i < a.goalIds.length && a.goalIds[i].isNotEmpty) _editIcon(c, 'Edit goal: $g', () => _editGoal(themed, a.goalIds[i], g)),
                  ]),
                  if (i < a.goalDetails.length) ..._milestones(themed, c, a.goalDetails[i], color, resting),
                ],
              if (!resting) ...[
                const SizedBox(height: Sp.x3),
                AllyButton(a.goals.isEmpty ? 'Make a goal concrete' : 'Add another goal',
                    kind: a.goals.isEmpty ? AllyButtonKind.main : AllyButtonKind.ghost,
                    icon: Icons.flag_outlined,
                    wide: true,
                    onPressed: () => _concrete(themed)),
              ],
            ]),
            Center(
              child: AllyButton(_settings ? 'Hide settings' : 'Settings for this area',
                  kind: AllyButtonKind.ghost, icon: Icons.tune_rounded, onPressed: () => setState(() => _settings = !_settings)),
            ),
            if (_settings) ...[
            _section(c, 'Mode', [
              AllySegmented<AreaMode>(
                options: {for (final m in AreaMode.values) m: m.label},
                value: _mode,
                onChanged: (m) => _setMode(themed, m),
              ),
              const SizedBox(height: Sp.x2),
              Text(_mode.meaning, style: AllyType.small(color: c.muted)),
              const SizedBox(height: Sp.x2),
              if (a.planned != null)
                Row(children: [
                  Icon(Icons.event_outlined, size: 18, color: c.muted),
                  const SizedBox(width: Sp.x2),
                  Expanded(
                    child: Text('Becomes ${a.planned!.mode.label} on ${shortDay(a.planned!.on)}', style: AllyType.body(color: c.ink)),
                  ),
                  AllyButton('Cancel', kind: AllyButtonKind.ghost, onPressed: _saving ? null : () => _cancelPlanned(themed)),
                ])
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: AllyButton('Plan a change for later',
                      kind: AllyButtonKind.ghost, icon: Icons.event_outlined, onPressed: _saving ? null : () => _planChange(themed)),
                ),
            ]),
            if (widget.canSetTime && !resting)
              _section(c, 'Time each week', [
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_weekly == null ? 'Not set' : duration(_weekly!), style: AllyType.h2(color: c.ink)),
                      Text(
                        _weekly == null
                            ? (a.plannedMinutes > 0 ? "Using your goals' targets: ${duration(a.plannedMinutes)}." : 'Ally counts days with something done.')
                            : 'Compared with your free time as a suggestion, never a limit.',
                        style: AllyType.small(color: c.faint),
                      ),
                    ]),
                  ),
                  _round(c, Icons.remove_rounded, 'Less time', _weekly == null ? null : () => _setWeekly(themed, _weekly! - _step <= 0 ? null : _weekly! - _step)),
                  const SizedBox(width: Sp.x2),
                  _round(c, Icons.add_rounded, 'More time',
                      (_weekly ?? 0) >= _max ? null : () => _setWeekly(themed, (_weekly ?? (a.plannedMinutes > 0 ? a.plannedMinutes ~/ _step * _step : 0)) + _step)),
                ]),
              ]),
            ],
          ]),
        ],
      ),
      ),
    );
  }

  /// A goal's milestones: the line, each milestone (reached, current, still to
  /// come) with its edit button, and "Reached it?" once every step of the
  /// current one is done. A goal without them can be split.
  List<Widget> _milestones(BuildContext themed, AllyColors c, AreaGoal g, Color color, bool resting) {
    if (g.milestones.isEmpty) {
      if (resting || g.id.isEmpty) return const [];
      return [
        Align(
          alignment: Alignment.centerLeft,
          child: AllyButton('Split into milestones',
              kind: AllyButtonKind.ghost, icon: Icons.linear_scale_rounded, onPressed: () => _split(themed, g)),
        ),
      ];
    }
    final current = g.current;
    return [
      // The first goal with milestones is already summed up in the bar above.
      if (g.line != null && !identical(g, _area.goalDetails.where((x) => x.milestones.isNotEmpty).firstOrNull)) ...[
        const SizedBox(height: Sp.x1),
        Text(g.line!, style: AllyType.small(color: c.muted)),
      ],
      const SizedBox(height: Sp.x2),
      AllyCard(
        padding: const EdgeInsets.fromLTRB(Sp.x3, Sp.x1, Sp.x1, Sp.x1),
        child: Column(children: [
          for (var i = 0; i < g.milestones.length; i++) ...[
            if (i > 0) Divider(color: c.line, height: 1),
            _milestoneRow(themed, c, g, g.milestones[i], color),
          ],
        ]),
      ),
      if (g.ready && current != null) ...[
        const SizedBox(height: Sp.x2),
        AllyCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Every step of "${current.title}" is done. Reached it?', style: AllyType.body(color: c.ink)),
            const SizedBox(height: Sp.x3),
            Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
              AllyButton('Yes, reached', icon: Icons.flag_rounded, onPressed: () => _reach(themed, g, current)),
              AllyButton('Add a step', kind: AllyButtonKind.ghost, onPressed: () => _openStep(themed, null, under: current)),
            ]),
          ]),
        ),
      ],
    ];
  }

  Widget _milestoneRow(BuildContext themed, AllyColors c, AreaGoal g, Milestone m, Color color) {
    final (icon, tint, said) = switch (m.state) {
      MilestoneState.reached => (Icons.check_circle_rounded, c.done, 'reached'),
      MilestoneState.current => (Icons.radio_button_checked_rounded, color, 'current'),
      MilestoneState.next => (Icons.radio_button_unchecked_rounded, c.faint, 'still to come'),
    };
    final steps = m.state == MilestoneState.current && m.stepsTotal > 0 ? '${m.stepsDone} of ${m.stepsTotal}' : null;
    // One spoken line for the milestone; its edit button stays a separate control.
    return Row(children: [
      Expanded(
        child: Semantics(
          container: true,
          label: '${m.title}, $said${steps == null ? '' : ', $steps steps done'}',
          child: ExcludeSemantics(
            child: Row(children: [
              Icon(icon, size: 20, color: tint),
              const SizedBox(width: Sp.x3),
              Expanded(
                child: Text(m.title,
                    style: AllyType.body(
                        color: m.state == MilestoneState.next ? c.muted : c.ink, w: m.state == MilestoneState.current ? FontWeight.w600 : FontWeight.w400)),
              ),
              if (steps != null) ...[
                const SizedBox(width: Sp.x2),
                Text(steps, style: AllyType.num(color: c.faint)),
              ],
            ]),
          ),
        ),
      ),
      _editIcon(c, 'Edit milestone: ${m.title}', () => _editMilestone(themed, g, m)),
    ]);
  }

  Future<void> _undoToast(BuildContext themed, String message, String? undoId) async {
    if (!themed.mounted) return;
    showAllyToast(themed, message,
        onUndo: undoId == null || undoId.isEmpty
            ? null
            : () async {
                try {
                  await widget.repo.undo(undoId);
                  placesRefresh.value++;
                  await _reload();
                } on ApiException catch (e) {
                  if (themed.mounted) showAllyToast(themed, e.message);
                }
              });
  }

  Future<void> _split(BuildContext themed, AreaGoal g) async {
    final id = await showAllySheet<String>(themed, builder: (_) => SplitGoalSheet(goalId: g.id, goalTitle: g.title, repo: widget.repo));
    if (id == null || !mounted) return;
    placesRefresh.value++;
    await _reload();
    if (!themed.mounted) return;
    await _undoToast(themed, 'Split into milestones. Steps show for the first one.', id);
  }

  Future<void> _editMilestone(BuildContext themed, AreaGoal g, Milestone m) async {
    final answer = await showAllySheet<MilestoneAnswer>(themed,
        builder: (_) => MilestoneSheet(title: m.title, current: m.state == MilestoneState.current, reached: m.state == MilestoneState.reached));
    if (answer == null || !mounted) return;
    final repo = widget.repo;
    try {
      switch (answer) {
        case MilestoneRename(:final title):
          await repo.updateGoal(m.id, title: title);
          placesRefresh.value++;
          await _reload();
          if (!themed.mounted) return;
          showAllyToast(themed, 'Renamed to $title.', onUndo: () async {
            try {
              await repo.updateGoal(m.id, title: m.title);
              await _reload();
            } on ApiException catch (e) {
              if (themed.mounted) showAllyToast(themed, e.message);
            }
          });
        case MilestoneReached():
          if (themed.mounted) await _reach(themed, g, m);
        case MilestoneLetGo():
          final r = await repo.letGoMilestone(m.id);
          placesRefresh.value++;
          await _reload();
          if (!themed.mounted) return;
          await _undoToast(themed, r.message, r.activityId);
      }
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  /// Reached: the calm moment, then the next milestone opens. Undo puts it back.
  Future<void> _reach(BuildContext themed, AreaGoal g, Milestone m) async {
    try {
      final r = await widget.repo.reachMilestone(m.id);
      placesRefresh.value++;
      await _reload();
      if (!themed.mounted) return;
      final undo = await showAllySheet<bool>(
        themed,
        builder: (_) => MilestoneReachedSheet(
          title: m.title,
          next: r.next,
          firstStep: r.firstStep,
          reached: g.reached + 1,
          total: g.milestones.length,
          color: themed.ac.area(widget.colorIndex),
          canUndo: r.activityId != null,
        ),
      );
      if (undo == true && r.activityId != null) {
        await widget.repo.undo(r.activityId!);
        placesRefresh.value++;
        await _reload();
        if (themed.mounted) showAllyToast(themed, '${m.title} is the current milestone again.');
        return;
      }
      // The last milestone: the goal is reached (GL5). After the moment, one question.
      if (r.next == null && themed.mounted && _mode != AreaMode.rest) {
        final rest = await showAllySheet<bool>(
          themed,
          builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${g.title}: reached', style: AllyType.h2(color: ctx.ac.ink)),
            const SizedBox(height: Sp.x1),
            Text('Keep ${_area.name} going, or let it rest for a while? Either is fine.', style: AllyType.body(color: ctx.ac.muted)),
            const SizedBox(height: Sp.x4),
            AllyButton('Keep it going', wide: true, onPressed: () => Navigator.of(ctx).pop(false)),
            const SizedBox(height: Sp.x2),
            AllyButton('Rest the area', kind: AllyButtonKind.secondary, wide: true, onPressed: () => Navigator.of(ctx).pop(true)),
          ]),
        );
        if (rest == true && themed.mounted) await _setMode(themed, AreaMode.rest);
      }
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  Future<void> _reload() async {
    try {
      final all = (await loadAreasOverview(widget.repo)).areas;
      final fresh = all.where((x) => x.id == _area.id);
      if (fresh.isNotEmpty && mounted) {
        setState(() {
          _area = fresh.first;
          _mode = fresh.first.mode;
        });
      }
    } on ApiException {
      // The page keeps what it had; the toast already said what happened.
    }
  }

  // "Try step one first?" is shown at most once a week per area.
  bool _reworkHidden = false;
  String get _reworkKey => 'rework_hidden_${widget.area.id}';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final at = DateTime.tryParse(p.getString(_reworkKey) ?? '');
      if (at != null && DateTime.now().difference(at).inDays < 7 && mounted) setState(() => _reworkHidden = true);
    }).catchError((_) {});
  }

  Future<void> _hideRework() async {
    setState(() => _reworkHidden = true);
    try {
      (await SharedPreferences.getInstance()).setString(_reworkKey, DateTime.now().toIso8601String());
    } catch (_) {}
  }

  /// One gentle line, never a block: the steps keep changing and nothing is getting done.
  Widget _reworkCard(BuildContext themed, AllyColors c, AreaStanding a) {
    final first = a.nextSteps.first;
    final minutes = (first.minutes ?? 15).clamp(5, 15);
    return AllyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('These steps have changed a few times. Try the first one as it is?', style: AllyType.body(color: c.ink)),
        const SizedBox(height: Sp.x1),
        Text('$minutes minutes is enough to learn what to change.', style: AllyType.small(color: c.faint)),
        const SizedBox(height: Sp.x3),
        Row(children: [
          Expanded(child: AllyButton('Try it', wide: true, onPressed: () => _tryFirst(themed, first, minutes))),
          const SizedBox(width: Sp.x2),
          Expanded(child: AllyButton('Not now', kind: AllyButtonKind.ghost, wide: true, onPressed: _hideRework)),
        ]),
      ]),
    );
  }

  Future<void> _tryFirst(BuildContext themed, AreaStep step, int minutes) async {
    final color = themed.ac.area(widget.colorIndex);
    final outcome = await Navigator.of(context).push<FocusOutcome>(MaterialPageRoute(
      builder: (_) => FocusSessionScreen(title: step.title, minutes: minutes, areaName: _area.name, areaColor: color, stepId: step.id, repo: widget.repo),
    ));
    if (!mounted || !themed.mounted) return;
    await _afterSession(themed, step, outcome);
  }

  /// Start a step from its row: the "doing it" screen, then what its ending means.
  Future<void> _startStep(BuildContext themed, AreaStep step) async {
    final color = themed.ac.area(widget.colorIndex);
    final outcome = await Navigator.of(context).push<FocusOutcome>(MaterialPageRoute(
      builder: (_) => FocusSessionScreen(
          title: step.title, minutes: step.minutes ?? 25, areaName: _area.name, areaColor: color, stepId: step.id, repo: widget.repo),
    ));
    if (!mounted || !themed.mounted) return;
    await _afterSession(themed, step, outcome);
  }

  /// Done ticks the step; the small version counts and leaves it; Later moves it
  /// to tomorrow; let go was saved on the screen. Each with Undo.
  Future<void> _afterSession(BuildContext themed, AreaStep step, FocusOutcome? outcome) async {
    final repo = widget.repo;
    Future<void> toast(String message, String? undoId) async {
      placesRefresh.value++;
      await _reload();
      if (!themed.mounted) return;
      showAllyToast(themed, message,
          onUndo: undoId == null
              ? null
              : () async {
                  try {
                    await repo.undo(undoId);
                    placesRefresh.value++;
                    await _reload();
                  } on ApiException catch (e) {
                    if (themed.mounted) showAllyToast(themed, e.message);
                  }
                });
    }

    try {
      switch (outcome?.end) {
        case FocusEnd.done when outcome!.smaller:
          final id = await repo.respondNow('TASK', step.id, 'MINIMUM', minutes: outcome.minutes);
          await toast('That counts. The rest of it is still here for later.', id);
        case FocusEnd.done:
          await _tick(themed, step);
          await _reload();
        case FocusEnd.later:
          final r = await repo.moveStep(step.id, 'TOMORROW');
          await toast(r.message, r.activityId);
        case FocusEnd.letGo:
          await toast('Let go of ${step.title}.', outcome!.undoId);
        case FocusEnd.stuck || FocusEnd.stopped || null:
          // A step reworded on the screen shows its new name.
          await _reload();
      }
    } on QueuedOfflineException {
      if (themed.mounted) showAllyToast(themed, "Saved offline. It'll sync when you're back online.");
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  Future<void> _planChange(BuildContext themed) async {
    final picked = await showAllySheet<(AreaMode, DateTime)>(themed, builder: (_) => PlanModeSheet(areaName: _area.name, current: _mode));
    if (picked == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.repo.updateArea(_area.id, nextTier: picked.$1.tier, nextTierOn: picked.$2);
      placesRefresh.value++;
      await _reload();
      if (themed.mounted) showAllyToast(themed, 'Planned. You can cancel it here anytime.');
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancelPlanned(BuildContext themed) async {
    final was = _area.planned;
    setState(() => _saving = true);
    try {
      await widget.repo.updateArea(_area.id, clearPlanned: true);
      placesRefresh.value++;
      await _reload();
      if (!themed.mounted) return;
      showAllyToast(
        themed,
        'Planned change cancelled.',
        onUndo: was == null
            ? null
            : () async {
                try {
                  await widget.repo.updateArea(_area.id, nextTier: was.mode.tier, nextTierOn: DateTime.parse(was.on));
                  placesRefresh.value++;
                  await _reload();
                } on ApiException catch (e) {
                  if (themed.mounted) showAllyToast(themed, e.message);
                }
              },
      );
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openRoutine(BuildContext themed, String id, Color color) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RoutinePage(habitId: id, repo: widget.repo, areaName: _area.name, color: color),
    ));
    await _reload();
  }

  Future<void> _addRoutine(BuildContext themed) async {
    final added = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => NewRoutineScreen(repo: widget.repo, areas: [(_area.id, _area.name)], areaId: _area.id),
    ));
    if (added != true || !mounted) return;
    placesRefresh.value++;
    await _reload();
    if (themed.mounted) showAllyToast(themed, 'Routine added to ${_area.name}.');
  }

  Widget _numberCard(BuildContext themed, AllyColors c, TrackedNumber n, Color color) => AllyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(n.name, style: AllyType.body(color: c.ink, w: FontWeight.w600))),
            Text('${n.percent}%', style: AllyType.num(color: c.faint)),
          ]),
          const SizedBox(height: Sp.x1),
          Text(n.line, style: AllyType.small(color: c.muted)),
          const SizedBox(height: Sp.x3),
          TrendLine(
            points: n.points,
            target: n.target,
            color: color,
            semanticLabel: '${n.name}: ${n.line}. ${n.trendWords}.',
          ),
          const SizedBox(height: Sp.x2),
          Text(n.trendWords, style: AllyType.small(color: c.faint)),
          const SizedBox(height: Sp.x2),
          Align(
            alignment: Alignment.centerLeft,
            child: AllyButton('Add a reading', kind: AllyButtonKind.secondary, icon: Icons.add_rounded, onPressed: () => _addReading(themed, n)),
          ),
        ]),
      );

  Future<void> _trackNumber(BuildContext themed) async {
    final d = await showAllySheet<NewNumberDraft>(themed, builder: (_) => TrackNumberSheet(areaName: _area.name));
    if (d == null || !mounted) return;
    try {
      final r = await widget.repo.trackNumber(_area.id, name: d.name, unit: d.unit, start: d.start, target: d.target);
      placesRefresh.value++;
      await _reload();
      if (!themed.mounted) return;
      final undoId = r.activityId;
      showAllyToast(themed, r.message, onUndo: undoId == null ? null : () => _undo(themed, undoId));
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.isNotFound ? 'Tracking numbers needs the latest server. Deploy it, then try again.' : e.message);
    }
  }

  Future<void> _addReading(BuildContext themed, TrackedNumber n) async {
    final v = await showAllySheet<double>(themed, builder: (_) => ReadingSheet(number: n));
    if (v == null || !mounted) return;
    try {
      final r = await widget.repo.logReading(n.projectId, v);
      placesRefresh.value++;
      await _reload();
      if (!themed.mounted) return;
      final undoId = r.activityId;
      showAllyToast(themed, r.message, onUndo: undoId == null ? null : () => _undo(themed, undoId));
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  /// An unsure area: plan three tastes, show where they stand, then decide.
  Widget _tastesCard(BuildContext themed, AllyColors c, AreaStanding a) {
    final t = a.tastes;
    if (t == null) {
      return AllyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Not sure yet?', style: AllyType.eyebrow(color: c.faint)),
          const SizedBox(height: Sp.x1),
          Text('Try three small tastes of ${a.name}, then decide. Clarity comes from trying.', style: AllyType.body(color: c.ink)),
          const SizedBox(height: Sp.x3),
          AllyButton('Plan three tastes', kind: AllyButtonKind.secondary, wide: true, onPressed: () => _planTastes(themed)),
        ]),
      );
    }
    if (!t.decide) {
      return AllyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Taste ${(t.done + 1).clamp(1, t.total)} of ${t.total}', style: AllyType.eyebrow(color: c.faint)),
          const SizedBox(height: Sp.x1),
          Text('Not sure yet is fine. Each taste comes up in your free time; then you decide.', style: AllyType.body(color: c.ink)),
        ]),
      );
    }
    return AllyCard(
      strong: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${t.done == 1 ? 'One taste' : '${t.done} tastes'} done', style: AllyType.eyebrow(color: c.faint)),
        const SizedBox(height: Sp.x1),
        Text('What now for ${a.name}?', style: AllyType.h2(color: c.ink)),
        const SizedBox(height: Sp.x4),
        AllyButton('Keep going: make it concrete', wide: true, onPressed: _saving ? null : () => _decide(themed, 'KEEP')),
        const SizedBox(height: Sp.x2),
        AllyButton('Try another direction', kind: AllyButtonKind.secondary, wide: true, onPressed: _saving ? null : () => _decide(themed, 'CHANGE')),
        AllyButton('Drop it for now', kind: AllyButtonKind.ghost, wide: true, onPressed: _saving ? null : () => _decide(themed, 'DROP')),
      ]),
    );
  }

  Future<void> _planTastes(BuildContext themed) async {
    final picked = await showAllySheet<List<TasteDraft>>(
      themed,
      builder: (_) => TastesSheet(areaId: _area.id, areaName: _area.name, repo: widget.repo),
    );
    if (picked == null || !mounted || !themed.mounted) return;
    try {
      final r = await widget.repo.startTastes(_area.id, picked);
      placesRefresh.value++;
      await _reload();
      if (!themed.mounted) return;
      final undoId = r.activityId;
      showAllyToast(themed, r.message, onUndo: undoId == null ? null : () => _undo(themed, undoId));
    } on ApiException catch (e) {
      if (themed.mounted) {
        showAllyToast(themed, e.isNotFound ? 'Tastes need the latest server. Deploy it, then try again.' : e.message);
      }
    }
  }

  /// KEEP and CHANGE go straight on to the next thing; DROP rests the area, with Undo.
  Future<void> _decide(BuildContext themed, String decision) async {
    setState(() => _saving = true);
    try {
      final r = await widget.repo.decideTastes(_area.id, decision);
      placesRefresh.value++;
      await _reload();
      if (!mounted || !themed.mounted) return;
      setState(() => _saving = false);
      final undoId = r.activityId;
      showAllyToast(themed, r.message, onUndo: undoId == null ? null : () => _undo(themed, undoId));
      if (decision == 'KEEP') await _concrete(themed);
      if (decision == 'CHANGE' && themed.mounted) await _planTastes(themed);
    } on ApiException catch (e) {
      if (mounted) setState(() => _saving = false);
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  /// "Make a goal concrete": three answers → draft plan → start step one now, or later.
  Future<void> _concrete(BuildContext themed) async {
    final repo = widget.repo;
    final kept = await Navigator.of(context).push<KeptPlan>(MaterialPageRoute(
      builder: (_) => ConcreteGoalScreen(areaId: _area.id, areaName: _area.name, repo: repo),
    ));
    if (kept == null || !mounted) return;
    placesRefresh.value++;
    await _reload();
    if (!mounted || !themed.mounted) return;
    final stepId = kept.stepId;
    if (!kept.startNow || stepId == null) {
      final undoId = kept.activityId;
      showAllyToast(themed, 'Saved to ${_area.name} as draft 1.', onUndo: undoId == null ? null : () => _undo(themed, undoId));
      return;
    }
    final title = kept.stepTitle ?? kept.goalTitle;
    final color = themed.ac.area(widget.colorIndex);
    final outcome = await Navigator.of(context).push<FocusOutcome>(MaterialPageRoute(
      builder: (_) => FocusSessionScreen(title: title, minutes: kept.stepMinutes, areaName: _area.name, areaColor: color),
    ));
    if (!mounted || !themed.mounted || outcome?.end != FocusEnd.done) return;
    try {
      final id = await repo.respondNow('TASK', stepId, 'DONE');
      placesRefresh.value++;
      await _reload();
      if (!mounted) return;
      final choice = await Navigator.of(context).push<DoneChoice>(MaterialPageRoute(
        builder: (_) => CompletionScreen(title: title, minutes: outcome!.minutes, canUndo: id != null, keepWin: () => widget.repo.keepWin(title, topic: _area.name)),
      ));
      if (choice == DoneChoice.undo && id != null && themed.mounted) await _undo(themed, id);
    } on QueuedOfflineException {
      if (themed.mounted) showAllyToast(themed, "Saved offline. It'll sync when you're back online.");
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  Future<void> _undo(BuildContext themed, String id) async {
    try {
      await widget.repo.undo(id);
      placesRefresh.value++;
      await _reload();
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  /// The milestone new steps go under: the current one of the first goal that has milestones.
  Milestone? get _currentMilestone => _area.goalDetails.map((g) => g.current).whereType<Milestone>().firstOrNull;

  /// Add (step null) or change a step: one sheet, then one call, with Undo.
  /// A new step goes under the current milestone when there is one.
  Future<void> _openStep(BuildContext themed, AreaStep? step, {Milestone? under}) async {
    final milestone = step == null ? (under ?? _currentMilestone) : null;
    final answer = await showAllySheet<StepAnswer>(themed, builder: (_) => StepSheet(step: step, areaName: milestone?.title ?? _area.name));
    if (answer == null || !mounted) return;
    final repo = widget.repo;
    try {
      final r = switch (answer) {
        // "When" is sent only if it was set or changed, so an older server is never asked about it.
        StepSave(:final title, :final minutes, :final energy, :final smaller, when: final at) => step == null
            ? await repo.addStep(_area.id, title,
                minutes: minutes, energy: energy, smaller: smaller, when: at.isAnytime ? null : at.toJson(), goalId: milestone?.id)
            : await repo.editStep(step.id,
                title: title,
                minutes: minutes,
                clearMinutes: minutes == null && step.minutes != null,
                energy: energy,
                smaller: smaller,
                when: at == StepWhen.of(step) ? null : at.toJson()),
        StepLetGo() => await repo.letGoStep(step!.id),
      };
      placesRefresh.value++;
      await _reload();
      if (!themed.mounted) return;
      final undoId = r.activityId;
      showAllyToast(
        themed,
        r.message,
        onUndo: undoId == null
            ? null
            : () async {
                try {
                  await repo.undo(undoId);
                  placesRefresh.value++;
                  await _reload();
                } on ApiException catch (e) {
                  if (themed.mounted) showAllyToast(themed, e.message);
                }
              },
      );
    } on ApiException catch (e) {
      if (!themed.mounted) return;
      // A server from before steps existed answers 404 for all of them.
      showAllyToast(themed, e.isNotFound && step == null ? 'Adding steps needs the latest server. Deploy it, then try again.' : e.message);
    }
  }

  /// "Milestones, 2 of 6": a bar of segments and the one being worked on.
  Widget _milestoneBar(AllyColors c, AreaGoal g, String status, Color color) {
    final current = g.current;
    final at = current == null ? g.milestones.length : g.milestones.indexWhere((m) => m.id == current.id) + 1;
    final part = current == null || current.stepsTotal == 0 ? 0.0 : current.stepsDone / current.stepsTotal;
    return AllyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Milestones', style: AllyType.h3(color: c.ink))),
          Text('$at of ${g.milestones.length}', style: AllyType.num(color: c.faint)),
        ]),
        const SizedBox(height: Sp.x3),
        ExcludeSemantics(
          child: Row(children: [
            for (var i = 0; i < g.milestones.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: i < at - 1 || current == null ? 1 : (i == at - 1 ? part : 0),
                    minHeight: 8,
                    color: color,
                    backgroundColor: c.raised,
                  ),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: Sp.x3),
        if (current != null) Text('Now: ${current.title}', style: AllyType.body(color: c.ink, w: FontWeight.w600)),
        Text(status, style: AllyType.small(color: c.muted)),
      ]),
    );
  }

  Widget _section(AllyColors c, String title, List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AllyType.eyebrow(color: c.faint)),
          const SizedBox(height: Sp.x3),
          ...children,
        ],
      );

  Widget _round(AllyColors c, IconData icon, String label, VoidCallback? onTap) => Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Pressable(
          onTap: onTap,
          scale: 0.92,
          semanticLabel: label,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Rad.chip), border: Border.all(color: c.line)),
            child: Icon(icon, color: c.ink, size: 22),
          ),
        ),
      );

  Widget _stepRow(BuildContext themed, AllyColors c, AreaStep s) => Row(children: [
        Expanded(
          child: Pressable(
            scale: 0.985,
            onTap: s.done ? null : () => _openStep(themed, s),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Sp.x2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  s.title,
                  style: AllyType.body(color: s.done ? c.faint : c.ink, w: FontWeight.w500)
                      .copyWith(decoration: s.done ? TextDecoration.lineThrough : null),
                ),
                if (s.when != null || s.energy == 'HIGH' || s.energy == 'LOW' || (s.smaller != null && s.smaller!.isNotEmpty))
                  Text(
                    [
                      if (s.when != null) s.when!,
                      if (s.energy == 'HIGH') 'Demanding',
                      if (s.energy == 'LOW') 'Light',
                      if (s.smaller != null && s.smaller!.isNotEmpty) 'Smaller: ${s.smaller}',
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AllyType.small(color: c.faint),
                  ),
              ]),
            ),
          ),
        ),
        if (s.minutes != null && s.minutes! > 0) Text(duration(s.minutes!), style: AllyType.num(color: c.faint)),
        if (!s.done) ...[
          IconButton(
            onPressed: () => _startStep(themed, s),
            tooltip: 'Start: ${s.title}',
            padding: EdgeInsets.zero,
            constraints: _iconBox,
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            icon: Icon(Icons.play_arrow_rounded, size: 22, color: c.ink),
          ),
          _editIcon(c, 'Edit step: ${s.title}', () => _openStep(themed, s)),
        ],
        AllyCheck(done: s.done, semanticLabel: s.title, onTap: s.done ? null : () => _tick(themed, s)),
      ]);
}
