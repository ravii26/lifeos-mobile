import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/api/api_exception.dart';
import '../../core/di/service_locator.dart';
import '../../core/links/open_link.dart';
import '../../data/models/task.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../areas/rename_sheet.dart';
import '../places/now_cubit.dart' show placesRefresh;
import '../session/focus_session_screen.dart';
import '../shell/life_cubit.dart';
import '../you/you_page.dart';

/// One to-do on its own page (found in Search with no area to open it in):
/// start it, mark it done, rename it or let it go.
class TaskDetailScreen extends StatelessWidget {
  final String taskId;

  /// For tests.
  final LifeRepository? repo;
  const TaskDetailScreen({super.key, required this.taskId, this.repo});

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  // The description without its link; the link gets its own button.
  static String _note(Task t) {
    final url = t.sourceUrl;
    final text = t.description ?? '';
    return (url == null ? text : text.replaceAll(url, '')).trim();
  }

  Future<void> _start(BuildContext context, LifeCubit life, Task task) async {
    final outcome = await Navigator.of(context).push<FocusOutcome>(MaterialPageRoute(
      builder: (_) => FocusSessionScreen(
          title: task.title, minutes: task.targetMinutes > 0 ? task.targetMinutes : 25, stepId: task.id, repo: repo ?? getIt<LifeRepository>()),
    ));
    if (outcome?.end != FocusEnd.done || outcome!.smaller || !context.mounted) return;
    await _done(context, life, task);
  }

  Future<void> _done(BuildContext context, LifeCubit life, Task task) async {
    await life.completeTask(task.id);
    placesRefresh.value++;
    if (context.mounted) Navigator.of(context).pop();
  }

  Future<void> _edit(BuildContext context, LifeCubit life, Task task) async {
    final answer = await showAllySheet<EditAnswer>(context,
        builder: (_) => RenameSheet(
            heading: 'Edit to-do',
            name: task.title,
            letGoLabel: 'Let this go',
            letGoNote: 'It is kept, not deleted, and you can undo.'));
    if (answer == null || !context.mounted) return;
    final r = repo ?? getIt<LifeRepository>();
    try {
      final result = switch (answer) {
        EditRename(:final name) => await r.editStep(task.id, title: name),
        EditLetGo() => await r.letGoStep(task.id),
      };
      placesRefresh.value++;
      await life.load();
      if (!context.mounted) return;
      final undo = result.activityId;
      showAllyToast(context, result.message,
          onUndo: undo == null
              ? null
              : () async {
                  try {
                    await r.undo(undo);
                    placesRefresh.value++;
                    await life.load();
                  } on ApiException catch (_) {}
                });
      if (answer is EditLetGo) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (context.mounted) showAllyToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<LifeCubit, LifeState>(builder: (context, s) {
        final task = s.tasks.where((t) => t.id == taskId).firstOrNull;
        if (task == null) {
          return YouPage(title: 'To-do', children: (themed, c) => [Text("Couldn't find this.", style: AllyType.body(color: c.muted))]);
        }
        final life = context.read<LifeCubit>();
        final due = task.dueDate;
        final facts = [
          if (due != null) 'By ${due.day} ${_months[due.month - 1]}',
          ?s.areaById(task.areaId)?.name,
          ?s.goalById(task.goalId)?.title,
          ?s.projectById(task.projectId)?.title,
          if (task.isDone) 'Done',
        ];
        return YouPage(
          title: task.title,
          sub: facts.isEmpty ? null : facts.join(' · '),
          children: (themed, c) => [
            if (_note(task).isNotEmpty) AllyCard(child: Text(_note(task), style: AllyType.body(color: c.muted))),
            if (task.sourceUrl != null)
              AllyButton('Open what it came from',
                  kind: AllyButtonKind.secondary, wide: true, onPressed: () => openLink(themed, task.sourceUrl!)),
            if (!task.isDone) ...[
              AllyButton('Start', icon: Icons.play_arrow_rounded, wide: true, onPressed: () => _start(themed, life, task)),
              AllyButton('Done', kind: AllyButtonKind.secondary, wide: true, onPressed: () => _done(themed, life, task)),
              AllyButton('Edit', kind: AllyButtonKind.ghost, wide: true, onPressed: () => _edit(themed, life, task)),
            ] else
              AllyButton('Not done yet', kind: AllyButtonKind.secondary, wide: true, onPressed: () => _done(themed, life, task)),
          ],
        );
      });
}
