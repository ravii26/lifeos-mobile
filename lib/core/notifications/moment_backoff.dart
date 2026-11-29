import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Backing off (plan Part I, A5 #5): what Ally sends unasked gets rarer when
/// it is ignored, and stops, said once, when it keeps being ignored. Only the
/// messages Ally starts by itself count (the morning message and free time);
/// what the person asked for is never held back.
///
/// The phone is where this lives, because only the phone sees whether a
/// message was answered (a button, or a tap that opened Ally).
///
/// The rule, per kind:
/// - answered → back to normal;
/// - ignored twice in a row → the next one is skipped (one quiet day);
/// - ignored three times in a row → it stops, and the message that would have
///   come next says so once instead. Turning it back on in You starts afresh.
class MomentBackoff {
  static const key = 'ally_moment_backoff_v1';

  /// The kinds Ally starts by itself.
  static const unasked = {'MORNING', 'FREE'};

  /// Ignored this many in a row: skip the next one.
  static const skipAfter = 2;

  /// Ignored this many in a row: stop.
  static const stopAfter = 3;

  /// Records kept per kind; older ones never change a decision.
  static const _keep = 30;

  // ---- pure rules ----

  /// Ignored in a row, newest first; a skipped day neither breaks nor adds.
  static int ignoredInARow(List<MomentRecord> history) {
    var n = 0;
    for (final r in history.reversed) {
      if (r.outcome == MomentOutcome.skipped) continue;
      if (r.outcome != MomentOutcome.ignored) break;
      n++;
    }
    return n;
  }

  /// What to do with the next message of this kind.
  static MomentPlan plan(List<MomentRecord> history, {required bool stopped, required bool told}) {
    if (stopped) return told ? MomentPlan.off : MomentPlan.tellStopped;
    final n = ignoredInARow(history);
    if (n >= stopAfter) return MomentPlan.tellStopped;
    final lastSkipped = history.isNotEmpty && history.last.outcome == MomentOutcome.skipped;
    if (n >= skipAfter && !lastSkipped) return MomentPlan.skip;
    return MomentPlan.send;
  }

  /// Ignored on the same weekday three times running (FR5): that context, like
  /// Friday evenings, stops for free time; other days carry on.
  static bool contextStops(List<MomentRecord> history, String day) {
    final weekday = DateTime.parse(day).weekday;
    final same = history.where((r) => r.day != day && DateTime.tryParse(r.day)?.weekday == weekday && r.outcome != MomentOutcome.skipped).toList();
    if (same.length < stopAfter) return false;
    return same.sublist(same.length - stopAfter).every((r) => r.outcome == MomentOutcome.ignored);
  }

  /// The key a stopped context is kept under, like "FREE@5" for Fridays.
  static String contextKey(String kind, String day) => '$kind@${DateTime.parse(day).weekday}';

  static const _weekdays = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];

  /// Said once when a context stops.
  static String contextLine(String day) =>
      "I'll leave ${_weekdays[DateTime.parse(day).weekday - 1]} alone for free time. Other days carry on as before.";

  /// The once-only line when a kind stops.
  static String stoppedLine(String kind) => switch (kind) {
        'MORNING' => "I'll stop the morning message. Turn it back on any time in You, under When Ally comes to you.",
        _ => "I'll stop the free-time message. Turn it back on any time in You, under When Ally comes to you.",
      };

  // ---- stored state ----

  static Future<MomentState> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload(); // the background isolate may have written
      final raw = prefs.getString(key);
      return raw == null ? MomentState.empty() : MomentState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return MomentState.empty();
    }
  }

  static Future<void> save(MomentState s) async {
    try {
      await (await SharedPreferences.getInstance()).setString(key, jsonEncode(s.toJson()));
    } catch (_) {}
  }

  /// A message of [kind] for [day] was answered: a button, or a tap that opened Ally.
  static Future<void> answered(String kind, String day) async {
    if (!unasked.contains(kind)) return;
    final s = await load();
    s.mark(kind, day, MomentOutcome.answered);
    await save(s);
  }

  /// Turned back on in You: start afresh.
  static Future<void> reset(String kind) async {
    final s = await load();
    s.history.remove(kind);
    s.stopped.remove(kind);
    s.told.remove(kind);
    await save(s);
  }

  static String dayOf(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  static int get keep => _keep;
}

enum MomentOutcome { scheduled, answered, ignored, skipped }

enum MomentPlan { send, skip, tellStopped, off }

class MomentRecord {
  final String day; // YYYY-MM-DD
  MomentOutcome outcome;
  final DateTime? at; // when it was due to show (scheduled ones)
  /// Which version of a small comparison it ran (moment_tuning.dart), if any.
  final int? version;
  MomentRecord(this.day, this.outcome, [this.at, this.version]);

  Map<String, dynamic> toJson() => {'d': day, 'o': outcome.name, if (at != null) 'at': at!.toIso8601String(), if (version != null) 'v': version};
  factory MomentRecord.fromJson(Map<String, dynamic> j) => MomentRecord(
        '${j['d']}',
        MomentOutcome.values.firstWhere((o) => o.name == j['o'], orElse: () => MomentOutcome.ignored),
        j['at'] == null ? null : DateTime.tryParse('${j['at']}'),
        (j['v'] as num?)?.toInt(),
      );
}

class MomentState {
  final Map<String, List<MomentRecord>> history;
  final Set<String> stopped;
  final Set<String> told;
  MomentState(this.history, this.stopped, this.told);
  factory MomentState.empty() => MomentState({}, {}, {});

  List<MomentRecord> of(String kind) => history[kind] ?? const [];

  /// Sets the day's record for [kind]. An answer always wins over what was there.
  void mark(String kind, String day, MomentOutcome o, {DateTime? at, int? version}) {
    final list = history.putIfAbsent(kind, () => []);
    final i = list.indexWhere((r) => r.day == day);
    if (i >= 0) {
      if (list[i].outcome == MomentOutcome.answered) return;
      list[i] = MomentRecord(day, o, at ?? list[i].at, version ?? list[i].version);
    } else {
      list.add(MomentRecord(day, o, at, version));
      list.sort((a, b) => a.day.compareTo(b.day));
    }
    if (list.length > MomentBackoff.keep) list.removeRange(0, list.length - MomentBackoff.keep);
  }

  /// Scheduled messages whose time has passed with no answer were ignored.
  void settle(DateTime now) {
    for (final list in history.values) {
      for (final r in list) {
        if (r.outcome == MomentOutcome.scheduled && r.at != null && r.at!.isBefore(now)) r.outcome = MomentOutcome.ignored;
      }
    }
  }

  /// Removes a not-yet-shown scheduled record (the agenda is rescheduled whole).
  void unschedule(String kind, String day, DateTime now) {
    final list = history[kind];
    list?.removeWhere((r) => r.day == day && r.outcome == MomentOutcome.scheduled && (r.at == null || !r.at!.isBefore(now)));
  }

  Map<String, dynamic> toJson() => {
        'h': {for (final e in history.entries) e.key: e.value.map((r) => r.toJson()).toList()},
        's': stopped.toList(),
        't': told.toList(),
      };

  factory MomentState.fromJson(Map<String, dynamic> j) => MomentState(
        {
          for (final e in ((j['h'] as Map?) ?? const {}).entries)
            '${e.key}': ((e.value as List?) ?? const []).whereType<Map>().map((m) => MomentRecord.fromJson(m.cast<String, dynamic>())).toList(),
        },
        {...((j['s'] as List?) ?? const []).map((x) => '$x')},
        {...((j['t'] as List?) ?? const []).map((x) => '$x')},
      );
}
