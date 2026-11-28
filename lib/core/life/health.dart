import 'package:flutter/services.dart';

import 'day_learning.dart';

/// Steps, sleep and workouts from Health Connect (plan Part H): read only,
/// after the person allows it in Health Connect's own screen. Nothing is sent
/// to the server; Ally shows it back and uses sleep to learn the real day.
class Health {
  static const _channel = MethodChannel('ally/health');

  /// "granted", "some", "notAsked", or "unavailable" (no Health Connect, or Android 7).
  static Future<String> status() async {
    try {
      return await _channel.invokeMethod<String>('status') ?? 'unavailable';
    } catch (_) {
      return 'unavailable';
    }
  }

  /// Opens Health Connect's own screen; true when anything was allowed.
  static Future<bool> ask() async {
    try {
      return await _channel.invokeMethod<bool>('ask') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<HealthWeek?> read({int days = 14}) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('read', {'days': days});
      return raw == null ? null : HealthWeek.fromRaw(raw);
    } catch (_) {
      return null;
    }
  }
}

class HealthWeek {
  /// Steps per day, oldest first; the last is today so far.
  final List<int> steps;
  final List<Night> nights;
  final List<({DateTime start, DateTime end, String title})> workouts;
  const HealthWeek(this.steps, this.nights, this.workouts);

  int get today => steps.isEmpty ? 0 : steps.last;

  /// The average of the full days (today is not over yet).
  int get average {
    final full = steps.length > 1 ? steps.sublist(0, steps.length - 1).where((s) => s > 0).toList() : <int>[];
    return full.isEmpty ? 0 : (full.reduce((a, b) => a + b) / full.length).round();
  }

  Night? get lastNight => nights.isEmpty ? null : nights.last;

  factory HealthWeek.fromRaw(Map<String, dynamic> raw) {
    DateTime at(Object? v) => DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
    final nights = [
      for (final s in (raw['sleeps'] as List?) ?? const [])
        if (s is List && s.length >= 2) Night(at(s[0]), at(s[1])),
    ]..sort((a, b) => a.sleep.compareTo(b.sleep));
    return HealthWeek(
      [for (final s in (raw['steps'] as List?) ?? const []) (s as num).toInt()],
      nights,
      [
        for (final w in (raw['workouts'] as List?) ?? const [])
          if (w is List && w.length >= 3) (start: at(w[0]), end: at(w[1]), title: '${w[2]}'),
      ],
    );
  }

  /// Plain words, wins only: "6,240 steps today", "Slept 6h 40", "2 workouts this week".
  List<String> lines() {
    String n(int v) => v >= 1000 ? '${v ~/ 1000},${(v % 1000).toString().padLeft(3, '0')}' : '$v';
    final out = <String>[];
    if (today > 0) out.add('${n(today)} steps today');
    if (average > 0) out.add('About ${n(average)} a day this week');
    final last = lastNight;
    if (last != null && DateTime.now().difference(last.wake).inHours < 18) {
      final m = last.wake.difference(last.sleep).inMinutes;
      out.add('Slept ${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')} last night');
    }
    if (workouts.isNotEmpty) out.add('${workouts.length} workout${workouts.length == 1 ? '' : 's'} this week');
    return out;
  }
}
