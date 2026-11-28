import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'moment_backoff.dart';

/// Two small things that make Ally's messages fit the person better.
///
/// Quiet times (plan GP5, B-rules): times they mark as theirs (riding to
/// work, prayer, the gym). Ally can't tell riding by itself without new
/// permissions, so they say when; a message due inside one waits until it ends.
/// Reminders they set themselves still come at their time.
///
/// Small comparisons (plan I5): Ally quietly tries two versions of a message,
/// a week each, and keeps the one that gets answered more. Only what they do
/// counts (a button, a tap); they are never asked to rate anything.
class QuietTimes {
  /// Wiped on sign-out (LocalData).
  static const key = 'ally_quiet_times_v1';

  static Future<List<QuietTime>> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return [];
      return (jsonDecode(raw) as List).whereType<Map>().map((m) => QuietTime.fromJson(m.cast<String, dynamic>())).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<QuietTime> list) async =>
      (await SharedPreferences.getInstance()).setString(key, jsonEncode(list.map((q) => q.toJson()).toList()));

  /// When a message at [at] may show: at once, or the end of the quiet time it falls in.
  static DateTime shift(DateTime at, List<QuietTime> quiet) {
    var t = at;
    // Twice, in case one quiet time ends inside another.
    for (var pass = 0; pass < 2; pass++) {
      for (final q in quiet) {
        final m = t.hour * 60 + t.minute;
        if (q.covers(m)) t = DateTime(t.year, t.month, t.day).add(Duration(minutes: q.to <= q.from && m >= q.from ? q.to + 24 * 60 : q.to));
      }
    }
    return t;
  }
}

class QuietTime {
  final String label;
  final int from; // minutes after midnight
  final int to;
  const QuietTime(this.label, this.from, this.to);

  /// Inside it (a quiet time may run past midnight).
  bool covers(int minute) => from < to ? minute >= from && minute < to : minute >= from || minute < to;

  Map<String, dynamic> toJson() => {'l': label, 'f': from, 't': to};
  factory QuietTime.fromJson(Map<String, dynamic> j) => QuietTime('${j['l']}', (j['f'] as num).toInt(), (j['t'] as num).toInt());
}

/// One small comparison: two versions, a week each, then the better one stays.
class Comparison {
  final String key; // 'FREE_DELAY', 'MORNING_LINES'
  final String kind; // the message it changes
  final List<int> versions; // the first is today's default
  final String Function(int) words; // how the result is said
  const Comparison(this.key, this.kind, this.versions, this.words);
}

const comparisons = [
  Comparison('FREE_DELAY', 'FREE', [0, 15], _freeWords),
  Comparison('MORNING_LINES', 'MORNING', [3, 2], _morningWords),
];

String _freeWords(int v) => v == 0 ? 'The free-time message works best right when your free time starts.' : 'The free-time message works best about $v minutes into your free time.';
String _morningWords(int v) => 'The morning message works best with $v things on it.';

class MomentTuning {
  /// Wiped on sign-out (LocalData).
  static const key = 'ally_moment_tuning_v1';

  /// Answers needed from each version before one is kept.
  static const enough = 5;

  /// Which version runs in week [weekNo], or the one kept.
  static int versionFor(Comparison c, int weekNo, Map<String, int> kept) => kept[c.key] ?? c.versions[weekNo % c.versions.length];

  /// The better version once each has [enough] settled messages, or null.
  /// A tie keeps today's default. Pure: records carry the version they ran.
  static int? decide(Comparison c, List<MomentRecord> records) {
    final settled = records.where((r) => r.version != null && (r.outcome == MomentOutcome.answered || r.outcome == MomentOutcome.ignored)).toList();
    final rates = <int, double>{};
    for (final v in c.versions) {
      final mine = settled.where((r) => r.version == v).toList();
      if (mine.length < enough) return null;
      rates[v] = mine.where((r) => r.outcome == MomentOutcome.answered).length / mine.length;
    }
    final best = c.versions.reduce((a, b) => rates[b]! > rates[a]! ? b : a);
    return best;
  }

  static Future<Map<String, int>> kept() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      return raw == null ? {} : (jsonDecode(raw) as Map).map((k, v) => MapEntry('$k', (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> keep(Map<String, int> m) async => (await SharedPreferences.getInstance()).setString(key, jsonEncode(m));

  /// Weeks since 1970, Monday-based: each version gets whole weeks.
  static int weekNo(DateTime t) => DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(1970, 1, 5)).inDays ~/ 7;

  /// What Ally has learned so far, in words, for You.
  static Future<List<String>> learned() async {
    final k = await kept();
    return [
      for (final c in comparisons)
        if (k[c.key] != null) c.words(k[c.key]!),
    ];
  }
}
