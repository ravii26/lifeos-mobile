import 'package:dio/dio.dart';

import '../../core/api/api_client.dart';
import '../../core/widget/active_focus_store.dart';
import '../../core/widget/widget_sync_service.dart';
import '../models/area.dart';
import '../models/behavior_log.dart';
import '../models/calendar_block.dart';
import '../models/capture.dart';
import '../models/chat.dart';
import '../models/decision.dart';
import '../models/document.dart';
import '../models/goal.dart';
import '../models/know.dart';
import '../models/graph_data.dart';
import '../models/habit.dart';
import '../models/identity.dart';
import '../models/json.dart';
import '../models/note.dart';
import '../models/notebook.dart';
import '../models/onboarding.dart';
import '../models/season.dart';
import '../models/dump_result.dart';
import '../models/sleep_plan.dart';
import '../models/fitness_plan.dart';
import '../models/project.dart';
import '../models/resource.dart';
import '../models/topic.dart';
import '../models/review.dart';
import '../models/task.dart';
import '../models/tonight.dart';
import '../models/user_settings.dart';
import '../models/vault_item.dart';

/// Aggregates the domain endpoints the mobile screens use.
/// Kept as one repository for now; can be split per-feature later.
/// Sentinel for "argument omitted" so callers can distinguish leave-unchanged
/// from explicitly clearing a nullable field (null).
const Object _unset = Object();

class LifeRepository {
  final ApiClient _api;
  final ActiveFocusStore _focusStore;
  LifeRepository(this._api, [ActiveFocusStore? focusStore])
      : _focusStore = focusStore ?? ActiveFocusStore();

  // ---- Seasons (build plan Phase 1) ----

  /// The current chapter, where every area sits, and the week's load.
  Future<SeasonData> season() async => SeasonData.fromJson((await _api.get('/season')) as Json);

  /// Starts a season: up to 2 in focus, up to 3 kept going, the rest parked
  /// (with an optional return date) or in the background. Returns the Undo id.
  Future<({SeasonData data, String? activityId})> startSeason({
    String? name,
    DateTime? endsAt,
    String? endEvent,
    required List<String> focusIds,
    List<String> keepGoingIds = const [],
    List<({String areaId, DateTime? until})> parked = const [],
    bool sameSeason = false,
  }) async {
    final data = (await _api.post('/season', body: {
      if (sameSeason) 'sameSeason': true,
      'name': ?name,
      if (endsAt != null) 'endsAt': endsAt.toIso8601String(),
      'endEvent': ?endEvent,
      'focusIds': focusIds,
      'keepGoingIds': keepGoingIds,
      'parked': [
        for (final p in parked) {'areaId': p.areaId, if (p.until != null) 'until': p.until!.toIso8601String()},
      ],
    })) as Json;
    return (data: SeasonData.fromJson(data), activityId: asStringOrNull(data['activityId']));
  }

  /// The season-end review: totals, parked areas offered back, the next season pre-filled.
  Future<SeasonReview> seasonReview() async => SeasonReview.fromJson((await _api.get('/season/review')) as Json);

  /// "Carry it on": [weeks] more on the same season. Returns the Undo id.
  Future<({SeasonData data, String? activityId})> extendSeason(int weeks) async {
    final data = (await _api.post('/season/extend', body: {'weeks': weeks})) as Json;
    return (data: SeasonData.fromJson(data), activityId: asStringOrNull(data['activityId']));
  }

  // ---- Sleep plan (Phase 1, decisions log #13) ----

  Future<SleepPlan?> sleepPlan() async => SleepPlan.fromJson(((await _api.get('/sleep')) as Json)['plan']);

  /// Starts the plan; week 1's wake and bedtime go into the day at once.
  /// [note] is the once-only "most adults need 7 hours" line when under 7.
  Future<({SleepPlan? plan, String? note, String? activityId})> startSleepPlan({
    required String nowWake,
    required String targetWake,
    required int hours,
  }) async {
    final d = (await _api.post('/sleep', body: {'nowWake': nowWake, 'targetWake': targetWake, 'hours': hours})) as Json;
    return (plan: SleepPlan.fromJson(d['plan']), note: asStringOrNull(d['note']), activityId: asStringOrNull(d['activityId']));
  }

  /// "How many days did you wake on time?" Moves on at 5 of 7.
  Future<({SleepPlan? plan, String message, bool moved, String? activityId})> sleepCheckin(int daysOnTime) async {
    final d = (await _api.post('/sleep/checkin', body: {'daysOnTime': daysOnTime})) as Json;
    return (plan: SleepPlan.fromJson(d['plan']), message: asString(d['message']), moved: asBool(d['moved']), activityId: asStringOrNull(d['activityId']));
  }

  // ---- Weekly plans Ally runs (Phase 1, decisions log #1) ----

  /// The running fitness plan, or null.
  Future<RunningPlan?> fitnessPlanRunning() async => RunningPlan.fromJson(((await _api.get('/weekplan')) as Json)['fitness']);

  /// The plan these answers make; nothing is saved.
  Future<FitnessPlan> previewFitnessPlan(FitnessAnswers a) async =>
      FitnessPlan.fromJson((await _api.post('/weekplan/fitness/preview', body: a.toJson())) as Json);

  /// Saves it as a goal, two habits and a rules note. Returns the Undo id.
  Future<String?> startFitnessPlan(FitnessAnswers a) async =>
      asStringOrNull(((await _api.post('/weekplan/fitness', body: a.toJson())) as Json)['activityId']);

  /// The Sunday check-in preview (null = no fitness plan). Nothing changes.
  Future<CheckinPreview?> checkinPreview() async => CheckinPreview.fromJson(((await _api.get('/weekplan/checkin')) as Json)['fitness']);

  /// Applies next week and logs the weigh-in. Returns the Undo id and the weight line.
  Future<({CheckinPreview? result, String? weightLine, String? activityId})> applyCheckin({double? weightKg}) async {
    final d = (await _api.post('/weekplan/checkin', body: {'weightKg': ?weightKg})) as Json;
    return (result: CheckinPreview.fromJson(d['fitness']), weightLine: asStringOrNull(d['weightLine']), activityId: asStringOrNull(d['activityId']));
  }

  // ---- Areas ----
  Future<List<Area>> areas() async {
    final data = await _api.get('/areas');
    return (data as List).map((e) => Area.fromJson(e as Json)).toList();
  }

  Future<Area> createArea({
    required String name,
    String type = 'PRIMARY',
    required String color,
    String icon = 'target',
    String? tier, // MAIN | SECONDARY | MAINTAIN | LATER
  }) async {
    final data = await _api.post('/areas', body: {
      'name': name,
      'type': type,
      if (tier != null) 'tier': tier,
      'color': color,
      'icon': icon,
    });
    return Area.fromJson(data as Json);
  }

  Future<Area> updateArea(
    String id, {
    String? name,
    String? type,
    String? color,
    String? icon,
    bool? isActive,
    String? tier, // MAIN | SECONDARY | MAINTAIN | LATER
    int? weeklyMinutes,
    bool clearWeeklyMinutes = false,
    // A mode change planned for a day: both, or [clearPlanned] to cancel it.
    String? nextTier,
    DateTime? nextTierOn,
    bool clearPlanned = false,
  }) async {
    final data = await _api.patch('/areas/$id', body: {
      if (tier != null) 'tier': tier,
      if (clearPlanned) ...{'nextTier': null, 'nextTierOn': null},
      if (!clearPlanned && nextTier != null && nextTierOn != null) ...{
        'nextTier': nextTier,
        // The day itself, as a date: the server applies it from that day on.
        'nextTierOn': '${nextTierOn.year.toString().padLeft(4, '0')}-${nextTierOn.month.toString().padLeft(2, '0')}-${nextTierOn.day.toString().padLeft(2, '0')}',
      },
      if (clearWeeklyMinutes) 'weeklyMinutes': null else if (weeklyMinutes != null) 'weeklyMinutes': weeklyMinutes,
      if (name != null) 'name': name,
      if (type != null) 'type': type,
      if (color != null) 'color': color,
      if (icon != null) 'icon': icon,
      if (isActive != null) 'isActive': isActive,
    });
    return Area.fromJson(data as Json);
  }

  Future<void> deleteArea(String id) => _api.delete('/areas/$id');

  /// Where every area stands this week (mode, time against plan, next steps).
  /// A server that predates this answers 404; see `loadAreasOverview`.
  Future<Json> areasOverview() async => (await _api.get('/areas/overview')) as Json;

  // ---- Steps (tasks seen from an area page; every change can be undone) ----

  static ({String message, String? activityId}) _receipt(Object? data) {
    final j = data is Json ? data : const <String, dynamic>{};
    return (message: asString(j['message'], 'Saved.'), activityId: asStringOrNull(j['activityId']));
  }

  /// [energy] LOW | NORMAL | HIGH. [when] is {dueKind, dueKey, windowFrom, windowTo};
  /// left out, the server reads it from the words ("call the bank tomorrow").
  /// [goalId] puts the step under a goal or milestone of this area.
  Future<({String message, String? activityId})> addStep(String areaId, String title,
          {int? minutes, String? energy, String? smaller, Map<String, dynamic>? when, String? goalId}) async =>
      _receipt(await _api.post('/steps', body: {
        'areaId': areaId,
        'goalId': ?goalId,
        'title': title,
        if (when != null) 'when': when,
        if (minutes != null) 'sizeMinutes': minutes,
        if (energy != null) 'energy': energy,
        if (smaller != null && smaller.trim().isNotEmpty) 'minimumVersion': smaller.trim(),
      }));

  /// Sends only what is given; an empty [smaller] clears it, [clearMinutes] clears the length.
  /// [when] replaces when it happens (all nulls = anytime); leave it out to keep it.
  Future<({String message, String? activityId})> editStep(String id,
          {String? title, int? minutes, bool clearMinutes = false, String? energy, String? smaller, Map<String, dynamic>? when}) async =>
      _receipt(await _api.patch('/steps/$id', body: {
        if (title != null) 'title': title,
        if (when != null) 'when': when,
        if (clearMinutes) 'sizeMinutes': null else if (minutes != null) 'sizeMinutes': minutes,
        if (energy != null) 'energy': energy,
        if (smaller != null) 'minimumVersion': smaller.trim().isEmpty ? null : smaller.trim(),
      }));

  /// For the "doing it" screen: {title, minutes, smaller, begin, done, byCode,
  /// from: {goal, why, area}}. Works without AI.
  Future<Json> stepBrief(String id) async => (await _api.get('/steps/$id/brief')) as Json;

  /// A clearer wording for a step that isn't clear; null when there is none. Nothing is saved.
  Future<String?> clearerStep(String id) async {
    final data = await _api.get('/steps/$id/clearer');
    return data is Json ? asStringOrNull(data['title']) : null;
  }

  /// [when] TOMORROW | WEEKEND | NEXT_WEEK. Not suggested before then.
  Future<({String message, String? activityId})> moveStep(String id, String when) async =>
      _receipt(await _api.post('/steps/$id/move', body: {'when': when}));

  /// Archived, not destroyed; Undo brings it back.
  Future<({String message, String? activityId})> letGoStep(String id) async => _receipt(await _api.post('/steps/$id/let-go'));

  /// To-dos with no area yet, each with the area its words suggest (or null).
  Future<List<Json>> toSort() async => ((await _api.get('/steps/to-sort')) as List).whereType<Json>().toList();

  /// Puts a to-do in an area. Undo takes it back to "to sort".
  Future<({String message, String? activityId})> sortStep(String id, String areaId) async =>
      _receipt(await _api.post('/steps/$id/sort', body: {'areaId': areaId}));

  // ---- Three small tastes, for an area someone is unsure about ----

  /// Three tastes to start from (nothing saved). [byCode] when no AI answered.
  Future<({List<({String title, int minutes})> tastes, bool byCode})> suggestTastes(String areaId, {String? note}) async {
    final j = (await _api.post('/tastes/$areaId/suggest', body: {'note': ?note})) as Json;
    return (
      tastes: ((j['tastes'] as List?) ?? const [])
          .whereType<Json>()
          .map((t) => (title: asString(t['title']), minutes: asInt(t['minutes'], 30)))
          .toList(),
      byCode: asBool(j['byCode']),
    );
  }

  Future<({String message, String? activityId})> startTastes(String areaId, List<({String title, int minutes})> tastes) async =>
      _receipt(await _api.post('/tastes/$areaId', body: {
        'tastes': [for (final t in tastes) {'title': t.title, 'minutes': t.minutes}],
      }));

  /// The Week tab: days by area, routines as dots, time per area, a monthly look back.
  /// A server that predates it answers 404.
  Future<Json> week() async => (await _api.get('/week')) as Json;

  // ---- Tracked numbers (one per goal: weight, savings, applications sent) ----

  Future<({String message, String? activityId})> trackNumber(String areaId,
          {required String name, String unit = '', required double start, required double target}) async =>
      _receipt(await _api.post('/numbers', body: {'areaId': areaId, 'name': name, 'unit': unit, 'start': start, 'target': target}));

  /// A reading for a tracked number. Undo removes it.
  Future<({String message, String? activityId})> logReading(String projectId, double value) async {
    final j = (await _api.post('/progress/log', body: {'projectId': projectId, 'value': value})) as Json;
    return (message: asString(j['what'], 'Saved.'), activityId: asStringOrNull(j['activityId']));
  }

  /// [decision] KEEP | CHANGE | DROP.
  Future<({String message, String? activityId})> decideTastes(String areaId, String decision) async =>
      _receipt(await _api.post('/tastes/$areaId/decide', body: {'decision': decision}));

  // ---- Tasks ----
  Future<List<Task>> tasks({String? areaId, String? status}) async {
    final data =
        await _api.get('/tasks', query: {'areaId': areaId, 'status': status});
    return (data as List).map((e) => Task.fromJson(e as Json)).toList();
  }

  Future<Task> createTask({
    required String title,
    String? areaId,
    String? goalId,
    String? projectId,
    String priority = 'MEDIUM',
    DateTime? dueDate,
    String? minimumVersion,
  }) async {
    final data = await _api.post('/tasks', body: {
      'title': title,
      if (minimumVersion != null && minimumVersion.isNotEmpty)
        'minimumVersion': minimumVersion,
      if (areaId != null) 'areaId': areaId,
      if (goalId != null) 'goalId': goalId,
      if (projectId != null) 'projectId': projectId,
      'priority': priority,
      if (dueDate != null) 'dueDate': dueDate.toIso8601String(),
    });
    return Task.fromJson(data as Json);
  }

  Future<Task> updateTask(
    String id, {
    String? title,
    String? priority,
    String? status,
    Object? areaId = _unset, // pass null to clear, omit to leave unchanged
    Object? goalId = _unset,
    Object? projectId = _unset,
    Object? dueDate = _unset,
  }) async {
    final data = await _api.patch('/tasks/$id', body: {
      if (title != null) 'title': title,
      if (priority != null) 'priority': priority,
      if (status != null) 'status': status,
      if (!identical(areaId, _unset)) 'areaId': areaId,
      if (!identical(goalId, _unset)) 'goalId': goalId,
      if (!identical(projectId, _unset)) 'projectId': projectId,
      if (!identical(dueDate, _unset))
        'dueDate': dueDate == null ? null : (dueDate as DateTime).toIso8601String(),
    });
    return Task.fromJson(data as Json);
  }

  Future<Task> completeTask(String id) async {
    final data = await _api.patch('/tasks/$id/complete', queueOffline: true);
    return Task.fromJson(data as Json);
  }

  Future<void> deleteTask(String id) => _api.delete('/tasks/$id');

  // ---- Habits ----
  Future<List<Habit>> habits({bool? activeOnly}) async {
    final data = await _api
        .get('/habits', query: {'isActive': activeOnly == true ? true : null});
    return (data as List).map((e) => Habit.fromJson(e as Json)).toList();
  }

  /// [date] backfills a specific past day (upsert on habitId+date server-side);
  /// omit it to log today.
  Future<void> logHabit(String id,
      {bool completed = true, int? count, int? minutes, DateTime? date}) {
    return _api.post('/habits/$id/log', queueOffline: true, body: {
      'completed': completed,
      if (count != null) 'count': count,
      if (minutes != null) 'minutes': minutes,
      if (date != null) 'date': date.toIso8601String(),
    });
  }

  Future<Habit> createHabit({
    required String title,
    required String areaId,
    String habitType = 'BOOLEAN',
    int? targetCount,
    int? targetMinutes,
    String frequency = 'DAILY',
    String? reminderTime,
    String? description,
    String? minimumVersion,
    List<String>? specificDays,
    int? weeklyTarget,
    String? timeBlock,
  }) async {
    final data = await _api.post('/habits', body: {
      if (minimumVersion != null && minimumVersion.isNotEmpty) 'minimumVersion': minimumVersion,
      if (specificDays != null && specificDays.isNotEmpty) 'specificDays': specificDays,
      'weeklyTarget': ?weeklyTarget,
      'timeBlock': ?timeBlock,
      'title': title,
      'areaId': areaId,
      'habitType': habitType,
      if (targetCount != null) 'targetCount': targetCount,
      if (targetMinutes != null) 'targetMinutes': targetMinutes,
      'frequency': frequency,
      if (reminderTime != null && reminderTime.isNotEmpty)
        'reminderTime': reminderTime,
      if (description != null && description.isNotEmpty)
        'description': description,
    });
    return Habit.fromJson(data as Json);
  }

  Future<Habit> updateHabit(
    String id, {
    String? title,
    String? areaId,
    String? habitType,
    int? targetCount,
    int? targetMinutes,
    String? frequency,
    String? reminderTime,
    bool? isActive,
    // An empty string clears the text fields; [anytime] clears the time of day.
    String? minimumVersion,
    List<String>? specificDays,
    int? weeklyTarget,
    String? timeBlock,
    bool anytime = false,
  }) async {
    final data = await _api.patch('/habits/$id', body: {
      if (minimumVersion != null) 'minimumVersion': minimumVersion.trim().isEmpty ? null : minimumVersion.trim(),
      'specificDays': ?specificDays,
      'weeklyTarget': ?weeklyTarget,
      if (anytime) 'timeBlock': null else 'timeBlock': ?timeBlock,
      if (title != null) 'title': title,
      if (areaId != null) 'areaId': areaId,
      if (habitType != null) 'habitType': habitType,
      if (targetCount != null) 'targetCount': targetCount,
      if (targetMinutes != null) 'targetMinutes': targetMinutes,
      if (frequency != null) 'frequency': frequency,
      // reminderTime is nullable on the backend: '' clears it.
      if (reminderTime != null)
        'reminderTime': reminderTime.isEmpty ? null : reminderTime,
      if (isActive != null) 'isActive': isActive,
    });
    return Habit.fromJson(data as Json);
  }

  Future<void> deleteHabit(String id) => _api.delete('/habits/$id');

  // ---- Goals ----
  Future<List<Goal>> goals(
      {String? areaId, String? status, bool withConfidence = true}) async {
    final data = await _api.get('/goals', query: {
      'areaId': areaId,
      'status': status,
      'withConfidence': withConfidence ? 'true' : null,
    });
    return (data as List).map((e) => Goal.fromJson(e as Json)).toList();
  }

  Future<Goal> createGoal({
    required String title,
    required String areaId,
    String? description,
    String priority = 'MEDIUM',
    DateTime? deadline,
  }) async {
    final data = await _api.post('/goals', body: {
      'title': title,
      'areaId': areaId,
      if (description != null && description.isNotEmpty)
        'description': description,
      'priority': priority,
      if (deadline != null) 'deadline': deadline.toIso8601String(),
    });
    return Goal.fromJson(data as Json);
  }

  Future<Goal> updateGoal(
    String id, {
    String? title,
    String? description,
    String? areaId,
    String? priority,
    String? status,
    DateTime? deadline,
  }) async {
    final data = await _api.patch('/goals/$id', body: {
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (areaId != null) 'areaId': areaId,
      if (priority != null) 'priority': priority,
      if (status != null) 'status': status,
      if (deadline != null) 'deadline': deadline.toIso8601String(),
    });
    return Goal.fromJson(data as Json);
  }

  Future<void> deleteGoal(String id) => _api.delete('/goals/$id');

  /// Promote a goal into an active focus slot. When all slots are full the
  /// backend requires [parkGoalId] naming which active goal to park in its place.
  Future<void> activateGoal(String id, {String? parkGoalId}) =>
      _api.post('/goals/$id/activate',
          body: {if (parkGoalId != null) 'parkGoalId': parkGoalId});

  Future<void> parkGoal(String id) => _api.post('/goals/$id/park');

  // ---- Projects ----
  Future<List<Project>> projects(
      {String? areaId, String? goalId, String? status}) async {
    final data = await _api.get('/projects',
        query: {'areaId': areaId, 'goalId': goalId, 'status': status});
    return (data as List).map((e) => Project.fromJson(e as Json)).toList();
  }

  Future<Project> createProject({
    required String title,
    required String areaId,
    String? description,
    String? goalId,
    DateTime? deadline,
  }) async {
    final data = await _api.post('/projects', body: {
      'title': title,
      'areaId': areaId,
      if (description != null && description.isNotEmpty)
        'description': description,
      if (goalId != null) 'goalId': goalId,
      if (deadline != null) 'deadline': deadline.toIso8601String(),
    });
    return Project.fromJson(data as Json);
  }

  Future<Project> updateProject(
    String id, {
    String? title,
    String? description,
    String? areaId,
    String? goalId,
    String? status,
    DateTime? deadline,
  }) async {
    final data = await _api.patch('/projects/$id', body: {
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (areaId != null) 'areaId': areaId,
      if (goalId != null) 'goalId': goalId,
      if (status != null) 'status': status,
      if (deadline != null) 'deadline': deadline.toIso8601String(),
    });
    return Project.fromJson(data as Json);
  }

  Future<void> deleteProject(String id) => _api.delete('/projects/$id');

  // ---- Topics ----
  Future<List<Topic>> topics({String? areaId}) async {
    final data = await _api.get('/topics', query: {'areaId': areaId});
    return (data as List).map((e) => Topic.fromJson(e as Json)).toList();
  }

  Future<Topic> createTopic({
    required String title,
    required String areaId,
    String? description,
    String masteryLevel = 'BEGINNER',
  }) async {
    final data = await _api.post('/topics', body: {
      'title': title,
      'areaId': areaId,
      if (description != null && description.isNotEmpty)
        'description': description,
      'masteryLevel': masteryLevel,
    });
    return Topic.fromJson(data as Json);
  }

  Future<Topic> updateTopic(
    String id, {
    String? title,
    String? description,
    String? areaId,
    String? masteryLevel,
  }) async {
    final data = await _api.patch('/topics/$id', body: {
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (areaId != null) 'areaId': areaId,
      if (masteryLevel != null) 'masteryLevel': masteryLevel,
    });
    return Topic.fromJson(data as Json);
  }

  Future<void> deleteTopic(String id) => _api.delete('/topics/$id');

  // ---- Notebooks ----
  Future<List<Notebook>> notebooks({String? topicId}) async {
    final data = await _api.get('/notebooks', query: {'topicId': topicId});
    return (data as List).map((e) => Notebook.fromJson(e as Json)).toList();
  }

  Future<Notebook> createNotebook({
    required String title,
    required String topicId,
    String? description,
    List<String>? tags,
  }) async {
    final data = await _api.post('/notebooks', body: {
      'title': title,
      'topicId': topicId,
      if (description != null && description.isNotEmpty)
        'description': description,
      if (tags != null && tags.isNotEmpty) 'tags': tags,
    });
    return Notebook.fromJson(data as Json);
  }

  Future<Notebook> updateNotebook(
    String id, {
    String? title,
    String? description,
    List<String>? tags,
  }) async {
    final data = await _api.patch('/notebooks/$id', body: {
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (tags != null) 'tags': tags,
    });
    return Notebook.fromJson(data as Json);
  }

  Future<void> deleteNotebook(String id) => _api.delete('/notebooks/$id');

  // ---- Notes ----
  Future<List<Note>> notes(
      {String? topicId, String? notebookId, String? noteType}) async {
    final data = await _api.get('/notes', query: {
      'topicId': topicId,
      'notebookId': notebookId,
      'noteType': noteType,
    });
    return (data as List).map((e) => Note.fromJson(e as Json)).toList();
  }

  Future<Note> createNote({
    required String title,
    required String content,
    required String topicId,
    String? notebookId,
    String noteType = 'CONCEPT',
    List<String>? tags,
  }) async {
    final data = await _api.post('/notes', body: {
      'title': title,
      'content': content,
      'topicId': topicId,
      if (notebookId != null) 'notebookId': notebookId,
      'noteType': noteType,
      if (tags != null && tags.isNotEmpty) 'tags': tags,
    });
    return Note.fromJson(data as Json);
  }

  Future<Note> updateNote(
    String id, {
    String? title,
    String? content,
    String? notebookId,
    String? noteType,
    List<String>? tags,
  }) async {
    final data = await _api.patch('/notes/$id', body: {
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (notebookId != null) 'notebookId': notebookId,
      if (noteType != null) 'noteType': noteType,
      if (tags != null) 'tags': tags,
    });
    return Note.fromJson(data as Json);
  }

  Future<void> deleteNote(String id) => _api.delete('/notes/$id');

  // ---- Captures (brain dump) ----
  Future<List<Capture>> captures({bool? processed}) async {
    final data = await _api.get('/captures', query: {'processed': processed});
    return (data as List).map((e) => Capture.fromJson(e as Json)).toList();
  }

  Future<Capture> createCapture(String text) async {
    final data = await _api.post('/captures', body: {'text': text});
    return Capture.fromJson(data as Json);
  }

  /// Uploads an image or voice recording as a capture (multipart). The server
  /// transcribes/describes it with the multimodal AI and classifies it just
  /// like a text dump. [mimeType] e.g. 'image/jpeg' or 'audio/wav'.
  Future<Capture> createMediaCapture(
    String filePath, {
    required String filename,
    required String mimeType,
    String? caption,
  }) async {
    final parts = mimeType.split('/');
    final form = FormData.fromMap({
      if (caption != null && caption.isNotEmpty) 'text': caption,
      'file': await MultipartFile.fromFile(
        filePath,
        filename: filename,
        contentType: DioMediaType(
          parts.first,
          parts.length > 1 ? parts[1] : 'octet-stream',
        ),
      ),
    });
    final data = await _api.post('/captures', body: form);
    return Capture.fromJson(data as Json);
  }

  Future<void> convertCapture(String id,
      {String? areaId, String? topicId, String? priority}) {
    return _api.post('/captures/$id/convert', body: {
      if (areaId != null) 'areaId': areaId,
      if (topicId != null) 'topicId': topicId,
      if (priority != null) 'priority': priority,
    });
  }

  /// Override the AI's classification (PATCH /captures/:id) before converting.
  Future<Capture> reclassifyCapture(String id, String type) async {
    final data = await _api.patch('/captures/$id', body: {'type': type});
    return Capture.fromJson(data as Json);
  }

  Future<void> dismissCapture(String id) => _api.delete('/captures/$id');

  // ---- Calendar ----
  Future<List<CalendarBlock>> calendar({DateTime? from, DateTime? to}) async {
    final data = await _api.get('/calendar', query: {
      'from': from?.toIso8601String(),
      'to': to?.toIso8601String(),
    });
    return (data as List)
        .map((e) => CalendarBlock.fromJson(e as Json))
        .toList();
  }

  Future<CalendarBlock> createBlock({
    required String title,
    required DateTime startTime,
    required DateTime endTime,
    String? blockType,
    String? areaId,
    String? notes,
    String? recurrenceRule,
  }) async {
    final data = await _api.post('/calendar', body: {
      'title': title,
      'startTime': startTime.toIso8601String(),
      'endTime': endTime.toIso8601String(),
      if (blockType != null) 'blockType': blockType,
      if (areaId != null) 'areaId': areaId,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      if (recurrenceRule != null && recurrenceRule.isNotEmpty)
        'recurrenceRule': recurrenceRule,
    });
    return CalendarBlock.fromJson(data as Json);
  }

  Future<CalendarBlock> updateBlock(
    String id, {
    String? title,
    DateTime? startTime,
    DateTime? endTime,
    String? blockType,
    String? areaId,
    // Pass '' to turn a recurring series back into a one-off (sends null).
    String? recurrenceRule,
  }) async {
    final data = await _api.patch('/calendar/$id', body: {
      if (title != null) 'title': title,
      if (startTime != null) 'startTime': startTime.toIso8601String(),
      if (endTime != null) 'endTime': endTime.toIso8601String(),
      if (blockType != null) 'blockType': blockType,
      if (areaId != null) 'areaId': areaId,
      if (recurrenceRule != null)
        'recurrenceRule': recurrenceRule.isEmpty ? null : recurrenceRule,
    });
    return CalendarBlock.fromJson(data as Json);
  }

  Future<void> deleteBlock(String id) => _api.delete('/calendar/$id');

  /// Create or update a single per-occurrence override on a recurring series.
  /// [occurrenceDate] must be the occurrence's original start instant.
  Future<void> upsertException(
    String seriesId, {
    required DateTime occurrenceDate,
    bool? isCancelled,
    String? title,
    DateTime? startTime,
    DateTime? endTime,
    String? blockType,
    String? notes,
  }) {
    return _api.put('/calendar/$seriesId/exceptions', body: {
      'occurrenceDate': occurrenceDate.toIso8601String(),
      if (isCancelled != null) 'isCancelled': isCancelled,
      if (title != null) 'title': title,
      if (startTime != null) 'startTime': startTime.toIso8601String(),
      if (endTime != null) 'endTime': endTime.toIso8601String(),
      if (blockType != null) 'blockType': blockType,
      if (notes != null) 'notes': notes,
    });
  }

  /// Remove an override so the occurrence reverts to the series default.
  Future<void> deleteException(String seriesId, DateTime occurrenceDate) {
    return _api.delete('/calendar/$seriesId/exceptions',
        query: {'occurrenceDate': occurrenceDate.toIso8601String()});
  }

  /// "This and following": split the series at [fromOccurrenceDate]; occurrences
  /// from there onward become a new series carrying the provided overrides.
  Future<void> splitSeries(
    String seriesId, {
    required DateTime fromOccurrenceDate,
    String? title,
    DateTime? startTime,
    DateTime? endTime,
    String? blockType,
    String? areaId,
    String? recurrenceRule,
  }) {
    return _api.post('/calendar/$seriesId/split', body: {
      'fromOccurrenceDate': fromOccurrenceDate.toIso8601String(),
      if (title != null) 'title': title,
      if (startTime != null) 'startTime': startTime.toIso8601String(),
      if (endTime != null) 'endTime': endTime.toIso8601String(),
      if (blockType != null) 'blockType': blockType,
      if (areaId != null) 'areaId': areaId,
      if (recurrenceRule != null && recurrenceRule.isNotEmpty)
        'recurrenceRule': recurrenceRule,
    });
  }

  /// Overlapping occurrence pairs within a window. Returns raw pair maps.
  Future<List<dynamic>> calendarConflicts({DateTime? from, DateTime? to}) async {
    final data = await _api.get('/calendar/conflicts', query: {
      'from': from?.toIso8601String(),
      'to': to?.toIso8601String(),
    });
    return (data as List?) ?? const [];
  }

  // ---- Reviews ----
  Future<List<Review>> reviews() async {
    final data = await _api.get('/reviews');
    return (data as List).map((e) => Review.fromJson(e as Json)).toList();
  }

  /// Auto-drafted review pre-filled from the period's real data + an AI
  /// narrative (GET /reviews/draft?reviewType=).
  Future<ReviewDraft> reviewDraft(String reviewType) async {
    final data =
        await _api.get('/reviews/draft', query: {'reviewType': reviewType});
    return ReviewDraft.fromJson(data as Json);
  }

  /// Persist a review (POST /reviews). [aiInsights] carries the draft's AI
  /// narrative through so it's stored alongside the user's edits.
  Future<Review> createReview({
    required String reviewType,
    required DateTime periodStart,
    required DateTime periodEnd,
    String? summary,
    String? highlights,
    String? improvements,
    String? userNote,
    Json? aiInsights,
  }) async {
    final data = await _api.post('/reviews', body: {
      'reviewType': reviewType,
      'periodStart': periodStart.toIso8601String(),
      'periodEnd': periodEnd.toIso8601String(),
      if (summary != null && summary.isNotEmpty) 'summary': summary,
      if (highlights != null && highlights.isNotEmpty) 'highlights': highlights,
      if (improvements != null && improvements.isNotEmpty)
        'improvements': improvements,
      if (userNote != null && userNote.isNotEmpty) 'userNote': userNote,
      if (aiInsights != null && aiInsights.isNotEmpty) 'aiInsights': aiInsights,
    });
    return Review.fromJson(data as Json);
  }

  Future<List<ReviewInsight>> reviewInsights(String reviewId) async {
    final data = await _api.get('/reviews/$reviewId/insights');
    return (data as List)
        .map((e) => ReviewInsight.fromJson(e as Json))
        .toList();
  }

  Future<void> updateInsight(String insightId,
      {String? status, String? userNote}) {
    return _api.patch('/reviews/insights/$insightId', body: {
      if (status != null) 'status': status,
      if (userNote != null) 'userNote': userNote,
    });
  }

  /// Edits a saved review's text fields (PATCH /reviews/:id). An empty
  /// string clears the field server-side (matches [updateVaultItem]'s
  /// `url` handling).
  Future<Review> updateReview(
    String id, {
    String? summary,
    String? highlights,
    String? improvements,
    String? userNote,
  }) async {
    final data = await _api.patch('/reviews/$id', body: {
      if (summary != null) 'summary': summary.isEmpty ? null : summary,
      if (highlights != null)
        'highlights': highlights.isEmpty ? null : highlights,
      if (improvements != null)
        'improvements': improvements.isEmpty ? null : improvements,
      if (userNote != null) 'userNote': userNote.isEmpty ? null : userNote,
    });
    return Review.fromJson(data as Json);
  }

  Future<void> deleteReview(String id) => _api.delete('/reviews/$id');

  // ---- Vault ----
  Future<List<VaultItem>> vault({String? vaultType}) async {
    final data = await _api.get('/vault', query: {'vaultType': vaultType});
    return (data as List).map((e) => VaultItem.fromJson(e as Json)).toList();
  }

  Future<void> markVaultUsed(String id) => _api.post('/vault/$id/used');

  /// Records that a vault item actually helped (POST /vault/:id/helpful).
  /// Feeds the coach's "resurface what helps" ranking.
  Future<void> markVaultHelpful(String id) => _api.post('/vault/$id/helpful');

  Future<VaultItem> createVaultItem({
    required String title,
    required String content,
    required String vaultType,
    String mediaType = 'TEXT',
    String? url,
    List<String>? triggerTags,
  }) async {
    final data = await _api.post('/vault', body: {
      'title': title,
      'content': content,
      'vaultType': vaultType,
      'mediaType': mediaType,
      if (url != null && url.isNotEmpty) 'url': url,
      if (triggerTags != null && triggerTags.isNotEmpty)
        'triggerTags': triggerTags,
    });
    return VaultItem.fromJson(data as Json);
  }

  Future<VaultItem> updateVaultItem(
    String id, {
    String? title,
    String? content,
    String? vaultType,
    String? mediaType,
    String? url,
    List<String>? triggerTags,
  }) async {
    final data = await _api.patch('/vault/$id', body: {
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (vaultType != null) 'vaultType': vaultType,
      if (mediaType != null) 'mediaType': mediaType,
      if (url != null) 'url': url.isEmpty ? null : url,
      if (triggerTags != null) 'triggerTags': triggerTags,
    });
    return VaultItem.fromJson(data as Json);
  }

  Future<void> deleteVaultItem(String id) => _api.delete('/vault/$id');

  // ---- Learn (resources) ----
  Future<List<Resource>> resources({String? status}) async {
    final data = await _api.get('/resources', query: {'status': status});
    return (data as List).map((e) => Resource.fromJson(e as Json)).toList();
  }

  Future<Resource> createResource({
    required String title,
    required String topicId,
    required String resourceType,
    String? platform,
    String? url,
    String? notes,
    String status = 'NOT_STARTED',
  }) async {
    final data = await _api.post('/resources', body: {
      'title': title,
      'topicId': topicId,
      'resourceType': resourceType,
      if (platform != null && platform.isNotEmpty) 'platform': platform,
      if (url != null && url.isNotEmpty) 'url': url,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      'status': status,
    });
    return Resource.fromJson(data as Json);
  }

  Future<Resource> updateResource(
    String id, {
    String? title,
    String? resourceType,
    String? platform,
    String? url,
    String? notes,
    String? status,
  }) async {
    final data = await _api.patch('/resources/$id', body: {
      if (title != null) 'title': title,
      if (resourceType != null) 'resourceType': resourceType,
      if (platform != null) 'platform': platform.isEmpty ? null : platform,
      if (url != null) 'url': url.isEmpty ? null : url,
      if (notes != null) 'notes': notes.isEmpty ? null : notes,
      if (status != null) 'status': status,
    });
    return Resource.fromJson(data as Json);
  }

  Future<void> deleteResource(String id) => _api.delete('/resources/$id');

  /// Logs lesson/minute progress on a resource (B8). [minutesConsumed] is
  /// added to the running total server-side, not set absolutely.
  Future<Resource> updateResourceProgress(
    String id, {
    int? lessonsCompleted,
    int? totalLessons,
    int? minutesConsumed,
    bool autoComplete = true,
  }) async {
    final data = await _api.patch('/resources/$id/progress', body: {
      if (lessonsCompleted != null) 'lessonsCompleted': lessonsCompleted,
      if (totalLessons != null) 'totalLessons': totalLessons,
      if (minutesConsumed != null) 'minutesConsumed': minutesConsumed,
      'autoComplete': autoComplete,
    });
    return Resource.fromJson(data as Json);
  }

  // ---- Decisions ("what now") ----
  Future<DecisionResult> decisionsNow() async {
    final data = await _api.get('/decisions/now');
    return DecisionResult.fromJson(data as Json);
  }

  // ---- Guide (tonight's one thing) ----
  Future<Tonight> guideTonight() async {
    final data = await _api.get('/guide/tonight');
    return Tonight.fromJson(data as Json);
  }

  Future<Tonight> guideSwap() async {
    final data = await _api.post('/guide/tonight/swap');
    return Tonight.fromJson(data as Json);
  }

  /// [status] is DONE | MINIMUM | SKIPPED. [date] pins the night being
  /// answered (a late answer after midnight still lands on the right night).
  /// [source] is NOTIFICATION when answered from the notification buttons.
  /// Offline, the answer is queued and sent later (QueuedOfflineException).
  Future<Commitment> guideRespond(String status,
      {String? reason, String? date, String source = 'APP'}) async {
    final data = await _api.post('/guide/tonight/respond', queueOffline: true, body: {
      'status': status,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      if (date != null) 'date': date,
      'source': source,
    });
    return Commitment.fromJson(data as Json);
  }

  /// Reverses one logged action (see the server's /activity/:id/undo).
  Future<void> undo(String activityId) => _api.post('/activity/$activityId/undo');

  /// Kept promises this week: every Done, Minimum or habit log in the last
  /// 7 days that wasn't undone (glossary: "Kept promise").
  Future<int> keptThisWeek() async {
    final data = await _api.get('/activity', query: {'days': 7});
    return (data as List)
        .whereType<Json>()
        .where((e) => e['undoneAt'] == null && const {'DONE', 'MINIMUM', 'LOGGED'}.contains(e['type']))
        .length;
  }

  /// Sends anything that was queued while offline.
  Future<int> syncOffline() => _api.flushQueue();

  Future<void> clearOffline() => _api.offline.clear();

  Future<NextStep?> guideNext() async {
    final data = await _api.get('/guide/next');
    return data is Json ? NextStep.fromJson(data) : null;
  }

  Future<GuideHistory> guideHistory({int days = 7}) async {
    final data = await _api.get('/guide/history', query: {'days': '$days'});
    return GuideHistory.fromJson(data as Json);
  }

  /// Something the person saved (a link or text) → one proposed action.
  Future<SaveProposal> createSave(String text) async {
    final data = await _api.post('/guide/saves', body: {'text': text});
    return SaveProposal.fromJson(data as Json);
  }

  /// A screenshot of a saved reel/post → one proposed action.
  Future<SaveProposal> createSaveFromImage(String filePath,
      {required String mimeType, String? caption}) async {
    final parts = mimeType.split('/');
    final form = FormData.fromMap({
      if (caption != null && caption.isNotEmpty) 'text': caption,
      'file': await MultipartFile.fromFile(
        filePath,
        filename: filePath.split(RegExp(r'[\/]')).last,
        contentType: DioMediaType(parts.first, parts.length > 1 ? parts[1] : 'jpeg'),
      ),
    });
    final data = await _api.post('/guide/saves', body: form);
    return SaveProposal.fromJson(data as Json);
  }

  /// The save as it is now: a watched video's summary arrives a few seconds later.
  Future<SaveProposal> getSave(String id) async =>
      SaveProposal.fromJson(await _api.get('/guide/saves/$id') as Json);

  /// One tap to correct Ally's guess: LEARN or FEELING.
  Future<SaveProposal> setSavePurpose(String id, String purpose) async =>
      SaveProposal.fromJson(await _api.post('/guide/saves/$id/purpose', body: {'purpose': purpose}) as Json);

  /// Common moods, and the ones this person made up for earlier saves (most used first).
  Future<({List<String> suggested, List<String> mine})> saveMoods() async {
    final m = (await _api.get('/guide/saves/moods')) as Map;
    List<String> strings(Object? v) => [for (final x in (v as List? ?? const [])) x.toString()];
    return (suggested: strings(m['suggested']), mine: strings(m['mine']));
  }

  /// Keep this save for when the person feels [moods] (their own words are fine).
  /// A learning save becomes a hard-days save.
  Future<SaveProposal> setSaveMoods(String id, List<String> moods) async =>
      SaveProposal.fromJson(await _api.post('/guide/saves/$id/moods', body: {'moods': moods}) as Json);

  /// [choice] is ACTION | SHELF | DROP. For ACTION pass [actions] (one to three
  /// steps, each `as` TODO or HABIT) or a single [action]. Returns true when an
  /// action became tonight's one thing.
  Future<bool> decideSave(String id,
      {required String choice,
      String? action,
      String? minimum,
      String? areaId,
      String? when,
      int? minutes,
      String? list,
      List<Map<String, String>>? actions}) async {
    final data = await _api.post('/guide/saves/$id/decide', body: {
      'choice': choice,
      if (minutes != null) 'minutes': minutes,
      if (list != null) 'list': list,
      if (action != null) 'action': action,
      if (minimum != null) 'minimum': minimum,
      if (areaId != null) 'areaId': areaId,
      if (when != null) 'when': when,
      if (actions != null) 'actions': actions,
    });
    return asBool((data as Json)['setAsTonight']);
  }

  // ---- Phase D: counts, the Log, lists and Watch later ----

  /// Counts today, limits, spending, sleep, weight and the latest Log entries.
  Future<Json> logOverview() async => (await _api.get('/log/overview')) as Json;

  /// +n on a count habit ("Water 3 of 8"). Returns { count, target, line, activityId }.
  Future<Json> addCount(String habitId, {int n = 1}) async =>
      (await _api.post('/log/count', body: {'habitId': habitId, 'n': n})) as Json;

  /// Removes one Log entry. Returns the Undo id.
  Future<String?> removeLogEntry(String id) async =>
      asStringOrNull(((await _api.delete('/log/entries/$id')) as Json)['activityId']);

  /// Ticks (or unticks) one item of a list or routine. Ticking never deletes.
  Future<Json> tickNote(String id, String item, bool done) async =>
      (await _api.post('/ally-notes/$id/tick', body: {'item': item, 'done': done})) as Json;

  /// Starts a routine again (untick all), or with [clear] drops what was ticked.
  Future<Json> resetNote(String id, {bool clear = false}) async =>
      (await _api.post('/ally-notes/$id/reset', body: {'clear': clear})) as Json;

  /// "I watched it": it leaves Watch later.
  Future<void> markSaveWatched(String id) => _api.post('/guide/saves/$id/watched');

  /// The nightly nudge time, or null when the person hasn't turned it on.
  Future<void> setNightlyTime(String? hhmm) =>
      _api.patch('/settings', body: {'nightlyTime': hhmm});

  Future<String?> nightlyNudge() async {
    final data = await _api.get('/settings');
    return asStringOrNull((data as Json)['nightlyTime']);
  }

  // ---- Chat (assistant that acts) ----
  Future<ChatReply> chat(String message, List<ChatMessage> history, {bool spoken = false}) async {
    final data = await _api.post('/assistant/chat', body: {
      'message': message,
      if (spoken) 'spoken': true,
      'history': [
        for (final m in history.length > 10 ? history.sublist(history.length - 10) : history)
          {'role': m.fromUser ? 'user' : 'assistant', 'text': m.text, if (m.refs.isNotEmpty) 'refs': m.refs.take(12).toList()},
      ],
    });
    return ChatReply.fromJson(data as Json);
  }

  /// Take these to-dos off today (they stay on the list, undated). Returns the Undo id.
  Future<String?> moveToLater(List<String> taskIds) async {
    final data = await _api.post('/now/move', body: {'taskIds': taskIds});
    return asStringOrNull((data as Json)['activityId']);
  }

  // ---- Places: Now, Plan, Notes, You ----

  /// The right thing for right now (rules engine). [smallest] asks for the smallest version.
  Future<Map<String, dynamic>> now({bool smallest = false, int? minutes}) async {
    final data = await _api.get('/now', query: {
      if (smallest) 'smallest': 'true',
      if (minutes != null) 'minutes': '$minutes',
    });
    return data as Map<String, dynamic>;
  }

  /// "I've got time": the best use of a free window across every area, one pick
  /// per area (the first is the suggestion). [energy] LOW | OKAY | GOOD,
  /// [place] HOME | OUT. Rules on the server, no AI. A server that does not have
  /// this yet answers 404; callers fall back to [now] with minutes.
  Future<Map<String, dynamic>> freeTime({required int minutes, String energy = 'OKAY', String place = 'HOME'}) async {
    final data = await _api.get('/now/free', query: {'minutes': '$minutes', 'energy': energy, 'place': place});
    return data as Map<String, dynamic>;
  }

  /// The last Now this phone kept, if it is from today and under 3 hours old.
  /// Shown at once on launch while the server answers (a sleeping server can
  /// take a minute); older copies could suggest something already done.
  Future<Map<String, dynamic>?> nowSaved({bool smallest = false}) async {
    final c = await _api.offline.readCached('/now', smallest ? {'smallest': 'true'} : null);
    if (c == null || c.data is! Map<String, dynamic>) return null;
    final now = DateTime.now(), at = c.at.toLocal();
    final sameDay = at.year == now.year && at.month == now.month && at.day == now.day;
    if (!sameDay || now.difference(at) > const Duration(hours: 3)) return null;
    return c.data as Map<String, dynamic>;
  }

  /// Done / Smaller (MINIMUM) / Not now (SKIP) on the Now card. Queues offline. Returns the Undo id.
  /// [minutes] / [count]: what a weekly-target session (sourceType PROJECT) added up to.
  Future<String?> respondNow(String sourceType, String sourceId, String action, {int? minutes, int? count, String? reason}) async {
    final data = await _api.post('/now/respond', queueOffline: true, body: {
      'sourceType': sourceType,
      'sourceId': sourceId,
      'action': action,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
      if (minutes != null && minutes > 0) 'minutes': minutes,
      if (count != null && count > 0) 'count': count,
    });
    return asStringOrNull((data as Json)['activityId']);
  }

  /// One of the advice buttons on Now (SMALLER / TOMORROW / WEEKEND / LET_GO).
  Future<Json> nowAdvice(String sourceType, String sourceId, String choice, {String? reason}) async => (await _api.post('/now/advice', body: {
        'sourceType': sourceType,
        'sourceId': sourceId,
        'choice': choice,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      })) as Json;

  /// After a gap: a light week for the plan and/or sessions moved to [switchTo] (MORNING | EVENING).
  Future<({String message, String? activityId})> restartPlan({bool lightWeek = false, String? switchTo}) async {
    final d = (await _api.post('/now/restart', body: {'lightWeek': lightWeek, 'switchTo': ?switchTo})) as Json;
    return (message: asString(d['message']), activityId: asStringOrNull(d['activityId']));
  }

  /// True when the last read came from the phone's saved copy, because the server can't be reached.
  bool get showingSaved => _api.servingFromCache;

  /// "My head is full": the dump split, saved with one Undo, sorted, and checked against free time.
  Future<DumpResult> dump(String text) async => DumpResult.fromJson((await _api.post('/now/dump', body: {'text': text})) as Json);

  /// What is parked right now, with the activity to undo to bring each back.
  Future<List<Json>> parked() async => ((await _api.get('/now/pile/parked')) as List).whereType<Json>().toList();

  /// The weekly check: what got done and what has gone quiet.
  Future<Json> weekCheck() async => (await _api.get('/progress/week')) as Json;

  /// Everything on the list against the time there is in a week.
  Future<Json> pile() async => (await _api.get('/now/pile')) as Json;

  /// PARK or LET_GO. Returns {message, activityId}.
  Future<Json> decidePile(String sourceType, String sourceId, String decision) async =>
      (await _api.post('/now/pile/decide', body: {'sourceType': sourceType, 'sourceId': sourceId, 'decision': decision})) as Json;

  // ---- What Ally says on its own (ADR 0027) ----

  /// Today's and tomorrow's briefing, slot nudges, wrap-up and Sunday review.
  Future<Json> agenda() async => (await _api.get('/now/agenda')) as Json;

  /// NORMAL | QUIETER | SILENT (new accounts: NORMAL).
  Future<String> proactivity() async => asString(((await _api.get('/settings')) as Json)['proactivity'], 'NORMAL');

  /// NORMAL | QUIETER | SILENT.
  Future<void> setProactivity(String level) => _api.put('/now/proactivity', body: {'level': level});

  /// The wrap-up's "Move to tomorrow". Returns {moved, activityId, message}.
  Future<Json> wrapUpMove() async => (await _api.post('/now/wrapup/move')) as Json;

  /// A reminder's follow-up "Tomorrow": the same time, one day later.
  Future<void> moveReminder(String id, DateTime remindAt) => _api.patch('/tasks/$id', body: {'remindAt': remindAt.toUtc().toIso8601String()});

  // ---- Milestones (small goals under a big one) ----

  /// A draft for a goal: {milestones: [String], draftedBy: AI | CODE}. Nothing saved.
  Future<({List<String> milestones, bool byCode})> proposeMilestones(String goalId) async {
    final j = (await _api.post('/milestones/propose', body: {'goalId': goalId})) as Json;
    return (
      milestones: ((j['milestones'] as List?) ?? const []).map((e) => '$e').where((e) => e.isNotEmpty).toList(),
      byCode: j['draftedBy'] == 'CODE',
    );
  }

  /// Keep milestones under a goal; its open steps move to the first. One Undo.
  Future<String?> setMilestones(String goalId, List<String> milestones) async =>
      asStringOrNull(((await _api.post('/milestones', body: {'goalId': goalId, 'milestones': milestones})) as Json)['activityId']);

  Future<String?> addMilestone(String goalId, String title) async =>
      asStringOrNull(((await _api.post('/milestones/add', body: {'goalId': goalId, 'title': title})) as Json)['activityId']);

  /// The current milestone is reached; the next opens (with a first step if it had none).
  Future<({String message, String? next, String? firstStep, String? activityId})> reachMilestone(String id) async {
    final j = (await _api.post('/milestones/$id/reached')) as Json;
    return (
      message: asString(j['message'], 'Reached.'),
      next: j['next'] is Json ? asStringOrNull((j['next'] as Json)['title']) : null,
      firstStep: j['firstStep'] is Json ? asStringOrNull((j['firstStep'] as Json)['title']) : null,
      activityId: asStringOrNull(j['activityId']),
    );
  }

  /// Kept, not deleted, with its open steps; the next opens if it was current.
  Future<({String message, String? activityId})> letGoMilestone(String id) async => _receipt(await _api.post('/milestones/$id/let-go'));

  // ---- Goal plans ----

  /// A goal in the person's words → weekly targets to keep (nothing saved yet).
  /// With [why], [done] or [weeklyMinutes] ("make a goal concrete") a plan is always
  /// drafted, by code when no AI answers (`draftedBy` = CODE).
  Future<Json> proposeGoalPlan(String text, {String? why, String? done, int? weeklyMinutes}) async =>
      (await _api.post('/goal-plan/propose', body: {
        'text': text,
        'why': ?why,
        'done': ?done,
        'weeklyMinutes': ?weeklyMinutes,
      })) as Json;

  /// Keep the plan (or park it until [parkUntil]), in [areaId] when given.
  /// The reply has `firstStep` {id, title, minutes} when steps were made.
  Future<Json> acceptGoalPlan(Json plan, {bool park = false, String? parkUntil, String? areaId}) async =>
      (await _api.post('/goal-plan/accept', body: {'plan': plan, 'park': park, 'parkUntil': ?parkUntil, 'areaId': ?areaId})) as Json;

  /// Today by part of the day, this week, goals, habits.
  Future<Map<String, dynamic>> plan() async => (await _api.get('/now/plan')) as Map<String, dynamic>;

  /// For upcoming calendar events (titles only), the rule of theirs that fits each (OF7, LN8).
  Future<List<({String title, String at, String rule, List<String> items})>> rulesForEvents(List<({String title, String at})> events) async {
    final data = await _api.post('/ally-notes/rules-for-events', body: {
      'events': [for (final e in events) {'title': e.title, 'at': e.at}],
    }) as Json;
    return [
      for (final m in ((data['matches'] as List?) ?? const []).whereType<Json>())
        (
          title: asString(m['title']),
          at: asString(m['at']),
          rule: asString(m['rule']),
          items: ((m['items'] as List?) ?? const []).map((x) => '$x').toList(),
        ),
    ];
  }

  /// A late wake: this morning's plans move to the evening, today only (RC5).
  Future<Json> moveMorning() async => (await _api.post('/life/move-morning')) as Json;

  /// "Rest" chosen in free time: kept once a day for the week story (GY12).
  Future<void> restChosen() async => _api.post('/life/rest', queueOffline: true);

  /// Today's food log; `on` is false (and nothing else) unless they turned it on.
  Future<Json> food() async => (await _api.get('/life/food')) as Json;

  /// Turn the food log on or off; a protein target, or 0 for none.
  Future<Json> setFood({bool? on, int? target}) async =>
      (await _api.put('/life/food', body: {if (on != null) 'on': on, if (target != null) 'target': target})) as Json;

  /// Open to-dos that name a place, grouped by it (WE4).
  Future<Json> errands() async => (await _api.get('/now/errands')) as Json;

  /// "Still want these?": to-dos untouched for a month (at most 5, plus the total).
  Future<Map<String, dynamic>> staleTodos() async => (await _api.get('/now/stale')) as Map<String, dynamic>;

  /// Keep (asks again in a month) or let go (archived, undoable). Returns the Undo id for letting go.
  Future<String?> resolveStale({required List<String> keepIds, required List<String> letGoIds}) async {
    final data = await _api.post('/now/stale/resolve', body: {'keepIds': keepIds, 'letGoIds': letGoIds});
    return asStringOrNull((data as Json)['activityId']);
  }

  /// Saves waiting for a decision, and those kept on the shelf.
  Future<List<Map<String, dynamic>>> saves() async {
    final data = await _api.get('/guide/saves');
    return (data as List).whereType<Map<String, dynamic>>().toList();
  }

  /// The weekly card, only when asked.
  Future<String> weekCard() async => asString(((await _api.get('/progress/week')) as Json)['message']);

  /// Everything you taught Ally (lists, routines, playbooks, info).
  Future<List<Map<String, dynamic>>> allyNotes() async {
    final data = await _api.get('/ally-notes');
    return (data as List).whereType<Map<String, dynamic>>().toList();
  }

  /// You just called or messaged someone from People, so Ally knows when you last spoke.
  Future<void> personContacted(String id) => _api.post('/ally-notes/$id/contacted');

  /// Replace a taught note's title / items / text. Returns the Undo id.
  Future<String?> updateAllyNote(String id, {String? title, List<String>? items, String? text}) async {
    final data = await _api.patch('/ally-notes/$id', body: {
      if (title != null) 'title': title,
      if (items != null) 'items': items,
      if (text != null) 'text': text,
    });
    return asStringOrNull((data as Json)['activityId']);
  }

  /// Delete a taught note (asked first in the app). Returns the Undo id.
  Future<String?> deleteAllyNote(String id) async {
    final data = await _api.delete('/ally-notes/$id');
    return asStringOrNull((data as Json)['activityId']);
  }

  /// Rules switched on to show before an event, matching something today or tomorrow.
  /// [events]: today's calendar titles from the phone, so a rule can meet a meeting (OF7).
  Future<List<Json>> rulesForToday({List<String> events = const []}) async => ((await _api.get('/ally-notes/for-today',
              query: events.isEmpty ? null : {'events': events.map((e) => e.replaceAll('|', ' ')).take(20).join('|')})) as List)
      .whereType<Json>()
      .toList();

  /// Show these rules before a matching event, or stop. Returns the Undo id.
  Future<String?> setWhenNeeded(String id, bool on) async =>
      asStringOrNull(((await _api.post('/ally-notes/$id/when-needed', body: {'on': on})) as Json)['activityId']);

  /// A message for this person, to copy and send yourself. [byCode] when no AI answered.
  Future<({String message, bool byCode})> draftForPerson(String id) async {
    final j = (await _api.post('/ally-notes/$id/draft')) as Json;
    return (message: asString(j['message']), byCode: asBool(j['byCode']));
  }

  /// Several saves to watch later (or let go) at once, with one Undo.
  Future<({int count, String? activityId})> decideManySaves(List<String> ids, String choice) async {
    final j = (await _api.post('/guide/saves/decide-many', body: {'ids': ids, 'choice': choice})) as Json;
    return (count: asInt(j['count']), activityId: asStringOrNull(j['activityId']));
  }

  /// Help me decide: a suggestion (pick A | B | EITHER), why, a first step and
  /// when to check in. Drafted by code when no AI answers (`byCode`).
  Future<Json> decide(String a, String b, {List<String> hard = const [], String? note}) async =>
      (await _api.post('/decide', body: {'a': a, 'b': b, 'hard': hard, 'note': ?note})) as Json;

  /// Go with [choice]: a check-in reminder in [checkInDays] days. Undo removes it.
  Future<({String message, String? activityId})> chooseDecision(String choice, int checkInDays) async =>
      _receipt(await _api.post('/decide/choose', body: {'choice': choice, 'checkInDays': checkInDays}));

  /// What happened in the last [days] days, newest first. Each item may carry
  /// `undo` (what Undo would reverse) and `undoneAt`.
  Future<List<Json>> activity({int days = 30}) async =>
      ((await _api.get('/activity', query: {'days': '$days'})) as List).whereType<Json>().toList();

  /// Notes, to-dos, saves, goals and memories that match [q].
  Future<List<Json>> search(String q) async => ((await _api.get('/search', query: {'q': q})) as List).whereType<Json>().toList();

  Future<void> setMemoryPrivate(String id, bool sensitive) =>
      _api.patch('/assistant/memories/$id', body: {'sensitive': sensitive});

  /// Where you stand on each project (stage / trend / this week), computed by the server.
  Future<List<Map<String, dynamic>>> progress() async {
    final data = await _api.get('/progress/projects', query: {'all': 'true'});
    return (data as List).whereType<Map<String, dynamic>>().toList();
  }

  /// The day schedule for each weekday (0 = Sunday), custom or Ally's default.
  Future<List<Map<String, dynamic>>> daySchedule() async {
    final data = await _api.get('/now/schedule');
    return (data as List).whereType<Map<String, dynamic>>().toList();
  }

  /// NORMAL | BUSY | SICK | TRAVEL | HOLIDAY
  Future<String> mode() async {
    final data = await _api.get('/now/mode');
    return asString((data as Json)['mode'], 'NORMAL');
  }

  Future<void> setMode(String mode) => _api.put('/now/mode', body: {'mode': mode});

  /// A different day ([mode] BUSY | SICK | TRAVEL | HOLIDAY, or NORMAL to end it),
  /// until [until] (YYYY-MM-DD) when given. Returns the Undo id.
  Future<String?> setDayMode(String mode, {String? until}) async {
    final data = await _api.put('/now/mode', body: {'mode': mode, 'until': ?until});
    return data is Json ? asStringOrNull(data['activityId']) : null;
  }

  /// Fix the title of something Ally just captured ("edit" on the confirm card).
  /// [type] is task | habit | project | note.
  Future<void> renameCaptured(String type, String id, String title) =>
      _api.patch('/assistant/items/$type/$id', body: {'title': title});

  Future<List<MemoryItem>> memories() async {
    final data = await _api.get('/assistant/memories');
    return (data as List).whereType<Json>().map(MemoryItem.fromJson).toList();
  }

  Future<void> deleteMemory(String id) => _api.delete('/assistant/memories/$id');

  /// "Still true": puts back a memory Ally retired by mistake.
  Future<void> restoreMemory(String id) => _api.post('/assistant/memories/$id/restore');

  Future<List<Reminder>> reminders() async {
    final data = await _api.get('/assistant/reminders');
    return (data as List).whereType<Json>().map(Reminder.fromJson).toList();
  }

  // ---- Your data ----

  /// Everything the account holds, as one JSON document.
  Future<Json> exportData() async => (await _api.get('/auth/export')) as Json;

  /// Deletes the account and everything in it. Permanent.
  Future<void> deleteAccount() => _api.delete('/auth/account', body: {'confirm': 'DELETE'});

  // ---- First run ----

  /// Whether the person has told Ally their day yet (any weekday set).
  Future<bool> dayIsSet() async {
    final data = await _api.get('/now/schedule');
    return (data as List).whereType<Json>().any((d) => d['custom'] == true);
  }

  // ---- First run (ALLY.md 2.1) ----

  /// Everything someone wants → items in areas and a mode for each. Nothing saved.
  Future<Json> firstRunSort(String text) async => (await _api.post('/firstrun/sort', body: {'text': text})) as Json;

  /// The checked result → areas, goals, to-dos and routines, with one Undo.
  Future<Json> firstRunApply({required List<Json> areas, required List<Json> items}) async =>
      (await _api.post('/firstrun/apply', body: {'areas': areas, 'items': items})) as Json;

  /// Wake and sleep time, office days (0 = Sunday) and hours → the whole week.
  Future<void> setDayBasics({required String wake, required String sleep, List<int> officeDays = const [], String? officeStart, String? officeEnd}) =>
      _api.put('/now/basics', body: {
        'wake': wake,
        'sleep': sleep,
        'officeDays': officeDays,
        'office': officeStart != null && officeEnd != null ? {'start': officeStart, 'end': officeEnd} : null,
      });

  // ---- Assistant ("Jarvis") ----
  // Same unified persona endpoint the web overlay calls — one message in,
  // one grounded reply out (either the decisions engine's briefing or a
  // knowledge/life-data answer, decided server-side).
  Future<String> assistantAsk(String message, [List<Map<String, String>>? history]) async {
    final data = await _api.post('/assistant/ask', body: {
      'message': message,
      if (history != null) 'history': history,
    });
    return (data as Json)['answer'] as String? ?? '';
  }

  // ---- Identity ----
  Future<Identity> identity() async {
    final data = await _api.get('/identity');
    return Identity.fromJson(data is Json ? data : null);
  }

  Future<Identity> saveIdentity({
    String? personality,
    List<String>? values,
    List<String>? strengths,
    List<String>? weaknesses,
    String? purpose,
    String? thisYearGoal,
    String? bigPicture,
    String? lifeVision,
  }) async {
    final data = await _api.put('/identity', body: {
      'personality': personality,
      if (values != null) 'values': values,
      if (strengths != null) 'strengths': strengths,
      if (weaknesses != null) 'weaknesses': weaknesses,
      'purpose': purpose,
      'thisYearGoal': thisYearGoal,
      'bigPicture': bigPicture,
      'lifeVision': lifeVision,
    });
    return Identity.fromJson(data is Json ? data : null);
  }

  // ---- Behavior ----
  Future<List<BehaviorLog>> behaviorLogs({String? eventType}) async {
    final data = await _api.get('/behavior', query: {'eventType': eventType});
    return (data as List).map((e) => BehaviorLog.fromJson(e as Json)).toList();
  }

  Future<void> recordBehavior(String eventType,
      {Map<String, dynamic>? metadata}) {
    return _api.post('/behavior', body: {
      'eventType': eventType,
      if (metadata != null) 'metadata': metadata,
    });
  }

  // ---- Knowledge graph ----
  Future<GraphData> graph() async {
    final data = await _api.get('/graph');
    return GraphData.fromJson(data as Json);
  }

  // ---- Settings ----
  Future<UserSettings> settings() async {
    final data = await _api.get('/settings');
    return UserSettings.fromJson(data as Json);
  }

  Future<UserSettings> updateSettings(
      {String? vibe,
      String? accent,
      String? font,
      String? startTab,
      List<String>? enabledModules}) async {
    final data = await _api.patch('/settings', body: {
      if (vibe != null) 'vibe': vibe,
      if (accent != null) 'accent': accent,
      if (font != null) 'font': font,
      if (startTab != null) 'startTab': startTab,
      if (enabledModules != null) 'enabledModules': enabledModules,
    });
    return UserSettings.fromJson(data as Json);
  }

  // ---- Getting to know the person (ADR 0034): one short question at a time, no AI ----
  Future<KnowCardData> knowNext() async => KnowCardData.fromJson(await _api.get('/know') as Json);

  Future<KnowReply> knowAnswer(String id, {String? answer, bool skip = false}) async =>
      KnowReply.fromJson(await _api.post('/know', body: {'id': id, if (answer != null) 'answer': answer, if (skip) 'skip': true}) as Json);

  // ---- How Ally works for this person (ADR 0028) ----
  /// What Ally leads with and how direct it is; the server's defaults are ALL and BALANCED.
  Future<({String focus, String directness})> allyPreferences() async {
    final data = await _api.get('/settings');
    final m = data is Map ? data : const {};
    return (focus: (m['focus'] as String?) ?? 'ALL', directness: (m['directness'] as String?) ?? 'BALANCED');
  }

  Future<void> saveAllyPreferences({String? focus, String? directness}) =>
      _api.patch('/settings', body: {
        if (focus != null) 'focus': focus,
        if (directness != null) 'directness': directness,
      });

  // ---- Focus sessions ----
  /// [label] is a display-only title (e.g. the task's title) persisted
  /// locally so the home-screen widget can show "Focusing: <label>" without
  /// an extra round trip.
  Future<String> startFocus(
      {String? taskId, String? habitId, String? label}) async {
    final data = await _api.post('/focus', body: {
      'startedAt': DateTime.now().toIso8601String(),
      if (taskId != null) 'taskId': taskId,
      if (habitId != null) 'habitId': habitId,
    });
    final id = asString((data as Json)['id']);
    await _focusStore.start(id, label: label);
    await WidgetSyncService.instance?.pushFocusState(active: true, label: label);
    return id;
  }

  Future<void> stopFocus(String id) async {
    await _api.patch('/focus/$id/stop', body: {
      'endedAt': DateTime.now().toIso8601String(),
    });
    await _focusStore.clear();
    await WidgetSyncService.instance?.pushFocusState(active: false);
  }

  // ---- Library (document ingest + RAG Q&A + action extraction) ----
  Future<List<LibraryDocument>> documents() async {
    final data = await _api.get('/documents');
    return (data as List)
        .map((e) => LibraryDocument.fromJson(Json.from(e as Map)))
        .toList();
  }

  Future<LibraryDocument> createDocument({
    String? title,
    required String text,
  }) async {
    final data = await _api.post('/documents', body: {
      if (title != null && title.isNotEmpty) 'title': title,
      'text': text,
    });
    return LibraryDocument.fromJson(data as Json);
  }

  Future<LibraryDocument> document(String id) async {
    final data = await _api.get('/documents/$id');
    return LibraryDocument.fromJson(data as Json);
  }

  Future<void> deleteDocument(String id) => _api.delete('/documents/$id');

  Future<AskResult> askLibrary(String question, {String? documentId}) async {
    final data = await _api.post('/documents/ask', body: {
      'question': question,
      if (documentId != null) 'documentId': documentId,
    });
    return AskResult.fromJson(data as Json);
  }

  Future<List<DocumentSuggestion>> extractActions(String documentId) async {
    final data = await _api.post('/documents/$documentId/extract');
    return (data as List)
        .map((e) => DocumentSuggestion.fromJson(Json.from(e as Map)))
        .toList();
  }

  Future<List<DocumentSuggestion>> suggestions(String documentId) async {
    final data = await _api.get('/documents/$documentId/suggestions');
    return (data as List)
        .map((e) => DocumentSuggestion.fromJson(Json.from(e as Map)))
        .toList();
  }

  Future<DocumentSuggestion> acceptSuggestion(
    String id, {
    String? areaId,
    String? priority,
  }) async {
    final data = await _api.post('/documents/suggestions/$id/accept', body: {
      if (areaId != null) 'areaId': areaId,
      if (priority != null) 'priority': priority,
    });
    return DocumentSuggestion.fromJson(data as Json);
  }

  Future<void> dismissSuggestion(String id) =>
      _api.post('/documents/suggestions/$id/dismiss');

  // ---- Onboarding (cold-start setup) ----
  /// Turns a few sentences about the user's life into a proposed starter
  /// setup — Areas plus Goals/Habits/Tasks under them. Stateless on the
  /// server; nothing is created until the caller submits the individual
  /// createArea/createGoal/createHabit/createTask calls itself.
  Future<OnboardingExtraction> extractOnboarding(String text) async {
    final data = await _api.post('/onboarding/extract', body: {'text': text});
    return OnboardingExtraction.fromJson(data as Json);
  }

  // ---- Give Ally anything (general memory) ----

  /// A few words or a document → items to check. Nothing is saved.
  Future<Json> understandGiven(String text) async => (await _api.post('/entries/understand', body: {'text': text})) as Json;

  /// The checked items, with the text as given and one Undo.
  Future<Json> saveGiven(String text, List<Json> items) async => (await _api.post('/entries/save', body: {'text': text, 'items': items})) as Json;

  Future<List<Json>> keptEntries() async => (((await _api.get('/entries')) as Json)['entries'] as List).whereType<Json>().toList();

  /// Returns the Undo id.
  Future<String?> removeEntry(String id) async => ((await _api.delete('/entries/$id')) as Json?)?['activityId'] as String?;


  /// Today's planned things from what they gave, and the line about now.
  Future<Json> ownToday() async => (await _api.get('/entries/today')) as Json;

  /// One of them was done: kept as something that happened. Returns the Undo id.
  /// The same, with a new best when it is one: {activityId, best}.
  Future<Json> keepDone(String title, String? topic) async => ((await _api.post('/entries/done', body: {'title': title, 'topic': topic})) as Json?) ?? const {};

  Future<String?> markPlanDone(String title, String? topic) async => ((await _api.post('/entries/done', body: {'title': title, 'topic': topic})) as Json?)?['activityId'] as String?;


  /// For the doing-it screen: the last time they did [about] and where they
  /// stopped. Returns {last, stoppedAt}; both null when nothing clearly matches.
  Future<Json> lastFor(String about) async => (await _api.get('/entries/last', query: {'about': about})) as Json;

  /// "Where I stopped", kept for next time. Returns the Undo id.
  Future<String?> keepStopped(String about, String note, {String? topic}) async =>
      ((await _api.post('/entries/stopped', body: {'about': about, 'note': note, 'topic': topic})) as Json?)?['activityId'] as String?;

  // ---- A new day in one sentence ----

  /// What the new day would be, with the honest check. Nothing saved.
  Future<Json> proposeRoutine(String text) async => (await _api.post('/life/routine/propose', body: {'text': text})) as Json;

  /// "Use this": today's times (or the first step) and the planned things, one Undo.
  Future<Json> applyRoutine({required String text, required String wake, required String lightsOut, required List<Json> items}) async =>
      (await _api.post('/life/routine/apply', body: {'text': text, 'wake': wake, 'lightsOut': lightsOut, 'items': items})) as Json;

  // ---- Your life on one page (GET /life) ----

  /// Vision, areas, trying, rules, ideas, wins, and what to ask once.
  Future<Json> life() async => (await _api.get('/life')) as Json;

  String? _undo(Object? r) => r is Json ? r['activityId'] as String? : null;

  Future<String?> setVision(String text) async => _undo(await _api.put('/life/vision', body: {'text': text}));

  /// Up to three small things to try from what they give. Nothing saved.
  Future<Json> proposeTries(String text) async => (await _api.post('/life/try/propose', body: {'text': text})) as Json;

  Future<String?> startTry(String title, {String? from, String? topic}) async =>
      _undo(await _api.post('/life/try', body: {'title': title, 'from': from, 'topic': topic}));

  /// [choice] KEEP | CHANGE | DROP. Returns {message, activityId}.
  Future<Json> decideTry(String id, String choice, {String? title}) async =>
      (await _api.post('/life/try/$id/decide', body: {'choice': choice, 'title': title})) as Json;

  Future<String?> keepRule(String title, {String? topic}) async => _undo(await _api.post('/life/rule', body: {'title': title, 'topic': topic}));

  Future<Json> parkIdea(String title, {String? topic}) async => (await _api.post('/life/idea', body: {'title': title, 'topic': topic})) as Json;

  /// [action] LATER | STEP | LET_GO.
  Future<Json> ideaAction(String id, String action) async => (await _api.post('/life/idea/$id', body: {'action': action})) as Json;

  Future<String?> keepWin(String title, {String? topic}) async => _undo(await _api.post('/life/win', body: {'title': title, 'topic': topic}));

  /// [choice] KEEP | REST | LET_GO.
  Future<Json> stillWant(String goalId, String choice) async => (await _api.post('/life/still-want/$goalId', body: {'choice': choice})) as Json;

  Future<Json> fadeHabit(String habitId) async => (await _api.post('/life/fade/$habitId')) as Json;

  /// A new routine that found little room (RC7): KEEP | LET_GO.
  Future<Json> rareRoutine(String habitId, String choice) async =>
      (await _api.post('/life/rare/$habitId', body: {'choice': choice})) as Json;

  Future<Json> lighterWeek() async => (await _api.post('/life/lighter')) as Json;

  /// The free-time message after "Low / Okay / Good": one thing that fits, or rest.
  /// [index] walks "Something else".
  Future<Json> freePick(String energy, {int index = 0}) async =>
      (await _api.get('/now/free-pick', query: {'energy': energy, 'index': '$index'})) as Json;

  /// The words in a PDF or photo, to check before they are read. Returns {text, cut}.
  Future<Json> readGivenFile(String path, {required String filename, required String mimeType}) async {
    final parts = mimeType.split('/');
    final form = FormData.fromMap({'file': await MultipartFile.fromFile(path, filename: filename, contentType: DioMediaType(parts.first, parts.last))});
    return (await _api.post('/entries/read-file', body: form)) as Json;
  }

}
