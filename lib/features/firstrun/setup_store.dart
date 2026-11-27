import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/json.dart';
import '../../engine/ally_engine.dart' show Profile;
import '../../engine/setup_profile.dart';
import 'first_run_data.dart';

/// What setup told Ally, kept on this phone. The rules read it as a [Profile]
/// built by [profileFromSetup]; the answers are stored, not the profile, so
/// the profile's shape can change without losing them.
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

  /// The choices made at setup; empty (all on) when setup was not done here.
  static Future<Map<String, bool>> moments() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return const {};
      return (((jsonDecode(raw) as Json)['moments'] as Map?) ?? const {}).cast<String, bool>();
    } catch (_) {
      return const {};
    }
  }

  /// May a message of this kind be scheduled?
  static bool allows(Map<String, bool> moments, String kind) => moments[_switchFor[kind]] != false;

  /// The profile, or null when setup has not been done on this phone.
  static Future<Profile?> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      return raw == null ? null : profileOf(jsonDecode(raw) as Json);
    } catch (_) {
      return null;
    }
  }

  static Profile profileOf(Json j) {
    final on = (j['moments'] as Map?) ?? const {};
    return profileFromSetup(
      areas: [
        for (final a in (j['areas'] as List).cast<Map>()) (name: a['name'] as String, mode: a['mode'] as String, first: a['first'] as String),
      ],
      workDays: (j['workDays'] as List).cast<String>(),
      workFrom: j['workFrom'] as int?,
      workTo: j['workTo'] as int?,
      wake: j['wake'] as int?,
      lightsOut: j['lightsOut'] as int?,
      freeTime: on['freeTime'] != false,
      reelsPause: on['reelsPause'] != false,
      morningCard: on['morningCard'] != false,
      due: on['due'] != false,
    );
  }
}
