import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'health.dart';

/// Learning the real shape of the day (plan Part H, D2.3): when the person
/// actually sleeps and wakes, from when the phone's screen went off and on.
/// Nothing is asked and nothing is changed by itself: Ally offers the times it
/// saw, and moves bedtime earlier in small steps only when the last one held.
///
/// Pure rules first; the phone parts (usage access, a saved target) below.

class Night {
  final DateTime sleep; // last screen-off before the long gap
  final DateTime wake; // first screen-on after it
  const Night(this.sleep, this.wake);
}

/// A gap this long with the screen off is a night.
const nightGap = Duration(hours: 4);

/// Nights from screen events (time, on?), oldest first. Only gaps that start
/// in the evening or night (18:00–05:59) count, so an afternoon nap isn't one.
List<Night> nightsFrom(List<(DateTime, bool)> events) {
  final sorted = [...events]..sort((a, b) => a.$1.compareTo(b.$1));
  final out = <Night>[];
  DateTime? off;
  for (final (t, on) in sorted) {
    if (!on) {
      off = t;
      continue;
    }
    final o = off;
    if (o != null && t.difference(o) >= nightGap && (o.hour >= 18 || o.hour < 6)) out.add(Night(o, t));
    off = null;
  }
  return out;
}

/// Minutes after midnight, with times after midnight past 24:00 for sleep
/// (0:30 → 1470), so a median across midnight makes sense.
int sleepMinute(DateTime t) => (t.hour < 12 ? 24 * 60 : 0) + t.hour * 60 + t.minute;
int wakeMinute(DateTime t) => t.hour * 60 + t.minute;

int _median(List<int> xs) {
  final s = [...xs]..sort();
  return s[s.length ~/ 2];
}

/// At least this many nights before saying anything.
const minNights = 5;

/// The usual wake and sleep over the last two weeks, rounded to 5 minutes,
/// or null when there are too few nights to tell.
({int wake, int sleep, int nights})? learnedDay(List<Night> nights) {
  final recent = nights.length > 14 ? nights.sublist(nights.length - 14) : nights;
  if (recent.length < minNights) return null;
  int r5(int m) => (m / 5).round() * 5;
  return (wake: r5(_median(recent.map((n) => wakeMinute(n.wake)).toList())), sleep: r5(_median(recent.map((n) => sleepMinute(n.sleep)).toList())), nights: recent.length);
}

/// Worth offering: the learned times differ from what Ally has by 30 minutes or more.
bool differs(int learned, int saved) => (learned - saved).abs() >= 30;

/// A step is this much earlier.
const stepMinutes = 30;

/// The next bedtime step, or null. A step is offered only when the current
/// lights-out held (asleep within 20 minutes after it) on 3 of the last 4
/// nights, and never past the person's own target.
int? nextBedtimeStep({required int current, required int target, required List<Night> nights}) {
  if (current <= target || nights.length < 4) return null;
  final last4 = nights.sublist(nights.length - 4);
  final held = last4.where((n) => sleepMinute(n.sleep) <= current + 20).length;
  if (held < 3) return null;
  final next = current - stepMinutes;
  return next < target ? target : next;
}

/// 1470 → "0:30", 1380 → "23:00".
String clockOf(int minutes) {
  final m = minutes % (24 * 60);
  return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
}

/// "HH:mm" for the server.
String hhmmOf(int minutes) {
  final m = minutes % (24 * 60);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

// ---- on the phone ----

class DayLearning {
  static const _channel = MethodChannel('ally/usage');

  /// Wiped on sign-out (LocalData).
  static const targetKey = 'ally_bedtime_target_v1';

  /// Can Ally see the nights at all: Health Connect sleep, or usage access.
  static Future<bool> hasAccess() async => await Health.status() == 'granted' || await hasUsageAccess();

  static Future<bool> hasUsageAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod('openSettings');
    } catch (_) {}
  }

  /// Nights over the last [days]: Health Connect's sleep when allowed (better),
  /// otherwise screen on/off, or null with neither.
  static Future<List<Night>?> nights({int days = 14}) async {
    final fromHealth = await Health.read(days: days);
    if (fromHealth != null && fromHealth.nights.length >= minNights) return fromHealth.nights;
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('screenEvents', {'days': days});
      if (raw == null) return null;
      final events = <(DateTime, bool)>[
        for (final e in raw)
          if (e is List && e.length == 2) (DateTime.fromMillisecondsSinceEpoch((e[0] as num).toInt()), e[1] == true),
      ];
      return nightsFrom(events);
    } catch (_) {
      return null;
    }
  }

  /// The bedtime they are moving towards (minutes, past 24:00 after midnight), or null.
  static Future<int?> target() async => (await SharedPreferences.getInstance()).getInt(targetKey);

  static Future<void> setTarget(int? minutes) async {
    final p = await SharedPreferences.getInstance();
    minutes == null ? await p.remove(targetKey) : await p.setInt(targetKey, minutes);
  }

  /// The wake time moving with bedtime (a routine change in steps), or null.
  static const wakeTargetKey = 'ally_wake_target_v1';

  static Future<int?> wakeTarget() async => (await SharedPreferences.getInstance()).getInt(wakeTargetKey);

  static Future<void> setWakeTarget(int? minutes) async {
    final p = await SharedPreferences.getInstance();
    minutes == null ? await p.remove(wakeTargetKey) : await p.setInt(wakeTargetKey, minutes);
  }

  /// With a bedtime step, wake moves 30 minutes earlier too, never past its own target.
  static int wakeWithStep(int currentWake, int? wakeTarget) => wakeTarget == null ? currentWake : (currentWake - stepMinutes < wakeTarget ? wakeTarget : currentWake - stepMinutes);
}
