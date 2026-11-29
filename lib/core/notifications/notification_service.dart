import 'dart:async';
import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../features/firstrun/setup_store.dart';
import '../../data/models/chat.dart';
import '../../data/models/habit.dart';
import '../../data/models/tonight.dart';
import '../../data/repositories/life_repository.dart';
import '../api/api_client.dart' show QueuedOfflineException;
import '../api/pending_talk.dart';
import '../api/api_exception.dart';
import '../di/service_locator.dart';
import 'package:ally_device/ally_device.dart';

import '../life/alarm.dart' show openAlarm;
import '../life/calendar.dart';
import '../life/late_alarm.dart';
import '../life/morning_shape.dart';
import 'moment_backoff.dart';
import 'moment_tuning.dart';

/// "Start 2 min" on the free-time message: what to start, for Today to open.
/// Holds the message's payload ({s, id, t, m, c, top, min, sm, a}) until used.
final freeStartRequest = ValueNotifier<Map<String, dynamic>?>(null);

/// Sets kept from the lock-screen card while the app is open, for the doing-it screen.
final sessionSets = ValueNotifier<int>(0);

/// Local notifications: daily habit reminders, and the guide's nightly nudge
/// ("tonight, one thing") which can be answered from the notification itself.
class NotificationService {
  static final NotificationService instance = NotificationService._();
  NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Fires after the user answers the nudge while the app is running, so the
  /// Tonight screen can refresh.
  final _answered = StreamController<void>.broadcast();
  Stream<void> get answered => _answered.stream;

  /// A notification was tapped while the app runs: its payload kind
  /// (WEEKLY_REVIEW opens the week in chat; anything else opens Now).
  final _opened = StreamController<String>.broadcast();
  Stream<String> get opened => _opened.stream;

  static const nightlyId = 9000;
  static const morningId = 9001;
  static const prepId = 9002;
  static const testId = 9003;

  /// The card while something they started is running (plan L5, the general session card).
  static const sessionId = 9004;

  /// Still on the phone late with an alarm set (late_alarm.dart, WK6): once a night.
  static const lateAlarmId = 9005;
  static const _prefsLateAlarm = 'ally_late_alarm_v1';

  /// What Ally says on its own (ADR 0027): briefing, slot nudges, wrap-up,
  /// Sunday review. 9100-9119, rescheduled whole from the server's agenda.
  static const agendaBase = 9100;
  static const _agendaSlots = 20;
  static bool isAgendaId(int id) => id >= agendaBase && id < agendaBase + _agendaSlots;
  static const _prefsLevel = 'ally_proactivity';

  /// The new look's neutral, readable on light and dark notification shades.
  /// (Marigold stays for free time inside the app.)
  static const _tint = Color(0xFF6B7080);

  static const _agendaChannel = AndroidNotificationDetails(
    'ally_proactive',
    'From Ally',
    color: _tint,
    channelDescription: 'When your free time starts, and things you asked to be told about',
    importance: Importance.high,
    priority: Priority.high,
    styleInformation: BigTextStyleInformation(''),
  );

  /// Android lets an app hold about 500 alarms; stay well under it.
  static const _maxReminderAlarms = 300;

  /// Exact alarms fire on the minute; inexact ones can be held back by an hour
  /// or more when the phone is idle (and longer on Samsung). Exact needs the
  /// person's OK on Android 12+, so this is checked before every sync.
  bool _exact = false;
  AndroidScheduleMode get _mode =>
      _exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  static const _prefsPaused = 'ally_paused';
  static const _nightlyCategory = 'tonight';
  static const _prefsTime = 'guide_nightly_time';
  static const _prefsMorning = 'guide_morning_time';

  /// Only a starting point for the time picker. Each person chooses their
  /// own time in setup; nothing is scheduled until they do.
  static const suggestedNightlyTime = '21:30';

  static const _channel = AndroidNotificationDetails(
    'habit_reminders',
    'Habit reminders',
    color: _tint,
    channelDescription: 'Daily reminders to log your habits',
    importance: Importance.high,
    priority: Priority.high,
  );

  static AndroidNotificationDetails _nightlyChannel({required bool withActions}) =>
      AndroidNotificationDetails(
        'guide_nightly',
        'Tonight, one thing',
        color: _tint,
        channelDescription: "The guide's nightly nudge",
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: const BigTextStyleInformation(''),
        actions: withActions
            ? const [
                AndroidNotificationAction('DONE', 'Done'),
                AndroidNotificationAction('MINIMUM', 'Did the minimum'),
                AndroidNotificationAction(
                  'SKIPPED',
                  'Not tonight',
                  inputs: [AndroidNotificationActionInput(label: 'What got in the way?')],
                ),
              ]
            : null,
      );

  /// Startup no longer waits for this (main.dart runs it after `runApp`), so
  /// anything that schedules early waits here instead of being skipped.
  Future<void>? _starting;

  Future<void> init() => _starting ??= _init();

  /// True once the plugin is set up; waits for a start that is still running.
  Future<bool> _whenReady() async {
    if (_ready) return true;
    final starting = _starting;
    if (starting == null) return false;
    try {
      await starting.timeout(const Duration(seconds: 10));
    } catch (_) {}
    return _ready;
  }

  Future<void> _init() async {
    if (_ready || kIsWeb) return;
    tz.initializeTimeZones();
    // Anchor tz.local to the device zone so daily reminders fire at the user's
    // local wall-clock time (without this tz.local defaults to UTC).
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      if (name.isNotEmpty) tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      // Leave tz.local at its default if the lookup fails.
    }
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    final ios = DarwinInitializationSettings(notificationCategories: [
      DarwinNotificationCategory(_nightlyCategory, actions: [
        DarwinNotificationAction.plain('DONE', 'Done'),
        DarwinNotificationAction.plain('MINIMUM', 'Did the minimum'),
        DarwinNotificationAction.text('SKIPPED', 'Not tonight',
            buttonTitle: 'Send', placeholder: 'What got in the way?'),
      ]),
    ]);
    await _plugin.initialize(
      InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: _onResponse,
      onDidReceiveBackgroundNotificationResponse: nightlyNotificationBackground,
    );
    _ready = true;
    await refreshExactMode();
  }

  /// Every scheduled notification goes (signing out: the next account starts clean).
  Future<void> cancelAll() async {
    if (kIsWeb || !await _whenReady()) return;
    await _plugin.cancelAll();
  }

  /// Whether reminders can fire at the exact minute (Android 12+ asks).
  Future<bool> canScheduleExact() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await _android?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return false;
    }
  }

  Future<void> refreshExactMode() async => _exact = await canScheduleExact();

  /// Opens Android's "Alarms & reminders" page for Ally.
  Future<void> requestExact() async {
    await _android?.requestExactAlarmsPermission();
    await refreshExactMode();
  }

  /// Whether the phone lets Ally show notifications at all.
  Future<bool> notificationsAllowed() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await _android?.areNotificationsEnabled() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// How many reminder notifications are waiting on this phone right now.
  Future<int> pendingReminderCount() async {
    if (kIsWeb || !await _whenReady()) return 0;
    return (await _plugin.pendingNotificationRequests()).where((p) => (p.id & 0x40000000) != 0).length;
  }

  /// "Send me a test reminder": one notification a minute from now, scheduled
  /// exactly like a real reminder, so the person can see reminders work.
  Future<DateTime?> sendTestReminder() async {
    if (kIsWeb || !await _whenReady()) return null;
    await refreshExactMode();
    final at = DateTime.now().add(const Duration(minutes: 1));
    await _schedule(testId, 'Test reminder', 'Reminders are working. This one was set a minute ago.', at);
    return at;
  }

  Future<void> requestPermission() async {
    if (!await _whenReady()) return;
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Re-syncs all habit reminders: cancels existing ones and reschedules from
  /// the current habit list. Never touches the nightly nudge.
  Future<void> syncHabitReminders(List<Habit> habits) async {
    if (kIsWeb || !await _whenReady()) return;
    for (final p in await _plugin.pendingNotificationRequests()) {
      final isReminder = (p.id & 0x40000000) != 0;
      if (p.id != nightlyId && p.id != morningId && p.id != prepId && p.id != testId && !isAgendaId(p.id) && !isReminder) await _plugin.cancel(p.id);
    }
    await _plugin.cancel(prepId);
    // Sick / travelling / on holiday: no habit or prep prompts at all.
    if (await isPaused()) return;
    await _schedulePrep(habits);
    for (final h in habits) {
      final t = _parseTime(h.reminderTime);
      // A habit that has become automatic no longer gets reminders.
      if (t == null || !h.isActive || h.stage == 'AUTOMATIC') continue;
      final counts = h.habitType.toUpperCase() == 'COUNT';
      await _scheduleDaily(
        id: h.id.hashCode & 0x3fffffff, // below the reminder id range
        title: h.title,
        body: counts ? 'Tap +1 each time, right from here.' : 'Time to log this habit.',
        hour: t.$1,
        minute: t.$2,
        // A count habit's reminder carries a +1 button: no need to open the app.
        plusOneFor: counts ? h.id : null,
      );
    }
  }

  /// Sick, travel and holiday mode: Ally sends nothing it started itself.
  Future<bool> isPaused() async => (await _readPref(_prefsPaused)) == '1';

  Future<void> setPaused(bool paused) async {
    await _writePref(_prefsPaused, paused ? '1' : null);
    if (paused) {
      await _plugin.cancel(prepId);
      await _plugin.cancel(nightlyId);
      await _plugin.cancel(morningId);
      for (var i = 0; i < _agendaSlots; i++) {
        await _plugin.cancel(agendaBase + i);
      }
    }
  }

  // Quiet hours: nothing Ally starts lands between 22:30 and 07:00.
  static bool _quiet(int hour, int minute) {
    final m = hour * 60 + minute;
    return m >= 22 * 60 + 30 || m < 7 * 60;
  }

  /// One combined evening prep notification ("soak the oats; pack the gym
  /// bag") at the earliest prep time. One notification for all preps is the
  /// notification budget (nightly + morning + prep = at most 3 a day that
  /// Ally starts). Reminders you asked for are not part of that budget.
  Future<void> _schedulePrep(List<Habit> habits) async {
    final due = <(int, int, String)>[];
    for (final h in habits) {
      final t = _parseTime(h.prepTime);
      final what = h.prepareAhead?.trim();
      if (t == null || !h.isActive || h.stage == 'AUTOMATIC' || what == null || what.isEmpty || _quiet(t.$1, t.$2)) continue;
      due.add((t.$1, t.$2, what));
    }
    if (due.isEmpty) return;
    due.sort((a, b) => (a.$1 * 60 + a.$2).compareTo(b.$1 * 60 + b.$2));
    await _scheduleDaily(
      id: prepId,
      title: 'Prep for tomorrow',
      body: due.map((d) => d.$3).toSet().join('; '),
      hour: due.first.$1,
      minute: due.first.$2,
    );
  }

  // ---- Reminders the person asked for in chat ----

  static int _reminderNotifId(String id) => 0x40000000 | (id.hashCode & 0x3fffffff);

  // The closing nudge of a time window ("between 5 and 7" → again at 6:45).
  static int _windowNotifId(String id) => 0x40000000 | ((id.hashCode ^ 0x2a5a5a5) & 0x3fffffff);

  static const _windowWarnBefore = Duration(minutes: 15);

  static const _reminderDetails = NotificationDetails(
    android: AndroidNotificationDetails('reminders', 'Reminders',
        color: _tint,
        channelDescription: 'Reminders you asked for',
        importance: Importance.high,
        priority: Priority.high),
    iOS: DarwinNotificationDetails(),
  );

  // A reminder you can answer from the notification: Done (and for the
  // follow-up, In 1 hour / Tomorrow).
  static NotificationDetails _answerable({required bool followUp}) => NotificationDetails(
        android: AndroidNotificationDetails('reminders', 'Reminders',
            color: _tint,
            channelDescription: 'Reminders you asked for',
            importance: Importance.high,
            priority: Priority.high,
            actions: [
              const AndroidNotificationAction('FU_DONE', 'Done'),
              if (followUp) const AndroidNotificationAction('FU_HOUR', 'In 1 hour'),
              if (followUp) const AndroidNotificationAction('FU_TOMORROW', 'Tomorrow'),
            ]),
        iOS: const DarwinNotificationDetails(),
      );

  Future<void> _schedule(int id, String title, String text, DateTime at, {NotificationDetails? details, String? payload}) => _plugin.zonedSchedule(
        id,
        title,
        text,
        tz.TZDateTime.from(at, tz.local),
        details ?? _reminderDetails,
        payload: payload,
        androidScheduleMode: _mode,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );

  // "Did you call mom?" 30 minutes after a reminder nobody answered.
  static int _followUpNotifId(String id) => 0x40000000 | ((id.hashCode ^ 0x5bd1e995) & 0x3fffffff);
  static const _followUpAfter = Duration(minutes: 30);

  static String _reminderPayload(String kind, String id, String text, DateTime at) =>
      jsonEncode({'k': kind, 'id': id, 't': text, 'at': at.toUtc().toIso8601String()});

  Future<bool> _followUpsOn() async => ((await _readPref(_prefsLevel)) ?? 'NORMAL') == 'NORMAL';

  // The 2nd, 3rd… upcoming time of a repeating reminder (the 1st uses _reminderNotifId).
  static int _occurrenceNotifId(String id, int i) => 0x40000000 | ((id.hashCode * 31 + i * 7919) & 0x3fffffff);

  static List<int> _idsFor(Reminder r, int times) => [
        _reminderNotifId(r.id),
        _windowNotifId(r.id),
        _followUpNotifId(r.id),
        for (var i = 1; i < times; i++) _occurrenceNotifId(r.id, i),
      ];

  /// A reminder notifies at [at]. With a [windowEnd] ("sometime between 5 and
  /// 7") it also notifies shortly before the window closes. A repeating
  /// reminder goes through [syncReminders], which schedules its next times
  /// whether or not the last one was ticked.
  Future<void> scheduleReminder(String id, String text, DateTime at, {DateTime? windowEnd, List<DateTime> later = const []}) async {
    if (kIsWeb || !await _whenReady()) return;
    final now = DateTime.now();
    if (at.isAfter(now)) {
      await _schedule(_reminderNotifId(id), 'Reminder', text, at,
          details: _answerable(followUp: false), payload: _reminderPayload('REMINDER', id, text, at));
    }
    // One follow-up for the next time, only at Normal (Quieter and Silent: just the reminder).
    final follow = at.add(_followUpAfter);
    if (windowEnd == null && follow.isAfter(now) && await _followUpsOn()) {
      await _schedule(_followUpNotifId(id), 'Did you do it?', text, follow,
          details: _answerable(followUp: true), payload: _reminderPayload('FOLLOWUP', id, text, at));
    } else {
      await _plugin.cancel(_followUpNotifId(id));
    }
    for (var i = 0; i < later.length; i++) {
      if (later[i].isAfter(now)) await _schedule(_occurrenceNotifId(id, i + 1), 'Reminder', text, later[i]);
    }
    if (windowEnd != null) {
      final warn = windowEnd.subtract(_windowWarnBefore);
      final when = warn.isAfter(at) ? warn : windowEnd;
      if (when.isAfter(now)) {
        await _schedule(_windowNotifId(id), 'Still open until ${DateFormat('h:mm a').format(windowEnd)}', text, when);
      }
    }
  }

  Future<void> cancelReminder(String id) async {
    await _plugin.cancel(_reminderNotifId(id));
    await _plugin.cancel(_followUpNotifId(id));
    await _plugin.cancel(_windowNotifId(id));
    for (var i = 1; i < 7; i++) {
      await _plugin.cancel(_occurrenceNotifId(id, i));
    }
  }

  /// Makes the phone match the server: schedules every upcoming reminder
  /// (same id → same notification) and cancels ones that no longer exist
  /// (done, undone, or deleted on another device).
  Future<void> syncReminders(List<Reminder> reminders) async {
    if (kIsWeb || !await _whenReady()) return;
    await refreshExactMode();
    // With many reminders, fewer upcoming times each, to stay under the alarm limit.
    final times = reminders.isEmpty ? 7 : (_maxReminderAlarms ~/ reminders.length).clamp(1, 7);
    final keep = {for (final r in reminders) ..._idsFor(r, times)};
    for (final p in await _plugin.pendingNotificationRequests()) {
      if ((p.id & 0x40000000) != 0 && !keep.contains(p.id)) await _plugin.cancel(p.id);
    }
    for (final r in reminders) {
      final list = r.occurrences.take(times).toList();
      await scheduleReminder(r.id, r.text, list.isEmpty ? r.remindAt : list.first,
          windowEnd: r.windowEnd, later: list.skip(1).toList());
    }
  }

  // ---- Nightly nudge ----

  /// The person's own free-time slot, or null before they've chosen one.
  Future<String?> nightlyTime() => _readPref(_prefsTime);

  /// Optional morning heads-up ("tonight's one thing is…"), null when off.
  Future<String?> morningTime() => _readPref(_prefsMorning);

  /// Null turns the nightly nudge off. Nudges are opt-in: nothing is ever
  /// scheduled unless the person set a time here (in setup or by asking in chat).
  Future<void> setNightlyTime(String? hhmm) => _writePref(_prefsTime, hhmm);

  Future<void> setMorningTime(String? hhmm) => _writePref(_prefsMorning, hhmm);

  Future<String?> _readPref(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writePref(String key, String? value) async {
    final prefs = await SharedPreferences.getInstance();
    value == null ? await prefs.remove(key) : await prefs.setString(key, value);
  }

  /// Schedules the next nudge from tonight's state. A pending pick goes out
  /// at the nightly time with its title and answer buttons; once answered
  /// (or with nothing picked yet), tomorrow gets a plain "it's ready" nudge
  /// that opens the app, where the next pick is made.
  Future<void> scheduleNightly(Tonight tonight) async {
    // Replaced by the agenda's briefing and wrap-up (ADR 0027): the person's
    // nightly time is now the wrap-up time. Old nudges are cleared.
    if (kIsWeb || !await _whenReady()) return;
    await _plugin.cancel(nightlyId);
    await _plugin.cancel(morningId);
  }

  // ---- What Ally says on its own (ADR 0027) ----

  /// Schedules the server's agenda as local notifications (replacing the
  /// last one). Works offline once fetched; refreshed on open, after changes,
  /// and hourly in the background.
  Future<void> syncAgenda(Map<String, dynamic> agenda) async {
    if (kIsWeb || !await _whenReady()) return;
    await _writePref(_prefsLevel, agenda['level']?.toString() ?? 'NORMAL');
    for (var i = 0; i < _agendaSlots; i++) {
      await _plugin.cancel(agendaBase + i);
    }
    await _plugin.cancel(nightlyId);
    await _plugin.cancel(morningId);
    if (await isPaused()) return;
    final now = DateTime.now();
    // Switched off on "When Ally speaks up": not scheduled.
    final moments = await SetupStore.moments();
    // Backing off (moment_backoff.dart): what wasn't answered counts as ignored.
    final backoff = await MomentBackoff.load();
    backoff.settle(now);
    // Small comparisons (moment_tuning.dart): keep a version once each has had its chance.
    final kept = await MomentTuning.kept();
    for (final c in comparisons) {
      if (kept[c.key] != null) continue;
      final best = MomentTuning.decide(c, backoff.of(c.kind));
      if (best != null) kept[c.key] = best;
    }
    await MomentTuning.keep(kept);
    final quiet = await QuietTimes.load();
    // Last night and the battery (morning_shape.dart): the morning follows the real
    // night, and nothing unasked comes on low battery or battery saver.
    final events = await AllyDevice.screenEvents(hours: 20);
    final night = events == null ? null : lastNight(events, now);
    final holdNow = holdUnasked(await AllyDevice.battery());
    await _maybeLateAlarm(now, events);
    // The phone's calendar, read only (OF7, OF12, LN8): meetings for the next day and a half.
    final cal = await AllyDevice.calendarEvents(now, now.add(const Duration(hours: 36))) ?? const <CalEvent>[];
    await _rulesBeforeEvents(now, cal);
    var slot = 0;
    for (final raw in (agenda['items'] as List? ?? const [])) {
      if (raw is! Map || slot >= _agendaSlots || !SetupStore.allows(moments, '${raw['kind']}')) continue;
      final kind = '${raw['kind']}';
      final given = DateTime.tryParse('${raw['at']}')?.toLocal();
      if (given == null) continue;
      // The version this week runs, for the message it changes.
      int? version;
      for (final c in comparisons) {
        if (c.kind == kind) version = MomentTuning.versionFor(c, MomentTuning.weekNo(given), kept);
      }
      // A free-time message may wait a little (a comparison); none comes inside a quiet time.
      var at = QuietTimes.shift(kind == 'FREE' && version != null ? given.add(Duration(minutes: version)) : given, quiet);
      var title = '${raw['title']}', body = '${raw['body']}';
      // Inside a meeting: just after it (OF12). A doctor's plan keeps its time (LC6).
      if (!body.startsWith('As your doctor gave it')) at = afterMeetings(at, cal);
      if (kind == 'MORNING') {
        final shaped = shapeMorning(planned: at, title: title, body: body, night: night, now: now);
        at = shaped.at;
        title = shaped.title;
        body = shaped.body;
        // A late wake (RC5): this morning's plans move to the evening, once a day, then the day is fetched again.
        if (shaped.kind == MorningKind.late) {
          final moved = await _moveMorningOnce(now);
          if (moved != null) {
            body = '${body.split('\n').first}\n$moved';
            _resyncSoon = true;
          }
        }
      }
      if (!at.isAfter(now)) continue;
      // Low battery: what's unasked in the next 90 minutes waits for the next check.
      if (holdNow && MomentBackoff.unasked.contains(kind) && at.difference(now) < const Duration(minutes: 90)) continue;
      final day = MomentBackoff.dayOf(at);
      // The morning message with fewer lines, when that version runs.
      if (kind == 'MORNING' && version != null) {
        body = body.split('\n').take(version).join('\n');
      }
      var stoppedNote = false;
      if (MomentBackoff.unasked.contains(kind)) {
        backoff.unschedule(kind, day, now);
        final already = backoff.of(kind).where((r) => r.day == day).firstOrNull;
        // Already answered or decided for that day: keep it as it was.
        if (already?.outcome == MomentOutcome.answered || already?.outcome == MomentOutcome.skipped) continue;
        // The same evening of the week ignored three times running (FR5): that day stops, said once.
        final ctx = MomentBackoff.contextKey(kind, day);
        if (kind == 'FREE' && (backoff.stopped.contains(ctx) || MomentBackoff.contextStops(backoff.of(kind), day))) {
          if (backoff.told.contains(ctx)) continue;
          backoff.stopped.add(ctx);
          backoff.told.add(ctx);
          title = 'Ally';
          body = MomentBackoff.contextLine(day);
          stoppedNote = true;
        } else {
          switch (MomentBackoff.plan(backoff.of(kind), stopped: backoff.stopped.contains(kind), told: backoff.told.contains(kind))) {
            case MomentPlan.off:
              continue;
            case MomentPlan.skip:
              backoff.mark(kind, day, MomentOutcome.skipped);
              continue;
            case MomentPlan.tellStopped:
              // Said once, at the time the message would have come.
              backoff.stopped.add(kind);
              backoff.told.add(kind);
              title = 'Ally';
              body = MomentBackoff.stoppedLine(kind);
              stoppedNote = true;
            case MomentPlan.send:
              // Ignored last time (WK9): the morning comes as one line, before any quiet day or stop.
              if (kind == 'MORNING' && MomentBackoff.ignoredInARow(backoff.of(kind)) >= 1) body = body.split('\n').first;
              backoff.mark(kind, day, MomentOutcome.scheduled, at: at, version: version);
          }
        }
      }
      final actions = <AndroidNotificationAction>[
        if (!stoppedNote)
        for (final a in (raw['actions'] as List? ?? const []))
          if (a is Map && a['id'] == 'DONE')
            const AndroidNotificationAction('AG_DONE', 'Done')
          else if (a is Map && a['id'] == 'SKIP')
            const AndroidNotificationAction('AG_SKIP', 'Later')
          else if (a is Map && a['id'] == 'MOVE_LEFT')
            const AndroidNotificationAction('AG_MOVE', 'Move to tomorrow')
          // Free time asks the energy first; the answer brings one thing (GET /now/free-pick).
          else if (a is Map && const {'LOW', 'OKAY', 'GOOD'}.contains(a['id']))
            AndroidNotificationAction('AG_E_${a['id']}', '${a['label'] ?? a['id']}')
          // On a work day: "Still at work", tried once more later.
          else if (a is Map && a['id'] == 'BUSY')
            const AndroidNotificationAction('AG_BUSY', 'Still at work'),
        // Done / Later / Smaller on a nudge for something planned (ALLY.md 5.2 #23).
        if (!stoppedNote && raw['sourceId'] != null && const {'TASK', 'HABIT', 'PROJECT'}.contains('${raw['sourceType']}') &&
            (raw['actions'] as List? ?? const []).any((a) => a is Map && a['id'] == 'DONE'))
          const AndroidNotificationAction('AG_SMALL', 'Smaller'),
      ];
      // Running late: "Just water" in one tap (MO3).
      if (!stoppedNote && kind == 'MORNING' && !title.startsWith('Today:')) actions.add(const AndroidNotificationAction('AG_LATE', 'Running late'));
      // Less typing: answer the morning and due messages in words, right there.
      if (!stoppedNote && kind != 'FREE' && actions.length < 3) actions.add(_tellAction);
      await _schedule(
        agendaBase + slot,
        title,
        body,
        at,
        details: NotificationDetails(
          android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
              color: _tint,
              channelDescription: _agendaChannel.channelDescription,
              importance: Importance.high,
              priority: Priority.high,
              styleInformation: const BigTextStyleInformation(''),
              // Plan names stay off a lock screen set to hide sensitive content.
              visibility: NotificationVisibility.private,
              actions: actions.isEmpty ? null : actions),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: jsonEncode({
          'k': stoppedNote ? 'NOTE' : raw['kind'],
          'd': day,
          if (raw['sourceType'] != null) 's': raw['sourceType'],
          if (raw['sourceId'] != null) 'id': raw['sourceId'],
          if (raw['minutes'] != null) 'm': raw['minutes'],
          if (raw['count'] != null) 'c': raw['count'],
        }),
      );
      slot++;
    }
    await MomentBackoff.save(backoff);
    // The morning's plans moved (RC5): fetch the day again so their old times don't ring.
    if (_resyncSoon) {
      _resyncSoon = false;
      try {
        await syncAgenda(await getIt<LifeRepository>().agenda());
      } catch (_) {}
    }
  }

  /// Rule lines before calendar events (OF7, LN8): ids 9200–9204, each event once.
  static const ruleBase = 9200;
  static const _ruleSlots = 5;
  static const _prefsRulesSent = 'ally_rules_before_sent_v1';

  /// For the next day's events, the rule of theirs that fits comes once, 30 minutes before.
  Future<void> _rulesBeforeEvents(DateTime now, List<CalEvent> cal) async {
    try {
      for (var i = 0; i < _ruleSlots; i++) {
        await _plugin.cancel(ruleBase + i);
      }
      final soon = [
        for (final e in cal)
          if (!e.allDay && e.start.isAfter(now) && e.start.isBefore(now.add(const Duration(hours: 24))) && e.title.trim().length >= 2) e,
      ].take(20).toList();
      if (soon.isEmpty) return;
      final sent = ((await _readPref(_prefsRulesSent)) ?? '').split('\n').where((s) => s.isNotEmpty).toSet();
      final r = await getIt<LifeRepository>().rulesForEvents([for (final e in soon) (title: e.title, at: e.start.toIso8601String())]);
      var slot = 0;
      for (final m in r) {
        if (slot >= _ruleSlots) break;
        final start = DateTime.tryParse(m.at)?.toLocal();
        if (start == null) continue;
        final key = '${m.title}@${m.at}';
        // Already shown for this event: never again.
        if (sent.contains(key) && !start.subtract(const Duration(minutes: 30)).isAfter(now)) continue;
        final at = ruleLineAt(start, now);
        if (at == null) continue;
        final line = ruleLine(event: m.title, start: start, rule: m.rule, items: m.items);
        await _schedule(
          ruleBase + slot,
          line.title,
          line.body,
          at,
          details: NotificationDetails(
            android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
                channelDescription: _agendaChannel.channelDescription,
                color: _tint,
                styleInformation: const BigTextStyleInformation(''),
                // Event names stay off a lock screen set to hide sensitive content.
                visibility: NotificationVisibility.private),
          ),
          payload: jsonEncode({'k': 'RULE'}),
        );
        sent.add(key);
        slot++;
      }
      await _writePref(_prefsRulesSent, sent.toList().reversed.take(60).join('\n'));
    } catch (_) {
      // Never in the way of the rest of the agenda.
    }
  }

  bool _resyncSoon = false;
  static const _prefsMovedMorning = 'ally_morning_moved_v1';

  /// Asks the server once a day to move this morning's plans to the evening. The line to say, or null.
  Future<String?> _moveMorningOnce(DateTime now) async {
    final day = '${now.year}-${now.month}-${now.day}';
    if (await _readPref(_prefsMovedMorning) == day) return null;
    await _writePref(_prefsMovedMorning, day);
    try {
      final r = await getIt<LifeRepository>().moveMorning();
      final m = r['message'];
      return m is String && m.isNotEmpty ? m : null;
    } catch (_) {
      return null;
    }
  }

  /// After midnight, still on the phone, with an alarm that leaves little
  /// sleep: one line, once a night. Never changes the alarm (WK6).
  Future<void> _maybeLateAlarm(DateTime now, List<(DateTime, bool)>? events) async {
    try {
      final night = '${now.year}-${now.month}-${now.day}';
      if (await _readPref(_prefsLateAlarm) == night) return;
      final a = lateAlarm(now: now, alarm: await AllyDevice.nextAlarm(), screenOn: screenOnNow(events, now));
      if (a == null) return;
      await _writePref(_prefsLateAlarm, night);
      await _plugin.show(
        lateAlarmId,
        a.title,
        a.body,
        NotificationDetails(
          android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
              color: _tint,
              channelDescription: _agendaChannel.channelDescription,
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              silent: true,
              visibility: NotificationVisibility.private,
              actions: [
                const AndroidNotificationAction('AL_KEEP', 'Keep'),
                AndroidNotificationAction('AL_LATER', 'Set ${a.later.hour}:${a.later.minute.toString().padLeft(2, '0')}', showsUserInterface: true),
              ]),
        ),
        payload: jsonEncode({'k': 'LATE_ALARM', 'h': a.later.hour, 'm': a.later.minute}),
      );
    } catch (_) {
      // Never in the way of the rest of the agenda.
    }
  }

  /// "Set 8:30" on the late-alarm line: the phone's clock opens with it filled in.
  static void _openLaterAlarm(String? payload) {
    try {
      final p = jsonDecode(payload ?? '{}') as Map;
      final h = p['h'], m = p['m'];
      if (h is int && m is int) openAlarm(h, m).ignore();
    } catch (_) {}
  }

  /// The app was opened by tapping a notification: its kind, once.
  Future<String?> launchKind() async {
    if (kIsWeb || !await _whenReady()) return null;
    final d = await _plugin.getNotificationAppLaunchDetails();
    if (d?.didNotificationLaunchApp != true) return null;
    final r = d!.notificationResponse;
    await _noteAnswered(r?.payload);
    if (r?.actionId == 'AG_START') _requestStart(r!.payload);
    if (r?.actionId == 'AL_LATER') _openLaterAlarm(r!.payload);
    return _kindOf(r?.payload);
  }

  static String? _kindOf(String? payload) {
    if (payload == null || !payload.startsWith('{')) return null;
    try {
      return (jsonDecode(payload) as Map)['k']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// The card on the lock screen while something they started runs: a quiet
  /// timer, last time's numbers, and "Same as last time" to keep one more set.
  /// Only while it runs; it goes when they finish or close (architecture 3.1).
  Future<void> showSession({required String title, required DateTime since, String? last, String? lastTitle, String? topic, int sets = 0}) async {
    if (kIsWeb || !await _whenReady()) return;
    final body = sets > 0
        ? '$sets kept today${lastTitle == null ? '' : ' · $lastTitle'}'
        : last != null
            ? 'Last time, $last'
            : 'Started. Two minutes counts.';
    await _plugin.show(
      sessionId,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails('ally_session', 'While you do something',
            channelDescription: 'A quiet card while something you started is running',
            color: _tint,
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            showWhen: true,
            usesChronometer: true,
            when: since.millisecondsSinceEpoch,
            actions: [
              if (lastTitle != null) const AndroidNotificationAction('SS_SAME', 'Same as last time'),
              const AndroidNotificationAction('SS_OPEN', 'Open', showsUserInterface: true),
            ]),
      ),
      payload: jsonEncode({'k': 'SESSION', 't': title, 'lt': lastTitle, 'l': last, 'top': topic, 'at': since.millisecondsSinceEpoch, 'n': sets}),
    );
  }

  Future<void> cancelSession() async {
    if (kIsWeb || !await _whenReady()) return;
    await _plugin.cancel(sessionId);
  }

  static const _tellAction = AndroidNotificationAction('AG_TELL', 'Tell Ally',
      inputs: [AndroidNotificationActionInput(label: 'Tell Ally anything')], allowGeneratedReplies: false);

  /// A message Ally sent by itself was answered (a button, or a tap): it was useful
  /// enough not to back off from. A free-time pick counts for the free-time message.
  Future<void> _noteAnswered(String? payload) async {
    if (payload == null || !payload.startsWith('{')) return;
    try {
      final p = jsonDecode(payload) as Map;
      final kind = p['k'] == 'PICK' ? 'FREE' : '${p['k']}';
      final day = '${p['d'] ?? MomentBackoff.dayOf(DateTime.now())}';
      await MomentBackoff.answered(kind, day);
    } catch (_) {}
  }

  void _requestStart(String? payload) {
    try {
      freeStartRequest.value = Map<String, dynamic>.from(jsonDecode(payload ?? '{}') as Map);
    } catch (_) {}
  }

  /// Shows one free-time pick in place of the message, with Start / Something else / Rest.
  Future<void> _showPick(int id, String energy, int index, String day) async {
    final j = await getIt<LifeRepository>().freePick(energy, index: index);
    final rest = j['kind'] == 'REST';
    await _plugin.show(
      id,
      '${j['title']}',
      '${j['body']}',
      NotificationDetails(
        android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
            channelDescription: _agendaChannel.channelDescription,
            color: _tint,
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: const BigTextStyleInformation(''),
            timeoutAfter: rest ? 60000 : null,
            actions: rest
                ? null
                : [
                    // Someone to call: no timer, just "Called" (it notes that you spoke).
                    if (j['sourceType'] == 'PERSON')
                      const AndroidNotificationAction('AG_CALLED', 'Called')
                    else
                      const AndroidNotificationAction('AG_START', 'Start 2 min', showsUserInterface: true),
                    if (j['more'] == true) const AndroidNotificationAction('AG_NEXT', 'Something else'),
                    const AndroidNotificationAction('AG_REST', 'Rest'),
                  ]),
      ),
      payload: jsonEncode({
        'k': 'PICK',
        'd': day,
        'e': energy,
        'n': index,
        if (!rest) ...{
          's': j['sourceType'],
          'id': j['sourceId'],
          't': j['title'],
          'm': j['minutes'],
          'c': j['count'],
          'top': j['topic'],
          'min': j['minimum'],
          'sm': j['smaller'],
          'a': j['areaName'],
          'aid': j['areaId'],
        },
      }),
    );
  }

  /// Done / Not now on a slot nudge, Move to tomorrow on the wrap-up, and
  /// Done / In 1 hour / Tomorrow on a reminder. Shared by the foreground
  /// handler and the background isolate. True when it was one of these.
  Future<bool> handleAllyAction(NotificationResponse r) async {
    final action = r.actionId;
    if (action == null || !(action.startsWith('AG_') || action.startsWith('FU_') || action.startsWith('CT_') || action.startsWith('SS_'))) return false;
    Map<String, dynamic> p;
    try {
      p = Map<String, dynamic>.from(jsonDecode(r.payload ?? '{}') as Map);
    } catch (_) {
      return true;
    }
    final repo = getIt<LifeRepository>();
    final id = p['id']?.toString();
    await _noteAnswered(r.payload);
    final day = '${p['d'] ?? MomentBackoff.dayOf(DateTime.now())}';
    try {
      switch (action) {
        case 'AG_E_LOW' || 'AG_E_OKAY' || 'AG_E_GOOD':
          await _showPick(r.id ?? agendaBase, action.substring(5), 0, day);
          return true;
        case 'AG_NEXT':
          await _showPick(r.id ?? agendaBase, '${p['e'] ?? 'OKAY'}', ((p['n'] as num?)?.toInt() ?? 0) + 1, day);
          return true;
        case 'AG_BUSY':
          // Once more in 45 minutes, outside any quiet time, without this button: never a third time.
          final later = QuietTimes.shift(DateTime.now().add(const Duration(minutes: 45)), await QuietTimes.load());
          await _plugin.cancel(r.id ?? agendaBase);
          await _schedule(
            r.id ?? agendaBase,
            'Free now?',
            "How's your energy?",
            later,
            details: NotificationDetails(
              android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
                  channelDescription: _agendaChannel.channelDescription,
                  color: _tint,
                  importance: Importance.high,
                  priority: Priority.high,
                  actions: const [
                    AndroidNotificationAction('AG_E_LOW', 'Low'),
                    AndroidNotificationAction('AG_E_OKAY', 'Okay'),
                    AndroidNotificationAction('AG_E_GOOD', 'Good'),
                  ]),
            ),
            payload: r.payload,
          );
          return true;
        case 'AG_LATE':
          await _plugin.show(
              r.id ?? agendaBase,
              'Just water',
              'Water, and go. The rest can wait; nothing is lost.',
              NotificationDetails(
                  android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
                      channelDescription: _agendaChannel.channelDescription, color: _tint, timeoutAfter: 20000)));
          return true;
        case 'AG_REST':
          // Rest by choice counts in the week story (GY12).
          await repo.restChosen().catchError((_) {});
          await _plugin.show(
              r.id ?? agendaBase,
              'Rest it is',
              'Rest counts too.',
              NotificationDetails(
                  android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
                      channelDescription: _agendaChannel.channelDescription, color: _tint, timeoutAfter: 8000)));
          return true;
        case 'AG_TELL':
          // Words typed on the notification go to Ally like Talk; the answer comes back in place.
          final words = r.input?.trim() ?? '';
          if (words.isEmpty) return true;
          String answer;
          try {
            answer = (await repo.chat(words, const [])).reply;
          } on ApiException catch (e) {
            if (e.statusCode != null && e.statusCode! < 502) rethrow;
            // Offline or the server is down (CP10): kept on the phone, answered when Ally is back.
            await PendingTalk.add(words);
            answer = "Kept. I'll answer when you're back online.";
          }
          await _plugin.show(
            r.id ?? agendaBase,
            'Ally',
            answer,
            NotificationDetails(
              android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
                  channelDescription: _agendaChannel.channelDescription,
                  color: _tint,
                  styleInformation: const BigTextStyleInformation(''),
                  actions: const [_tellAction]),
            ),
            payload: jsonEncode({'k': 'TELL'}),
          );
          return true;
        case 'SS_SAME':
          // One more set, just like last time, without opening the phone.
          final same = '${p['lt'] ?? ''}';
          if (same.isEmpty) return true;
          final kept = await repo.keepDone(same, p['top']?.toString());
          final n = ((p['n'] as num?)?.toInt() ?? 0) + 1;
          // A new best is said once, as its own small line.
          final best = kept['best'] as String?;
          if (best != null) {
            await _plugin.show(sessionId + 1, best, same,
                NotificationDetails(android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName, color: _tint, timeoutAfter: 15000)));
          }
          sessionSets.value = n;
          await showSession(
            title: '${p['t']}',
            since: DateTime.fromMillisecondsSinceEpoch((p['at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
            last: p['l']?.toString(),
            lastTitle: same,
            topic: p['top']?.toString(),
            sets: n,
          );
          return true;
        case 'AG_CALLED':
          if (id != null) await repo.personContacted(id);
          await _plugin.show(
              r.id ?? agendaBase,
              'Nice.',
              'Noted that you spoke.',
              NotificationDetails(
                  android: AndroidNotificationDetails(_agendaChannel.channelId, _agendaChannel.channelName,
                      channelDescription: _agendaChannel.channelDescription, color: _tint, timeoutAfter: 8000)));
          return true;
        case 'AG_START':
          // Opens Ally (showsUserInterface); Today starts it.
          await _plugin.cancel(r.id ?? agendaBase);
          _requestStart(r.payload);
          _opened.add('PICK');
          return true;
        case 'AG_DONE' || 'AG_SKIP':
          if (id == null) return true;
          // One of their own planned things: the id is its words. "Not now" only closes it.
          if ('${p['s']}' == 'ENTRY') {
            if (action == 'AG_DONE') {
              await repo.markPlanDone(id, null);
              await _plugin.show(r.id ?? agendaBase, 'Kept.', id, const NotificationDetails(android: _agendaChannel));
            }
            break;
          }
          await repo.respondNow('${p['s'] ?? 'TASK'}', id, action == 'AG_DONE' ? 'DONE' : 'SKIP',
              minutes: (p['m'] as num?)?.toInt(), count: (p['c'] as num?)?.toInt());
          if (action == 'AG_DONE') {
            await _plugin.show(r.id ?? agendaBase, 'Counted.', 'Nice. The next thing is on Now when you want it.',
                const NotificationDetails(android: _agendaChannel));
          }
        case 'AG_SMALL':
          if (id == null) return true;
          final r2 = await repo.nowAdvice('${p['s'] ?? 'TASK'}', id, 'SMALLER');
          await _plugin.show(r.id ?? agendaBase, 'Made smaller', '${r2['message'] ?? 'The smaller version is ready on Today.'}',
              const NotificationDetails(android: _agendaChannel));
        case 'CT_PLUS':
          if (id == null) return true;
          final c = await repo.addCount(id);
          await _plugin.show(r.id ?? agendaBase, '${c['line'] ?? 'Counted.'}', 'Tap +1 again whenever you want.',
              const NotificationDetails(android: _agendaChannel));
        case 'AG_MOVE':
          final m = await repo.wrapUpMove();
          await _plugin.show(r.id ?? agendaBase, 'Done for today', '${m['message'] ?? 'Moved to tomorrow.'}',
              const NotificationDetails(android: _agendaChannel));
        case 'FU_DONE':
          if (id == null) return true;
          await repo.respondNow('TASK', id, 'DONE');
          await _plugin.cancel(_followUpNotifId(id));
        case 'FU_HOUR':
          if (id == null) return true;
          await _schedule(_followUpNotifId(id), 'Reminder', '${p['t'] ?? 'Reminder'}', DateTime.now().add(const Duration(hours: 1)),
              details: _answerable(followUp: true), payload: r.payload);
        case 'FU_TOMORROW':
          if (id == null) return true;
          final at = DateTime.tryParse('${p['at']}') ?? DateTime.now();
          await repo.moveReminder(id, at.add(const Duration(days: 1)));
          await _plugin.cancel(_followUpNotifId(id));
      }
    } on QueuedOfflineException {
      // Saved for when the phone is back online.
    } catch (_) {
      return true;
    }
    // Keep the rest of the day's notifications true to what just changed.
    try {
      await syncAgenda(await repo.agenda());
    } catch (_) {}
    return true;
  }

  Future<void> _onResponse(NotificationResponse r) async {
    if (r.actionId == 'AL_LATER') return _openLaterAlarm(r.payload);
    if (r.actionId == 'AL_KEEP') return;
    if (r.actionId == null) {
      await _noteAnswered(r.payload);
      final kind = _kindOf(r.payload);
      if (kind != null) _opened.add(kind);
      return;
    }
    if (await handleAllyAction(r) || await handleNightlyAction(r)) _answered.add(null);
  }

  /// Answers the nudge from its buttons. Returns true when an answer was
  /// sent. Shared by the foreground handler and the background isolate.
  Future<bool> handleNightlyAction(NotificationResponse r) async {
    final action = r.actionId;
    if (action == null || !const {'DONE', 'MINIMUM', 'SKIPPED'}.contains(action)) {
      return false;
    }
    final repo = getIt<LifeRepository>();
    try {
      await repo.guideRespond(action, reason: r.input, date: r.payload, source: 'NOTIFICATION');
    } on ApiException catch (e) {
      // Queued offline still counts as answered; anything else failed.
      if (e is! QueuedOfflineException) return false;
    } catch (_) {
      return false;
    }
    await _plugin.show(
      nightlyId,
      switch (action) {
        'DONE' => 'Counted.',
        'MINIMUM' => 'The minimum counts.',
        _ => 'Okay. No guilt.',
      },
      switch (action) {
        'DONE' => "That's a follow-through day. Tomorrow I'll have the next one.",
        'MINIMUM' => 'You started, and starting is the hard part.',
        _ => "Tomorrow's version will be easier to start.",
      },
      NotificationDetails(android: _nightlyChannel(withActions: false)),
    );
    return true;
  }

  Future<void> _scheduleDaily({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? plusOneFor,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    var when =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (when.isBefore(now)) when = when.add(const Duration(days: 1));

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      when,
      plusOneFor == null
          ? const NotificationDetails(android: _channel, iOS: DarwinNotificationDetails())
          : const NotificationDetails(
              android: AndroidNotificationDetails('habit_reminders', 'Habit reminders',
                  color: _tint,
                  channelDescription: 'Daily reminders to log your habits',
                  importance: Importance.high,
                  priority: Priority.high,
                  actions: [AndroidNotificationAction('CT_PLUS', '+1')]),
              iOS: DarwinNotificationDetails()),
      androidScheduleMode: _mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time, // repeat daily
      payload: plusOneFor == null ? null : jsonEncode({'k': 'COUNT', 'id': plusOneFor}),
    );
  }

  (int, int)? _parseTime(String? hhmm) {
    if (hhmm == null || !hhmm.contains(':')) return null;
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return (h, m);
  }
}

/// Notification-button answers while the app is closed. Runs in a background
/// isolate with no access to the main isolate's `getIt`, so it wires its own.
@pragma('vm:entry-point')
Future<void> nightlyNotificationBackground(NotificationResponse r) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!getIt.isRegistered<LifeRepository>()) await setupLocator();
  await NotificationService.instance.init();
  if (!await NotificationService.instance.handleAllyAction(r)) {
    await NotificationService.instance.handleNightlyAction(r);
  }
}
