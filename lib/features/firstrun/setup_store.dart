import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/json.dart';
import 'first_run_data.dart';

/// What setup told Ally, kept on this phone: areas, the usual day and which
/// messages Ally may send. Plain answers, nothing about any one subject.
class SetupStore {
  /// Wiped on sign-out (LocalData).
  static const key = 'ally_setup_v1';

  static const _modes = {'PUSH': 'push', 'MAINTAIN': 'keep', 'EXPLORE': 'later', 'REST': 'rest'};

  static Json answers(FirstRunDraft d) => {
        'areas': [
          for (final a in d.areas) {'name': a.name, 'mode': _modes[a.mode] ?? 'keep', 'first': d.firstSaid(a.name)},
        ],
        'workDays': d.day!.dayNames,
        'workFrom': d.day!.from,
        'workTo': d.day!.to,
        'wake': d.day!.wake,
        'lightsOut': d.day!.lightsOut,
        'moments': d.moments,
      };

  static Future<void> save(FirstRunDraft d) async {
    try {
      await (await SharedPreferences.getInstance()).setString(key, jsonEncode(answers(d)));
    } catch (_) {}
  }

  /// Which switch of "When Ally speaks up" covers a message from the server.
  static const _switchFor = {'MORNING': 'morningCard', 'FREE': 'freeTime', 'DUE': 'due'};

  /// Switches changed later in You, over what setup chose. Wiped on sign-out (LocalData).
  static const switchesKey = 'ally_moment_switches_v1';

  /// The choices made at setup, with any changed in You on top; empty (all on)
  /// when neither happened on this phone.
  static Future<Map<String, bool>> moments() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      final later = prefs.getString(switchesKey);
      return {
        if (raw != null) ...(((jsonDecode(raw) as Json)['moments'] as Map?) ?? const {}).cast<String, bool>(),
        if (later != null) ...(jsonDecode(later) as Map).cast<String, bool>(),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Turns one switch of "When Ally speaks up" on or off from You.
  static Future<void> setMoment(String name, bool on) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final later = prefs.getString(switchesKey);
      final m = later == null ? <String, bool>{} : (jsonDecode(later) as Map).cast<String, bool>();
      m[name] = on;
      await prefs.setString(switchesKey, jsonEncode(m));
    } catch (_) {}
  }

  /// The switch name for a message kind ('FREE' → 'freeTime').
  static String? switchFor(String kind) => _switchFor[kind];

  /// May a message of this kind be scheduled?
  static bool allows(Map<String, bool> moments, String kind) => moments[_switchFor[kind]] != false;

  /// What setup was told, or null when setup has not been done on this phone.
  /// Plain answers only; the rules that use them live on the server, for any subject.
  static Future<Json?> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      return raw == null ? null : jsonDecode(raw) as Json;
    } catch (_) {
      return null;
    }
  }

}
