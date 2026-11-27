/// Builds the engine's profile from what first-time setup collects
/// (design/prototype/ally-day0.html). Nothing else is known yet; Ally learns the
/// rest later. `design/prototype/engine/profile.thin.js` is the same shape.
library;

import 'ally_engine.dart';

/// One area from setup: [first] is the first thing they said about it.
typedef SetupArea = ({String name, String mode, String first});

/// The engine's mode words.
const areaModes = ['push', 'keep', 'later', 'rest'];

const _defaultWake = 7 * 60;
const _defaultLightsOut = 23 * 60;

/// [workDays] is empty for no fixed days. Null hours mean they vary. A null
/// [wake] or [lightsOut] ("Learn it") starts from 7:00 and 23:00. Times are
/// minutes after midnight; a [lightsOut] before noon means after midnight.
Profile profileFromSetup({
  required List<SetupArea> areas,
  required List<String> workDays,
  int? workFrom,
  int? workTo,
  int? wake,
  int? lightsOut,
  bool freeTime = true,
  bool reelsPause = true,
  bool morningCard = true,
  bool due = true,
  String helplineName = 'Tele-MANAS',
  String helplineNumber = '14416',
  String adviser = 'a SEBI-registered adviser',
}) {
  final up = wake ?? _defaultWake;
  var out = lightsOut ?? _defaultLightsOut;
  if (out < 12 * 60) out += 1440;
  final hours = workFrom != null && workTo != null;
  final ids = <String>{};
  String idFor(String name) {
    final base = name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    var id = base.isEmpty ? 'area' : base;
    for (var n = 2; !ids.add(id); n++) {
      id = '${base.isEmpty ? 'area' : base}-$n';
    }
    return id;
  }

  return {
    'country': {
      'helpline': {'name': helplineName, 'number': helplineNumber},
      'adviser': adviser,
    },
    'routine': {
      'wake': up,
      'weekendWake': up,
      'lateWake': up + 60,
      'office': {'days': workDays, 'from': hours ? workFrom : 0, 'to': hours ? workTo : 0},
      // The free hour ends 15 minutes before lights out.
      'free': {'from': out - 75, 'to': out - 15},
      'windDown': out - 15,
      'lightsOut': out,
    },
    'areas': [
      for (final a in areas) {'id': idFor(a.name), 'name': a.name, 'mode': a.mode, 'first': a.first},
    ],
    'morning': {
      'items': [
        {'text': 'Water'},
        {'text': 'Brush'},
      ],
    },
    'moments': {
      'freeTime': freeTime,
      'morningCard': morningCard,
      'reelsPause': reelsPause,
      'due': due,
      'dueSlots': [up + 120, out - 120, out - 30],
      'freeWindows': {'Sun': <List<int>>[]},
    },
    'reels': {
      'apps': ['instagram.reels', 'youtube.shorts'],
    },
  };
}
