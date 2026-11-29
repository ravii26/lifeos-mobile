import 'package:shared_preferences/shared_preferences.dart';

import 'day_learning.dart';

/// After a routine change moved waking earlier (plan Part J: RC6, RC9), the
/// phone's real mornings decide what Ally asks, once:
///
/// - **Held for a week** (RC6): up by the new time on each of the last seven
///   mornings. Said once: it's the usual now, and morning things stay there.
/// - **No early mornings for two weeks** (RC9): once, keep trying, go slower
///   (30 minutes later), or go back to before. Never called a failure.
///
/// Pure rules plus a little storage; without nights from the phone, nothing.

enum WakeCheckKind { held, notYet }

class WakeCheck {
  final WakeCheckKind kind;

  /// The wake time being tried, minutes from midnight.
  final int wake;
  const WakeCheck(this.kind, this.wake);

  String get title => kind == WakeCheckKind.held ? 'Up by ${clockOf(wake)} all week' : 'Early mornings, so far';

  String get line => kind == WakeCheckKind.held
      ? "That's your usual now. Morning things stay in the mornings for good."
      : "Up by ${clockOf(wake)} hasn't found room these two weeks. That happens. Any choice is fine.";
}

/// A morning counts as early when they were up within 15 minutes of [wake].
const _grace = 15;

WakeCheck? wakeCheck({
  required List<Night> nights,
  required int? savedWake,
  required int? wakeTarget,
  required DateTime now,
}) {
  if (savedWake == null || wakeTarget == null) return null;
  final recent = nights.where((n) => now.difference(n.wake) <= const Duration(days: 15)).toList()
    ..sort((a, b) => a.wake.compareTo(b.wake));
  bool early(Night n) => wakeMinute(n.wake) <= savedWake + _grace;
  final week = recent.where((n) => now.difference(n.wake) <= const Duration(days: 7, hours: 12)).toList();
  if (savedWake <= wakeTarget + _grace && week.length >= 7 && week.every(early)) {
    return WakeCheck(WakeCheckKind.held, savedWake);
  }
  if (recent.length >= 10 && !recent.any(early)) return WakeCheck(WakeCheckKind.notYet, savedWake);
  return null;
}

/// Each question is asked once; "Keep trying" waits another two weeks.
class WakeCheckStore {
  static const askedKey = 'ally_wake_check_v1';
  static const beforeKey = 'ally_wake_before_v1';

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<bool> asked(WakeCheckKind kind, DateTime now) async {
    final v = (await SharedPreferences.getInstance()).getString(askedKey);
    if (v == null) return false;
    final parts = v.split('|');
    if (parts.length != 2 || parts[0] != kind.name) return false;
    final at = DateTime.tryParse(parts[1]);
    return at != null && now.difference(at).inDays < 14;
  }

  static Future<void> markAsked(WakeCheckKind kind, DateTime now) async =>
      (await SharedPreferences.getInstance()).setString(askedKey, '${kind.name}|${_day(now)}');

  /// The wake time before the routine change, for "Go back".
  static Future<int?> before() async => (await SharedPreferences.getInstance()).getInt(beforeKey);

  static Future<void> setBefore(int? minutes) async {
    final p = await SharedPreferences.getInstance();
    minutes == null ? await p.remove(beforeKey) : await p.setInt(beforeKey, minutes);
  }
}
