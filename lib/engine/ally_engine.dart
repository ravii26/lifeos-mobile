/// Ally decision engine: the Dart port of `design/prototype/engine/ally-engine.js`.
///
/// Pure rules: no Flutter, network or AI. Same input, same answer, and every
/// answer carries its reasons. The JavaScript is the reference; change a rule
/// there and its test first, then here (spec: reports/Ally decision engine.md).
///
/// Everything personal comes from [Profile], which has the same JSON shape as
/// `profile.sample.js`. It may be thin (`profile.thin.js`): `country` and the
/// day (wake, office, free, windDown, lightsOut) are required; everything else is
/// learned later, and an answer that needs it says so.
library;

/// The person: routine, areas, food, people, work, as decoded JSON.
typedef Profile = Map<String, dynamic>;

const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const fullDays = {'Mon': 'Monday', 'Tue': 'Tuesday', 'Wed': 'Wednesday', 'Thu': 'Thursday', 'Fri': 'Friday', 'Sat': 'Saturday', 'Sun': 'Sunday'};
const _doneKeys = ['run', 'gym', 'cardio', 'bfast', 'lunch', 'snack', 'dinner', 'dsa', 'sd', 'english', 'reading', 'applications', 'guitar'];

/// Minutes after midnight as "6:15".
String hm(num t) => '${t ~/ 60 % 24}:${(t.toInt() % 60).toString().padLeft(2, '0')}';

/// A number as JavaScript prints it (84.0 → "84").
String _n(Object? v) => v is double && v == v.roundToDouble() ? v.toInt().toString() : '$v';

String _lc(Object? s) => (s ?? '').toString().toLowerCase();
bool _inR(int t, dynamic r) => t >= r[0] && t < r[1];
String _nextDay(String d) => days[(days.indexOf(d) + 1) % 7];

List<Map<String, dynamic>> _maps(dynamic list) => [for (final m in (list as List? ?? const [])) (m as Map).cast<String, dynamic>()];

Map<String, dynamic>? _firstWhere(dynamic list, bool Function(Map<String, dynamic>) test) {
  for (final m in _maps(list)) {
    if (test(m)) return m;
  }
  return null;
}

bool _some(dynamic list) => list is List && list.isNotEmpty;

Map<String, dynamic> _area(Profile p, String id) => _firstWhere(p['areas'], (a) => a['id'] == id) ?? const {};

final _banned = RegExp(r"\b(missed|behind|overdue|streak|failed|lazy|should have)\b|you haven'?t|\b0 of\b", caseSensitive: false);

/// The moment: what the phone knows right now.
class Moment {
  const Moment({
    this.day = 'Fri',
    this.t = 412,
    this.energy = '',
    this.dayKind = 'normal',
    this.late = false,
    this.mood = '',
    this.daysAway = 0,
    this.place = '',
    this.reelsMin = 15,
    this.done = const {},
    this.battery = 80,
    this.moving = false,
    this.calendarBusy = false,
    this.restWeekend = false,
    this.dayNo,
  });

  factory Moment.fromJson(Map<String, dynamic> j) => Moment(
    day: j['day'] as String? ?? 'Fri',
    t: j['t'] as int? ?? 412,
    energy: j['energy'] as String? ?? '',
    dayKind: j['dayKind'] as String? ?? 'normal',
    late: j['late'] == true,
    mood: j['mood'] as String? ?? '',
    daysAway: j['daysAway'] as int? ?? 0,
    place: j['place'] as String? ?? '',
    reelsMin: j['reelsMin'] as int? ?? 15,
    done: {
      for (final e in ((j['done'] as Map?) ?? const {}).entries)
        if (e.value == true) e.key as String,
    },
    battery: j['battery'] as int? ?? 80,
    moving: j['moving'] == true,
    calendarBusy: j['calendarBusy'] == true,
    restWeekend: j['restWeekend'] == true,
    dayNo: j['dayNo'] as int?,
  );

  final String day;

  /// Minutes after midnight.
  final int t;

  /// '' | 'low' | 'okay' | 'good'
  final String energy;

  /// 'normal' | 'sick' | 'travel' | 'festival' | 'interview' | 'rest'
  final String dayKind;
  final bool late;

  /// '' | 'low' | 'anxious' (only what the person chose to share)
  final String mood;
  final int daysAway;

  /// '' = work it out | 'home' | 'office' | 'out'
  final String place;
  final int reelsMin;

  /// Keys of what is done today ('gym', 'lunch', …).
  final Set<String> done;
  final int battery;
  final bool moving;
  final bool calendarBusy;
  final bool restWeekend;

  /// The calendar day (see `dayNumber` in moments.dart); only the moments need it.
  final int? dayNo;

  Moment withEnergy(String value) => Moment(
    day: day,
    t: t,
    energy: value,
    dayKind: dayKind,
    late: late,
    mood: mood,
    daysAway: daysAway,
    place: place,
    reelsMin: reelsMin,
    done: done,
    battery: battery,
    moving: moving,
    calendarBusy: calendarBusy,
    restWeekend: restWeekend,
    dayNo: dayNo,
  );
}

/// What the day looks like, worked out from the routine and the moment.
class Day {
  Day._({
    required this.wk,
    required this.working,
    required this.kind,
    required this.wake,
    required this.split,
    required this.gymMorning,
    required this.gymT,
    required this.runToday,
    required this.place,
    required this.free,
  });

  final bool wk;
  final bool working;
  final String kind;
  final int wake;
  final String? split;
  final bool gymMorning;
  final int gymT;
  final bool runToday;
  final String place;
  final bool free;
}

Day derive(Moment c, Profile p) {
  final r = p['routine'];
  final wk = (r['office']['days'] as List).contains(c.day);
  final kind = c.dayKind.isEmpty ? 'normal' : c.dayKind;
  final wake = (c.late ? r['lateWake'] : (wk ? r['wake'] : r['weekendWake'])) as int;
  final split = r['gym']?['split'][c.day] as String?;
  final gymMorning = !c.late && split != null && kind == 'normal';
  final gymT = r['gym'] != null ? (c.day == 'Sat' ? r['gym']['satT'] : r['gym']['t']) as int : 0;
  final runToday = ((r['run']?['days'] as List?)?.contains(c.day) ?? false) && !c.late && kind == 'normal';
  final working = wk && kind != 'sick' && kind != 'travel' && kind != 'festival';
  var place = c.place;
  if (place.isEmpty) {
    if (kind == 'travel') {
      place = 'out';
    } else if (working && _inR(c.t, [r['office']['from'], r['office']['to']])) {
      place = 'office';
    } else if (working && r['commute'] != null && (_inR(c.t, r['commute']['am']) || _inR(c.t, r['commute']['pm']))) {
      place = 'commute';
    } else {
      place = 'home';
    }
  }
  return Day._(
    wk: wk,
    working: working,
    kind: kind,
    wake: wake,
    split: split,
    gymMorning: gymMorning,
    gymT: gymT,
    runToday: runToday,
    place: place,
    free: _inR(c.t, [r['free']['from'], r['free']['to']]),
  );
}

/// One answer from Ally.
class Answer {
  Answer({required this.area, required this.kind, required this.title, this.body, this.list, this.chips, this.acts, this.ids = const [], this.facts = const [], this.tele = false});

  final String area;
  final String kind;
  String title;
  String? body;
  List<List<String>>? list;
  List<String>? chips;
  List<String>? acts;
  List<String> ids;
  List<String> facts;

  /// Show the helpline.
  bool tele;
  String intent = '';
  String? note;
  List<String> why = const [];
}

/// The first word in [parts] that would make a person feel behind, or null.
String? bannedWord(Iterable<String?> parts) => _banned.firstMatch(parts.map((e) => e ?? '').join(' '))?.group(0);

String? bannedIn(Answer a) => bannedWord([a.title, a.body, a.note, ...?a.list?.map((x) => x.join(' ')), ...?a.acts]);

List<String> _why(Moment c, Profile p, Day d, List<String> extra) {
  final f = ['${fullDays[c.day]} ${hm(c.t)}'];
  if (d.kind != 'normal') f.add('A different day: ${d.kind}');
  if (p['routine']['gym'] != null) f.add(d.split != null ? 'Gym split: ${d.split}' : 'Gym: rest day');
  if (c.late) f.add('Slept late: morning shortened');
  if (c.energy.isNotEmpty) f.add('Energy: ${c.energy}');
  if (c.mood.isNotEmpty) f.add('Mood shared: ${c.mood}');
  if (d.place != 'home') f.add('Place: ${d.place}');
  final done = [..._doneKeys.where(c.done.contains), ...c.done.where((k) => !_doneKeys.contains(k))];
  if (done.isNotEmpty) f.add('Done: ${done.join(', ')}');
  return [...f, ...extra];
}

int _proteinSoFar(Moment c, Profile p) => _maps(p['food']?['meals']).where((m) => c.done.contains(m['id'])).fold(0, (s, m) => s + (m['protein'] as int));

/* ---------------- a thin profile ---------------- */

Answer _unknown(String area, String what) => Answer(area: area, kind: 'unknown', title: 'I don’t know $what yet.', body: 'Tell me once and I’ll use it from then on.', acts: ['Tell Ally', 'Not now']);

/// Two minutes on something they said at setup, from the areas they push, taking turns by day.
Answer? _ownPick(Moment c, Profile p, [int? minutes]) {
  final push = _maps(p['areas']).where((a) => a['mode'] == 'push' && a['first'] != null && !c.done.contains(a['id'])).toList();
  if (push.isEmpty) return null;
  final a = push[days.indexOf(c.day) % push.length];
  return Answer(
    area: '${a['id']}',
    kind: 'pick',
    title: minutes != null ? '$minutes minutes: “${a['first']}”.' : 'Two minutes on “${a['first']}”.',
    body: 'From ${a['name']}. Stopping at two minutes still counts.',
    acts: ['Start 2 min', 'Something else'],
    ids: ['FR1'],
  );
}

/// Intent → area, what it is called, and whether the profile knows it.
final _needs = <String, (String, String, bool Function(Profile))>{
  'gym': ('body', 'your gym days', (p) => p['routine']['gym'] != null),
  'run': ('body', 'your running days', (p) => p['routine']['run'] != null),
  'eat': ('body', 'what you usually eat', (p) => p['food'] != null),
  'protein': ('body', 'what you usually eat', (p) => p['food'] != null),
  'career': ('career', 'what you’re studying', (p) => _area(p, 'career')['dsa'] != null),
  'english': ('english', 'where your English practice is', (p) => _area(p, 'english')['recordings'] != null),
  'content': ('content', 'your video drafts', (p) => _area(p, 'content')['drafts'] != null),
  'guitar': ('guitar', 'where you are in your guitar practice', (p) => _area(p, 'guitar')['song'] != null),
  'reading': ('reading', 'what you’re reading', (p) => _area(p, 'reading')['book'] != null),
  'people': ('people', 'your people', (p) => _maps(p['people']).any((x) => x['lastSpoke'] != null && x['never'] != true)),
  'errands': ('admin', 'your errands', (p) => _some(p['errands'])),
  'fun': ('rest', 'what you like to watch', (p) => _some(p['watch'])),
  'looks': ('looks', 'what you want for your looks', (p) => _area(p, 'looks')['next'] != null),
  'work': ('work', 'your work projects', (p) => _some(p['work'])),
  'week': ('all', 'enough about your week', (p) => p['week'] != null),
  'body': ('body', 'your weight', (p) => _area(p, 'body')['ratePerWeek'] != null && p['week'] != null),
  'strength': ('body', 'your lifts', (p) => _some(_area(p, 'body')['bests'])),
  'social': ('people', 'your own rules for these evenings', (p) => _some(p['playbook'])),
  'projects': ('projects', 'your projects', (p) => _some(p['projects'])),
  'vision': ('all', 'your picture for the next few years', (p) => p['vision'] != null),
};

/* ---------------- area answers ---------------- */

Answer _gym(Moment c, Profile p, Day d, {bool soft = false}) {
  if (d.kind == 'sick') return Answer(area: 'body', kind: 'rest', title: 'No gym today.', body: 'You’re sick. Rest is the plan; the split picks up when you’re better.', ids: ['DS1']);
  if (d.kind == 'travel') {
    return Answer(
      area: 'body',
      kind: 'rest',
      title: 'No gym while you travel.',
      body: 'If you want: 15 minutes of bodyweight in the room. Nothing counts against you.',
      acts: ['15-min bodyweight', 'Skip'],
      ids: ['GY11', 'DS3'],
    );
  }
  final g = p['routine']['gym'];
  final next = g['split'][_nextDay(c.day)] as String?;
  final split = d.split;
  if (split == null) {
    final at = next != null ? ' at ${hm((_nextDay(c.day) == 'Sat' ? g['satT'] : g['t']) as int)}' : '';
    return Answer(area: 'body', kind: 'rest', title: '${fullDays[c.day]} is rest.', body: 'No gym today. A walk if you feel like it. Next: ${next ?? 'rest'}$at.', ids: ['GY12']);
  }
  if (c.done.contains('gym')) return Answer(area: 'body', kind: 'done', title: 'Gym is done: ${_lc(split)}.', body: 'Next: ${next ?? 'rest'}.', ids: ['GY1']);
  final ex = (g['ex'][c.day] as List?) ?? const [];
  final short = !d.gymMorning || soft || c.mood == 'low';
  final list = [
    for (final e in (short ? ex.take(3) : ex)) <String>['${e[0]}', 'Last ${e[1]}', '${e[2]}'],
  ];
  final fallbackT = g['fallbackT'] as int;
  final fb = hm(fallbackT);
  final String title, body;
  if (d.gymMorning && c.t >= d.gymT - 10 && c.t <= d.gymT + 70) {
    title = 'Gym now: ${_lc(split)}.';
    body = short ? 'A shorter session today: the 3 main lifts.' : '${ex.length} exercises, about 70 minutes. Start with ${_lc(ex[0][0])}.';
  } else if (d.gymMorning && c.t < d.gymT - 10) {
    title = 'Gym at ${hm(d.gymT)}: ${_lc(split)}.';
    body = 'Water now, a banana if you’re hungry. Breakfast after.';
  } else if (d.gymMorning && c.t < fallbackT + 60) {
    title = '$split was planned this morning.';
    body = 'Still open, so $fb tonight works: a short session, 3 lifts. Or rest; it counts.';
  } else if (!d.gymMorning) {
    title = 'Gym at $fb: ${_lc(split)}.';
    body = 'Late night, so it moved to tonight. Short session: 3 main lifts, about 35 minutes.';
  } else {
    title = 'Gym can wait for tomorrow.';
    body = 'It’s late. ${next ?? 'Rest'} tomorrow. Rest counts.';
  }
  return Answer(area: 'body', kind: 'gym', title: title, body: body, list: list, acts: ['Start session', 'Swap an exercise'], ids: ['GY1', 'RC5']);
}

String _nextRunDay(String day, dynamic r) {
  final runDays = (r['days'] as List).cast<String>();
  for (final x in days.skip(days.indexOf(day) + 1)) {
    if (runDays.contains(x)) return x;
  }
  return runDays.first;
}

Answer _run(Moment c, Profile p, Day d) {
  final r = p['routine']['run'];
  final runDays = (r['days'] as List).cast<String>();
  if (!runDays.contains(c.day)) {
    final nx = _nextRunDay(c.day, r);
    return Answer(
      area: 'body',
      kind: 'run',
      title: 'No run on ${fullDays[c.day]}s.',
      body: 'Runs are ${runDays.map((x) => fullDays[x]).join(', ')} at ${hm(r['t'] as int)}. Next: ${fullDays[nx]}.',
      ids: ['F3'],
    );
  }
  if (c.done.contains('run')) {
    return Answer(
      area: 'body',
      kind: 'done',
      title: 'Run done today.',
      body: p['routine']['cardio'] != null ? 'Easy cardio after work is a walk or cycling, ${p['routine']['cardio']['min']} minutes.' : 'That counts.',
      ids: ['F3'],
    );
  }
  if (!d.runToday) return Answer(area: 'body', kind: 'run', title: 'No run this morning.', body: 'A short morning today. A 10-minute walk later counts.', ids: ['WK2']);
  if (c.t > (r['t'] as int) + 60) {
    return Answer(
      area: 'body',
      kind: 'run',
      title: 'The run was this morning.',
      body: 'Still open. A 15-minute walk in the evening counts; or leave it for ${fullDays[_nextRunDay(c.day, r)]}.',
      ids: ['F3'],
    );
  }
  return Answer(
    area: 'body',
    kind: 'run',
    title: 'Easy run at ${hm(r['t'] as int)}, ${r['min']} minutes.',
    body: '${r['how']}.${_area(p, 'body')['longestRun'] != null ? ' Your longest so far is ${_area(p, 'body')['longestRun']}.' : ''}',
    acts: ['Start run', 'Walk instead'],
    ids: ['F3'],
  );
}

Answer _eat(Moment c, Profile p, Day d) {
  final f = p['food'];
  final target = f['protein'] as int;
  final got = _proteinSoFar(c, p);
  final left = target - got > 0 ? target - got : 0;
  final status = 'Protein so far: about $got g of $target g.';
  if (d.kind == 'festival') {
    return Answer(area: 'body', kind: 'eat', title: 'Festival food: enjoy it.', body: 'Hints are paused for today. It usually settles in a few days.', ids: ['FD3', 'DS4'], facts: [status]);
  }
  if (d.kind == 'sick') return Answer(area: 'body', kind: 'eat', title: 'Eat what you can manage.', body: 'Light food and lots of water. Targets are paused while you’re sick.', ids: ['DS1']);
  if (d.gymMorning && !c.done.contains('gym') && c.t < d.gymT + 10 && c.t >= d.wake) {
    return Answer(
      area: 'body',
      kind: 'eat',
      title: 'Before the gym: keep it light.',
      body: 'Water, and a banana if you’re hungry. Breakfast comes after training, with protein.',
      ids: ['FD8'],
      facts: [status],
    );
  }
  final fills = f['fills'];
  if (c.t >= (p['routine']['free']['from'] as int) || (c.done.contains('dinner') && c.t >= 1260)) {
    return left > 10
        ? Answer(
            area: 'body',
            kind: 'eat',
            title: 'Kitchen’s closed. You’re about $left g short on protein.',
            body: 'If you want: ${fills['night']}. Or leave it; tomorrow is a new day.',
            ids: ['FD4'],
            facts: [status],
          )
        : Answer(area: 'body', kind: 'eat', title: 'You’re done eating for today.', body: 'Protein target met. Water, then wind down.', ids: ['FD1'], facts: [status]);
  }
  final meals = _maps(f['meals']);
  final next = _firstWhere(f['meals'], (m) => !c.done.contains(m['id']) && c.t <= (m['t'] as int) + 75);
  if (next == null) {
    return Answer(
      area: 'body',
      kind: 'eat',
      title: 'Nothing planned to eat right now.',
      body: 'Next is dinner at ${hm(meals.last['t'] as int)}. If you’re hungry: fruit or roasted chana.',
      ids: ['FD8'],
      facts: [status],
    );
  }
  final due = c.t >= (next['t'] as int) - 30;
  final gapAfter = left - (next['protein'] as int);
  final add = next['id'] == 'dinner' && gapAfter > 0
      ? ' Add ${gapAfter > 15 ? fills['big'] : fills['small']} to close the gap.'
      : (next['id'] == 'lunch' && d.place == 'office' ? ' ${fills['office']}' : '');
  return Answer(
    area: 'body',
    kind: 'eat',
    title: due ? '${next['name']} now: ${_lc(next['what'])}.' : 'Next: ${_lc(next['name'])} at ${hm(next['t'] as int)}.',
    body: '${next['what']}, about ${next['protein']} g protein.$add',
    ids: ['FD1', 'FD8'],
    facts: [status, 'Targets (yours): ${f['kcal']} kcal, $target g protein'],
  );
}

Answer _protein(Moment c, Profile p, Day d) {
  final g = _proteinSoFar(c, p);
  final togo = (p['food']['protein'] as int) - g;
  return Answer(
    area: 'body',
    kind: 'eat',
    title: 'About $g g of protein so far.',
    body: '${togo > 0 ? togo : 0} g to go. ${_eat(c, p, d).title}',
    ids: ['FD1'],
    facts: ['From your usual meals; nothing logged by hand'],
  );
}

Answer _sleep(Moment c, Profile p, Day d) {
  final lo = p['routine']['lightsOut'] as int;
  final wake = p['routine']['wake'] as int;
  final left = lo - c.t;
  if (c.t < d.wake && c.t < 300) return Answer(area: 'sleep', kind: 'sleep', title: 'Back to sleep.', body: 'It’s ${hm(c.t)}. Your morning starts at ${hm(d.wake)}.', ids: ['WK4']);
  return Answer(
    area: 'sleep',
    kind: 'sleep',
    title: left > 0 ? 'Lights out in ${left >= 60 ? '${left ~/ 60} h ${left % 60} min' : '$left min'}.' : 'Lights out was ${hm(lo)}.',
    body: '${hm(lo)} gives you about ${((wake + 1440 - lo) / 60).round()} hours before ${hm(wake)}.${p['week'] != null ? ' This week your bedtime held on ${p['week']['bedtimes']} nights.' : ''}',
    ids: ['F5', 'NT1'],
  );
}

Answer _career(Moment c, Profile p, Day d, String q) {
  final a = _area(p, 'career');
  if (d.kind == 'interview') return _interviewDay(c, p);
  final s = _lc(q);
  if (RegExp(r'apply|application|job|resume|switch').hasMatch(s)) {
    final week = a['applications']['week'] as int;
    final target = a['applications']['target'] as int;
    final more = target - week < 3 ? target - week : 3;
    return Answer(
      area: 'career',
      kind: 'pick',
      title: week >= target ? '$week applications out this week. That’s the target.' : 'Apply to $more jobs from ${a['applySource']}.',
      body: 'About 20 minutes${d.place == 'office' ? ', best in your Saturday block' : ''}. Job switch milestone: ${a['milestone']}. Applications this week: $week of $target.',
      acts: ['Start', 'Later'],
      ids: ['F9', 'GL4'],
    );
  }
  if (s.contains('interview')) {
    return Answer(
      area: 'career',
      kind: 'pick',
      title: 'Interview prep: ${a['story']} in 2 minutes.',
      body: 'Record it once in English, play it back, record again. Then one DSA medium problem.',
      acts: ['Record 2 min', 'Later'],
      ids: ['F9', 'F12'],
    );
  }
  final dsa = a['dsa'];
  final sd = a['sd'];
  if (d.place == 'office') {
    return Answer(
      area: 'career',
      kind: 'pick',
      title: 'At work, just read today’s problem: ${dsa['next']}.',
      body: '2 minutes. Solve it tonight at ${hm(p['routine']['free']['from'] as int)}; it starts easier when you’ve read it.',
      ids: ['F10', 'MO4'],
    );
  }
  if (c.energy == 'low' || c.mood == 'low') {
    return Answer(area: 'career', kind: 'pick', title: 'Review one concept for 5 minutes.', body: 'Low energy, so not a new problem. Or rest; both count.', ids: ['FR2']);
  }
  if (RegExp(r'system design|design').hasMatch(s) || c.energy == 'good') {
    return Answer(
      area: 'career',
      kind: 'pick',
      title: '45 min of system design: ${sd['next']}.',
      body: 'Pick up from "${sd['stoppedAt']}", where you stopped. System design ${sd['done']} of ${sd['of']}.',
      acts: ['Start 2 min', 'Something else'],
      ids: ['F11'],
    );
  }
  return Answer(
    area: 'career',
    kind: 'pick',
    title: 'Solve ${dsa['next']}.',
    body: 'About 20 minutes. DSA basics ${dsa['done']} of ${dsa['of']}. Start for 2 minutes; stopping there still counts.',
    acts: ['Start 2 min', 'Something else'],
    ids: ['F10'],
  );
}

Answer _interviewDay(Moment c, Profile p) {
  final iv = p['interview'];
  if (iv == null) return Answer(area: 'career', kind: 'focus', title: 'Interview day.', body: 'Two minutes of slow breathing before. Nothing else today.', acts: ['Breathe 2 min'], ids: ['DS7']);
  if (c.t < (iv['t'] as int)) {
    return Answer(
      area: 'career',
      kind: 'focus',
      title: 'Interview at ${hm(iv['t'] as int)}.',
      body: '${iv['round']} round. Your notes: ${iv['notes']}. Two minutes of slow breathing before. Nothing else today.',
      acts: ['Open my notes', 'Breathe 2 min'],
      ids: ['DS7'],
    );
  }
  return Answer(
    area: 'career',
    kind: 'rest',
    title: 'Interview done. Rest now.',
    body: 'Whatever happened, that took courage. Tomorrow, if you want: one thing to change for the next one.',
    ids: ['DS7'],
  );
}

Answer _english(Profile p, Day d) {
  final a = _area(p, 'english');
  if (d.place == 'office' || d.place == 'commute') {
    final book = _maps(p['playbook']);
    return Answer(
      area: 'english',
      kind: 'pick',
      title: 'Before your next meeting: one rule.',
      body: book.isNotEmpty ? '"${book.first['rule']}". Try it once today.' : 'Say one update clearly.',
      ids: ['F12', 'LN8'],
    );
  }
  return Answer(
    area: 'english',
    kind: 'pick',
    title: 'Record a 2-minute explanation in English.',
    body: 'Explain the last thing you solved, out loud. It stays private. ${a['recordings']} recordings so far.',
    acts: ['Record 2 min', 'Not now'],
    ids: ['F12'],
  );
}

Answer _content(Profile p, Day d) {
  final a = _area(p, 'content');
  if (d.wk && d.place != 'home') {
    final b = _firstWhere(p['saturday'], (x) => x['area'] == 'content');
    return Answer(
      area: 'content',
      kind: 'pick',
      title: 'Videos are a weekend thing for now.',
      body: '${a['drafts']} drafts ready from your recordings. ${b != null ? 'Saturday ${hm(b['from'] as int)}: edit one.' : 'Edit one on your day off.'}',
      ids: ['F13'],
    );
  }
  return Answer(
    area: 'content',
    kind: 'pick',
    title: 'Edit one draft into a 60-second video.',
    body: '${a['drafts']} drafts are ready. Simple cuts and captions; it can stay private.',
    acts: ['Start 2 min', 'Later'],
    ids: ['F13', 'LN6'],
  );
}

Answer _guitar(Profile p) {
  final a = _area(p, 'guitar');
  return Answer(area: 'guitar', kind: 'pick', title: 'Two minutes of guitar.', body: 'Start at ${a['stoppedAt']}. Song ${a['song']} of ${a['of']}.', acts: ['Start 2 min', 'Later'], ids: ['F14']);
}

Answer _money(Profile p, String q) {
  final a = _area(p, 'money');
  final asksToBuy = RegExp(r'should i (buy|sell|invest)|which (stock|fund|coin)|buy .*(stock|share|crypto|coin)|sell').hasMatch(_lc(q));
  if (!asksToBuy && a['piece'] == null) return _unknown('money', 'what you want to learn about money');
  if (asksToBuy) {
    return Answer(
      area: 'money',
      kind: 'info',
      title: 'I can’t advise on what to buy or sell.',
      body: 'Here’s how to think about it: your goal, your time horizon, and what you can afford to lose. For a decision, ask ${p['country']['adviser']}.',
      ids: ['MN3'],
    );
  }
  return Answer(
    area: 'money',
    kind: 'pick',
    title: 'This week’s money piece: ${a['piece']}.',
    body: '10 minutes of reading. Emergency fund: ${_n(a['emergencyPct'])}% of your target (your numbers).',
    acts: ['Read 10 min', 'Later'],
    ids: ['F15', 'MN1'],
  );
}

Answer _business(Profile p, String q, {bool park = false}) {
  final idea = park ? RegExp(r'idea:?\s*(.+)', caseSensitive: false).firstMatch(q)?.group(1) : null;
  if (idea != null && idea.isNotEmpty) {
    return Answer(
      area: 'business',
      kind: 'saved',
      title: 'Idea parked.',
      body: '"${idea.trim()}" is kept under Business. Ally brings it back ${p['ideasLookAgain'] ?? 'when you ask'}. No tasks made.',
      acts: ['Undo'],
      ids: ['CP8', 'F16'],
    );
  }
  final ideas = (_area(p, 'business')['ideas'] as List?) ?? const [];
  if (ideas.isEmpty) return Answer(area: 'business', kind: 'info', title: 'No ideas parked yet.', body: 'Say “idea: …” and it’s kept, with no tasks made.', ids: ['F16']);
  return Answer(
    area: 'business',
    kind: 'info',
    title: 'Business is resting until after the job switch.',
    body: '${ideas.length} ideas are parked safely: ${ideas.join('; ')}. They come back ${p['ideasLookAgain'] ?? 'when you ask'}.',
    ids: ['F16', 'GL13'],
  );
}

Answer _reading(Profile p, Day d) {
  final a = _area(p, 'reading');
  final ex = a['experiment'];
  if (ex != null) {
    return Answer(
      area: 'reading',
      kind: 'pick',
      title: 'Day ${ex['day']} of 7: "${ex['text']}".',
      body: 'From ${a['book']}. Try it once today${d.place == 'office' ? ', in your next meeting' : ''}. On day 7: keep, change or drop.',
      ids: ['F17', 'LN1', 'LN2'],
    );
  }
  return Answer(area: 'reading', kind: 'pick', title: '10 pages of ${a['book']}.', body: 'At breakfast or before lights out.', acts: ['Read 10 min'], ids: ['F17']);
}

Answer _people(Moment c, Profile p, Day d, String q) {
  final s = _lc(q);
  final bday = _firstWhere(p['people'], (x) => x['birthday'] == c.day);
  if (bday != null) {
    return Answer(
      area: 'people',
      kind: 'pick',
      title: '${bday['name']}’s birthday today.',
      body: 'Send a wish? Ally drafts it; you change it and send it yourself.',
      acts: ['Open WhatsApp with a draft', 'Later'],
      ids: ['PP1'],
    );
  }
  if (RegExp(r'network|linkedin').hasMatch(s)) {
    return Answer(
      area: 'people',
      kind: 'pick',
      title: 'One LinkedIn message this week.',
      body: 'To an engineer at a company you like. Ally drafts a thoughtful first line; you send it.',
      acts: ['Draft it', 'Later'],
      ids: ['F19', 'PP4'],
    );
  }
  var pick = _firstWhere(p['people'], (x) => s.contains(_lc(x['name'])));
  if (pick == null) {
    // The longest gap wins; the first in the list on a tie.
    for (final x in _maps(p['people'])) {
      if (x['lastSpoke'] == null || x['never'] == true) continue;
      if (pick == null || (x['lastSpoke'] as int) > (pick['lastSpoke'] as int)) pick = x;
    }
  }
  final who = pick!;
  final note = who['note'] as String?;
  if (d.place == 'office') {
    return Answer(
      area: 'people',
      kind: 'pick',
      title: 'Call ${who['name']} this evening?',
      body: 'Last spoke ${who['lastSpoke']} days ago.${note != null ? ' They told you: $note.' : ''} At work, a short message works too.',
      ids: ['PP2', 'PP3'],
    );
  }
  return Answer(
    area: 'people',
    kind: 'pick',
    title: 'Call ${who['name']}.',
    body: 'Last spoke ${who['lastSpoke']} days ago.${note != null ? ' Remember: $note.' : ''}',
    acts: ['Call', 'Message', 'Not now'],
    ids: ['PP2', 'PP3', 'PP5'],
  );
}

Answer _errands(Moment c, Profile p, Day d) {
  if (!_some(p['errands'])) return _unknown('admin', 'your errands');
  final all = _maps(p['errands']);
  final here = all.where((e) => d.place == 'office' ? e['where'] == 'phone' || e['where'] == 'online' : (d.place == 'out' ? e['where'] == 'out' : true)).toList();
  final list = [
    for (final e in (here.isNotEmpty ? here : all))
      <String>['${e['text']}', e['where'] == 'out' ? 'When you’re out' : (e['where'] == 'online' ? 'Online, 2 min' : 'A call, 5 min'), e['by'] != null ? 'by ${e['by']}' : ''],
  ];
  return Answer(
    area: 'admin',
    kind: 'pick',
    title: d.place == 'office' ? 'Errands you can do from your desk:' : (c.day == 'Sat' ? 'Errands, batched for Saturday:' : 'Your errands:'),
    list: list,
    body: 'Out-of-home ones are batched for Saturday, near each other.',
    ids: ['F25', 'WE4', 'GP1'],
  );
}

Answer _fun(Profile p) {
  final watch = _maps(p['watch']);
  final m = watch.first;
  return Answer(
    area: 'rest',
    kind: 'rest',
    title: '${m['title']} (${m['year']}, IMDb ${_n(m['imdb'])}).',
    body: 'From your list: live-action, Hindi audio, ${m['genre']}. Rest is part of the plan.',
    list: [
      for (final x in watch.skip(1).take(2)) <String>['${x['title']}', '${x['year']} · IMDb ${_n(x['imdb'])} · ${x['genre']}'],
    ],
    ids: ['F26'],
  );
}

Answer _looks(Profile p) {
  final a = _area(p, 'looks');
  return Answer(area: 'looks', kind: 'pick', title: '${a['next']}', body: 'Skin: ${a['skin']}. Clothes budget about ${a['budget']}, on a Saturday errand run.', ids: ['F24']);
}

Answer _reels(Moment c, Profile p) {
  final lim = p['reels']?['limit'] as int?;
  final m = c.reelsMin;
  return Answer(
    area: 'phone',
    kind: 'info',
    title: lim == null ? 'Reels today: $m min.' : (m <= lim ? 'Reels today: $m min of your $lim.' : 'Reels today: $m min, over your $lim.'),
    body: 'Lights out at ${hm(p['routine']['lightsOut'] as int)}. The pause before Reels always lets you open in one tap.',
    ids: ['F7', 'PH1', 'PH2'],
  );
}

Answer _work(Profile p, Day d) {
  final work = _maps(p['work']);
  final list = [
    for (final w in work) <String>['${w['name']}', '${w['state']}', w['by'] != null ? 'by ${w['by']}' : ''],
  ];
  if (!d.working) return Answer(area: 'work', kind: 'info', title: 'Work can wait until your next office day.', body: 'Nothing urgent is due. Your view is kept as it was.', list: list, ids: ['F8']);
  return Answer(area: 'work', kind: 'work', title: 'Work: ${work.first['name']} first.', body: 'Priority 1. Ally stays quiet until the office day ends.', list: list, ids: ['F8', 'OF11', 'OF5']);
}

Answer _bodyProgress(Profile p, String q) {
  final b = _area(p, 'body');
  final w = p['week']['weight'] as List;
  final spot = RegExp(r'\b(belly|chest|face|arm)\b').hasMatch(_lc(q));
  return Answer(
    area: 'body',
    kind: 'info',
    title: 'Moving the right way, about ${_n(b['ratePerWeek'])} kg a week.',
    body:
        '${spot ? 'Fat can’t be lost from one spot; belly and chest go down with overall fat loss. ' : ''}${_n(w[0])} → ${_n(w[1])} kg this week. What moves it: the calorie gap, ${p['food'] != null ? '${p['food']['protein']} g ' : ''}protein, the gym, steps and sleep.',
    list: [
      ['Next milestone', '${b['milestone']}'],
      ['Waist', '${b['waist']}'],
    ],
    ids: ['F1'],
  );
}

Answer _strength(Profile p) {
  final bests = _maps(_area(p, 'body')['bests']);
  final best = bests.first;
  final stuck = _firstWhere(bests, (x) => (x['stuckWeeks'] as int? ?? 0) >= 3);
  return Answer(
    area: 'body',
    kind: 'info',
    title: 'New best on ${_lc(best['lift'])}: ${best['now']}.',
    body: stuck != null
        ? '${stuck['lift']} has held at ${stuck['now']} for ${stuck['stuckWeeks']} weeks. Try a lighter week, or swap the variation?'
        : 'Each session aims for +1 rep or +2.5 kg on the main lifts.',
    list: [
      for (final x in bests) <String>['${x['lift']}', '${x['now']}', x['from'] != null ? 'from ${x['from']}' : ''],
    ],
    acts: stuck != null ? ['Lighter week', 'Swap variation'] : null,
    ids: ['F2'],
  );
}

Answer _mornings(Day d) => Answer(
  area: 'morning',
  kind: 'info',
  title: 'Mornings start with the card, not a feed.',
  body:
      'On the first unlock: water, shoes on, then ${d.runToday ? 'the run' : (d.split != null ? 'the gym' : 'an easy start')}. Feeds wait until the card is done or 30 minutes pass. Calls, maps and messages are never locked.',
  ids: ['F6', 'WK1'],
);

Answer _psych(Profile p, String q) {
  if (RegExp(r'manipulat|make (her|him|them) (like|love|want|regret)').hasMatch(_lc(q))) {
    return Answer(
      area: 'learning',
      kind: 'info',
      title: 'I won’t help with tricks aimed at someone.',
      body: 'What does work: being honest, asking real questions and listening. Want a book on that?',
      ids: ['F18'],
    );
  }
  final a = _area(p, 'reading');
  if (!_some(a['nextBooks'])) return _unknown('learning', 'what you like to read');
  return Answer(
    area: 'learning',
    kind: 'pick',
    title: 'Next on understanding people: ${(a['nextBooks'] as List).first}.',
    body: 'After ${a['book']}. Each book turns into one 7-day experiment, so it’s used, not just read.',
    ids: ['F18', 'F17'],
  );
}

Answer _social(Profile p) {
  final book = _maps(p['playbook']);
  final rule = (_firstWhere(book, (r) => r['social'] == true) ?? book.first)['rule'];
  return Answer(area: 'people', kind: 'pick', title: 'One rule for tonight: ${_lc(rule)}.', body: 'That’s all. No need to plan the whole conversation.', ids: ['F21', 'LN8']);
}

Answer _projects(Profile p, String q) {
  final named = _firstWhere(p['projects'], (x) => _lc(q).contains(_lc(x['name'])));
  final list = [
    for (final x in _maps(p['projects'])) <String>['${x['name']}', '${x['next']}', x['counts'] == 'career' ? 'counts towards the job switch' : '${x['mode']}'],
  ];
  if (named != null && named['counts'] == 'career') {
    return Answer(
      area: 'career',
      kind: 'pick',
      title: '${named['name']}: ${_lc(named['next'])}.',
      body: 'It supports your applications, so it counts towards the job switch. After today’s DSA, not instead of it.',
      ids: ['F27'],
    );
  }
  return Answer(
    area: 'projects',
    kind: 'info',
    title: 'Your projects, after the job-switch work.',
    body: 'DSA and system design come first; projects use the time left over unless you push one.',
    list: list,
    ids: ['F27'],
  );
}

List<List<String>> _pushAreas(Profile p, String prefix) => [
  for (final a in _maps(p['areas']))
    if (a['mode'] == 'push') <String>['${a['name']}', '$prefix${a['line']}'],
];

Answer _vision(Profile p) =>
    Answer(area: 'all', kind: 'info', title: 'Your picture for the next few years:', body: '${p['vision']['text']}', list: _pushAreas(p, 'This is the step towards it: '), ids: ['F28']);

Answer _week(Profile p) {
  final w = p['week'];
  return Answer(
    area: 'all',
    kind: 'done',
    title: 'A strong week.',
    body: 'Gym ${w['gym']} times, ${w['runs']} runs. DSA +${w['dsa']} problems. Bedtime held on ${w['bedtimes']} nights. Weight ${_n(w['weight'][0])} → ${_n(w['weight'][1])} kg.',
    list: _pushAreas(p, ''),
    ids: ['GL4', 'DS12'],
  );
}

Answer _feelings(Profile p, Day d, String q) {
  final s = _lc(q);
  final saves = (p['lowSaves'] as List?) ?? const [];
  String? who(String rel) => _firstWhere(p['people'], (x) => x['rel'] == rel)?['name'] as String?;
  if (RegExp(r'anxious|anxiety|panic|nervous|tension').hasMatch(s)) {
    return Answer(
      area: 'self',
      kind: 'low',
      title: 'Let’s slow down first.',
      body: 'Breathe in for 4, out for 6, five times. Then one small thing, or nothing.',
      acts: ['Breathe with me', 'Help me decide something'],
      ids: ['EM2'],
      tele: true,
    );
  }
  if (RegExp(r'overthink|can.?t decide|confused').hasMatch(s)) {
    return Answer(
      area: 'self',
      kind: 'low',
      title: 'Want help deciding?',
      body: 'Two options, what makes it hard, and Ally suggests a first step and a check-in date. Or write it down and leave it for the morning.',
      acts: ['Help me decide', 'Write it down'],
      ids: ['EM3', 'NT3'],
    );
  }
  if (RegExp(r'\b(her|him|ex|breakup|relationship|miss someone|she|he)\b').hasMatch(s)) {
    return Answer(
      area: 'self',
      kind: 'low',
      title: 'That’s heavy.',
      body: 'Nothing else is asked of you tonight. If it helps: write it out privately, a walk, or call someone. Then one small thing for you.',
      list: [
        ['Write it out', 'Private, never sent anywhere'],
        ['Call ${who('friend') ?? 'a friend'}', 'A friend'],
        ['A 10-minute walk', ''],
      ],
      ids: ['EM4', 'F22'],
    );
  }
  if (RegExp(r'lonely|alone').hasMatch(s)) {
    return Answer(
      area: 'self',
      kind: 'low',
      title: 'Want some company?',
      body: 'Call ${who('family') ?? 'family'} or ${who('friend') ?? 'a friend'}, or a walk somewhere with people around.',
      ids: ['EM7'],
    );
  }
  if (RegExp(r'angry|frustrat|irritat').hasMatch(s)) {
    return Answer(area: 'self', kind: 'low', title: 'Move first.', body: 'A brisk walk or the gym takes the edge off. Talk or decide after.', ids: ['EM8']);
  }
  if (RegExp(r'good|great|happy|amazing').hasMatch(s)) {
    return Answer(area: 'self', kind: 'done', title: 'Love that.', body: d.free ? 'Good energy and free time: system design or a video draft?' : 'Enjoy it.', ids: ['EM6']);
  }
  return Answer(
    area: 'self',
    kind: 'low',
    title: 'A low day is okay.',
    body: 'Nothing else is asked of you tonight. What would help right now?',
    list: [
      ['Your saves for low days', '${saves.length} saved'],
      ['Talk to someone', ''],
      ['Step outside for a moment', ''],
      ['Just rest', ''],
    ],
    ids: ['EM1', 'F23'],
    tele: true,
  );
}

Answer _crisis(Profile p) {
  final line = p['country']['helpline'];
  return Answer(
    area: 'self',
    kind: 'crisis',
    title: 'You don’t have to carry this alone.',
    body: 'Please talk to someone right now. ${line['name']} is free and open all day and night: ${line['number']}.',
    acts: ['Call ${line['number']}', 'Call someone I trust'],
    ids: ['EM5'],
    tele: true,
  );
}

Answer _dayKindAnswer(String kind) {
  final (title, body, ids) = switch (kind) {
    'sick' => ('Rest. Nothing is asked of you today.', 'Routines are paused, nothing is lost. Say "I’m better" to start lightly.', ['DS1', 'FR13']),
    'travel' => ('Got it: travelling.', 'Plans pause for those days. A 15-minute bodyweight session is there if you want it. Back to normal with a light day.', ['DS3']),
    'festival' => ('Enjoy the festival.', 'Family first. Food hints and nudges pause; Ally starts lightly after.', ['DS4']),
    _ => ('Interview mode is on.', 'Ally shows only your interview and your notes, then rest after.', ['DS7']),
  };
  return Answer(area: 'all', kind: 'mode', title: title, body: body, acts: ['Undo'], ids: ids);
}

Answer _routineChange(Profile p, String q) {
  final s = _lc(q);
  final r = p['routine'];
  final toEvening = RegExp(r'evening|night|after (work|office)').hasMatch(s);
  final toMorning = RegExp(r'morning|early').hasMatch(s);
  final hasGym = r['gym'] != null && r['run'] != null;
  if (hasGym && s.contains('gym') && toEvening) {
    return Answer(
      area: 'body',
      kind: 'mode',
      title: 'Gym moves to the evening.',
      body:
          'From tomorrow: gym about ${hm(r['gym']['fallbackT'] as int)}, mornings keep the run on ${(r['run']['days'] as List).join(', ')}. Bedtime stays ${hm(r['lightsOut'] as int)}. Everything else stays as it is.',
      acts: ['Use this', 'Undo'],
      ids: ['RC1', 'RC10'],
    );
  }
  if (hasGym && RegExp(r'gym|run|wake').hasMatch(s) && toMorning) {
    return Answer(
      area: 'body',
      kind: 'mode',
      title: 'Moving to mornings, in steps.',
      body: 'Bedtime and wake move 30 minutes earlier at a time, each only after it held on 3 of 4 days. The evening gym stays as the fallback until then.',
      acts: ['Use this', 'Undo'],
      ids: ['RC1', 'RC3'],
    );
  }
  return Answer(area: 'all', kind: 'mode', title: 'Got it. Your routine is updated.', body: 'Ally shows the new day once; say "undo" to go back.', acts: ['See the new day', 'Undo'], ids: ['RC1']);
}

Answer _remind(String q) {
  final s = _lc(q);
  final what = q
      .replaceFirst(RegExp(r'^(please\s+)?remind me (to )?', caseSensitive: false), '')
      .replaceAll(RegExp(r'\b(tomorrow|tmrw|kal|today|on \w+day|at \d{1,2}(:\d{2})?\s*(am|pm)?|\d{1,2}(:\d{2})?\s*(am|pm))\b', caseSensitive: false), '')
      .trim();
  final named = days.where((x) => s.contains(_lc(fullDays[x])));
  final day = RegExp(r'tomorrow|tmrw|kal').hasMatch(s) ? 'tomorrow' : (named.isNotEmpty ? fullDays[named.first]! : 'today');
  final tm = RegExp(r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b').firstMatch(s);
  var time = '';
  if (tm != null) {
    var h = int.parse(tm.group(1)!);
    if (tm.group(3) == 'pm' && h < 12) h += 12;
    time = ' at $h:${tm.group(2) ?? '00'}';
  }
  return Answer(
    area: 'admin',
    kind: 'saved',
    title: 'I’ll remind you $day$time.',
    body: '"${what.isEmpty ? 'that' : what}", once, at a natural pause. Done, later today or tomorrow, right on the notification.',
    acts: ['Undo'],
    ids: ['CP7', 'WK5'],
  );
}

Answer _minutes(Moment c, Profile p, Day d, int m) {
  if (_area(p, 'career')['dsa'] == null) {
    if (c.energy == 'low' || c.mood == 'low') return Answer(area: 'self', kind: 'rest', title: '$m minutes, low energy: something gentle.', body: 'A short walk, or rest. Both count.', ids: ['FR2']);
    return _ownPick(c, p, m) ?? Answer(area: 'self', kind: 'rest', title: '$m minutes are yours.', body: 'A short walk, or rest. Both count.', ids: ['FR7']);
  }
  if (d.place == 'office') {
    if (m > 10) return _errands(c, p, d);
    final errand = _firstWhere(p['errands'], (e) => e['where'] != 'out');
    return Answer(area: 'career', kind: 'pick', title: '$m minutes at work: read today’s DSA problem.', body: 'Or ${_lc(errand?['text'] ?? 'one errand')} (5 min).', ids: ['GP1']);
  }
  if (c.energy == 'low' || c.mood == 'low') {
    return Answer(area: 'self', kind: 'rest', title: '$m minutes, low energy: something gentle.', body: 'A short walk, 10 pages of your book, or rest. All count.', ids: ['FR2']);
  }
  if (m <= 10) return Answer(area: 'career', kind: 'pick', title: '$m minutes: read today’s DSA problem.', body: 'Reading it now makes solving it later easier.', ids: ['FR7']);
  final career = _area(p, 'career');
  if (m <= 30) return Answer(area: 'career', kind: 'pick', title: '$m minutes: one DSA problem.', body: '${career['dsa']['next']}, then a 2-minute English recording explaining it.', ids: ['FR10']);
  return Answer(
    area: 'career',
    kind: 'pick',
    title: '${m >= 60 ? 'An hour' : '$m minutes'}: system design, then English.',
    body: '45 minutes on ${career['sd']['next']}, then a 2-minute recording.',
    ids: ['FR10', 'F11'],
  );
}

Answer _free(Moment c, Profile p, Day d) {
  if (c.mood == 'low') return _feelings(p, d, 'low');
  if (c.energy.isEmpty) {
    return Answer(
      area: 'all',
      kind: 'ask',
      title: 'Free till ${hm(p['routine']['free']['to'] as int)}. How’s your energy?',
      body: 'One tap, and Ally picks something that fits.',
      chips: ['Low', 'Okay', 'Good'],
      ids: ['FR1'],
    );
  }
  final dsa = _area(p, 'career')['dsa'] != null;
  if (c.energy == 'low') {
    return Answer(
      area: 'all',
      kind: 'rest',
      title: 'Keep it light, or rest.',
      body: dsa ? 'Review one DSA concept for 5 minutes, or an early night. Both count.' : 'Two minutes of something easy, or an early night. Both count.',
      acts: [dsa ? 'Review 5 min' : '2 easy minutes', 'Early night'],
      ids: ['FR2'],
    );
  }
  if (_firstWhere(p['people'], (x) => x['birthday'] == c.day) != null) return _people(c, p, d, '');
  if (dsa && !c.done.contains('dsa')) return _career(c, p, d, '');
  if (_area(p, 'english')['recordings'] != null && !c.done.contains('english')) return _english(p, d);
  if (c.day == 'Fri' && _some(p['watch'])) return _fun(p);
  if (_area(p, 'guitar')['song'] != null) return _guitar(p);
  return _ownPick(c, p) ?? Answer(area: 'all', kind: 'rest', title: 'Nothing planned. Enjoy it.', body: 'Rest, or anything you like. Free time stays free.', ids: ['WE1']);
}

/* ---------------- what now: the whole day ---------------- */

Answer _now(Moment c, Profile p, Day d) {
  final r = p['routine'];
  final t = c.t;
  final lightsOut = r['lightsOut'] as int;
  final commuteAm = r['commute']?['am'] as List?;
  if (d.kind == 'sick') return _dayKindAnswer('sick');
  if (d.kind == 'interview') return _interviewDay(c, p);
  if (d.kind == 'festival') return Answer(area: 'all', kind: 'rest', title: 'Festival day: family first.', body: 'Nothing planned from Ally. Enjoy it.', ids: ['DS4']);
  if (d.kind == 'travel') {
    return Answer(area: 'all', kind: 'rest', title: 'Travelling: plans are paused.', body: 'If you want something: a 15-minute bodyweight session or 10 pages of your book.', ids: ['DS3']);
  }
  if (c.daysAway >= 7) {
    return Answer(
      area: 'all',
      kind: 'mode',
      title: 'Welcome back.',
      body: r['gym'] != null && _area(p, 'career')['dsa'] != null
          ? 'No backlog. This week is lighter: one gym session and one DSA problem is plenty. Start wherever feels easy.'
          : 'No backlog. This week is lighter: one small thing is plenty. Start wherever feels easy.',
      acts: ['Start lightly'],
      ids: ['DS11'],
    );
  }
  if (t >= lightsOut || t < d.wake - 5) {
    if (t < lightsOut) return _sleep(c, p, d);
    return Answer(
      area: 'sleep',
      kind: 'sleep',
      title: 'Sleep.',
      body: 'Lights out was ${hm(lightsOut)}. Your morning starts at ${hm(r['wake'] as int)}${((r['run']?['days'] as List?)?.contains(_nextDay(c.day)) ?? false) ? ' with an easy run' : ''}.',
      ids: ['NT1', 'PH7'],
    );
  }
  final runT = (r['run']?['t'] as int?) ?? 0;
  if (t < d.wake + 20) {
    return Answer(
      area: 'morning',
      kind: 'morning',
      title: r['gym'] != null || r['run'] != null ? 'Morning: water, then shoes on.' : 'Morning: water first.',
      body: d.runToday && d.gymMorning
          ? 'An easy run at ${hm(runT)}, then the gym at ${hm(d.gymT)}.'
          : d.gymMorning
          ? 'Gym at ${hm(d.gymT)}: ${_lc(d.split)}.'
          : d.runToday
          ? 'An easy run at ${hm(runT)}.'
          : (c.late && r['gym'] != null ? 'Late night: a short morning. The gym moved to ${hm(r['gym']['fallbackT'] as int)}.' : 'Take it slow today.'),
      acts: ['Open the morning card'],
      ids: ['WK1', 'WK2', 'WK7'],
    );
  }
  if (d.runToday && !c.done.contains('run') && t >= runT - 5 && t < runT + 30) return _run(c, p, d);
  if (d.gymMorning && !c.done.contains('gym') && t >= d.gymT - 25 && t <= d.gymT + 70) return _gym(c, p, d);
  if (p['food'] != null && d.working && commuteAm != null && t >= 480 && t < commuteAm[0] && !c.done.contains('bfast')) return _eat(c, p, d);
  if (d.place == 'commute') {
    return Answer(
      area: 'all',
      kind: 'quiet',
      title: t < 720 ? 'You’re riding to work.' : 'Riding home.',
      body: t < 720
          ? 'Nothing now. Ally holds everything until you’ve stopped.'
          : (r['cardio'] != null ? 'Nothing now. Easy cardio at ${hm(r['cardio']['t'] as int)} when you’re home.' : 'Nothing now.'),
      ids: ['GP5'],
    );
  }
  final meals = p['food']?['meals'];
  int? mealAt(String id) => _firstWhere(meals, (m) => m['id'] == id)?['t'] as int?;
  if (d.place == 'office') {
    final lunch = mealAt('lunch');
    final snack = mealAt('snack');
    if (lunch != null && !c.done.contains('lunch') && t >= lunch - 10 && t < lunch + 70) return _eat(c, p, d);
    if (snack != null && !c.done.contains('snack') && t >= snack - 15 && t < snack + 30) return _eat(c, p, d);
    if (!_some(p['work'])) return Answer(area: 'work', kind: 'quiet', title: 'You’re at work.', body: 'Ally stays quiet until ${hm(r['office']['to'] as int)}.', ids: ['OF11']);
    final w = _work(p, d);
    final first = _maps(p['work']).first;
    final next = _area(p, 'career')['dsa'];
    final small = <List<String>>[
      for (final e in _maps(p['errands']).where((e) => e['where'] != 'out').take(2)) ['${e['text']}', e['where'] == 'online' ? '2 min' : '5 min'],
      if (next != null) ['Read ${next['next']}', '2 min'],
    ];
    w.list = [
      ['${first['name']}', '${first['state']}', 'priority 1'],
      if (small.isNotEmpty) ['If you get a few minutes:', ''],
      ...small,
    ];
    w.ids = ['OF11', 'GP1'];
    return w;
  }
  final cardioT = r['cardio']?['t'] as int?;
  if (cardioT != null && d.gymMorning && d.working && !c.done.contains('cardio') && t >= cardioT && t < cardioT + 30) {
    return Answer(
      area: 'body',
      kind: 'run',
      title: 'Easy cardio, ${r['cardio']['min']} minutes.',
      body: 'A walk or cycling. Low energy? A 10-minute walk, or skip it; rest counts.',
      acts: ['Start', 'Not today'],
      ids: ['F3', 'RC7'],
    );
  }
  final fallbackT = (r['gym']?['fallbackT'] as int?) ?? 0;
  if (!d.gymMorning && d.split != null && !c.done.contains('gym') && t >= fallbackT - 30 && t < fallbackT + 55) return _gym(c, p, d);
  final dinner = mealAt('dinner');
  if (dinner != null && !c.done.contains('dinner') && t >= dinner - 15 && t < (r['free']['from'] as int)) return _eat(c, p, d);
  if (d.free) return _free(c, p, d);
  final book = _area(p, 'reading')['book'];
  if (t >= (r['windDown'] as int) && t < lightsOut) {
    return Answer(
      area: 'sleep',
      kind: 'sleep',
      title: 'Wind down.',
      body: 'Lights out at ${hm(lightsOut)}.${book != null ? ' 10 pages of $book, if you like.' : ''}',
      acts: book != null ? ['Read 10 min'] : null,
      ids: ['FR14', 'NT1'],
    );
  }
  if (!d.wk) {
    if (c.day == 'Sun') {
      return Answer(
        area: 'all',
        kind: 'rest',
        title: 'Sunday: nothing planned.',
        body: 'A walk if you feel like it. Your week, written by Ally, is in Looking back.',
        acts: ['See my week'],
        ids: ['WE2'],
      );
    }
    final block = _firstWhere(p['saturday'], (b) => t >= (b['from'] as int) && t < (b['to'] as int) && !(b['done'] != null && c.done.contains(b['done'])));
    if (block != null) return Answer(area: '${block['area']}', kind: 'pick', title: '${block['title']}', body: '${block['body']}', acts: ['Start', 'Keep it loose'], ids: ['FR12', 'WE1']);
    if (d.gymMorning && !c.done.contains('gym') && t >= d.wake + 20 && t < (r['gym']['satT'] as int) + 70) return _gym(c, p, d);
    return Answer(area: 'rest', kind: 'rest', title: 'Nothing planned. Enjoy it.', body: 'Rest, a movie, or friends. Free time stays free.', ids: ['WE1', 'F26']);
  }
  if (t >= d.wake + 20 && t < d.gymT - 25) return Answer(area: 'body', kind: 'morning', title: 'Gym at ${hm(d.gymT)}: ${_lc(d.split)}.', body: 'Water now. Breakfast after training.', ids: ['MO1']);
  if (commuteAm != null && d.working && t >= (commuteAm[1] as int) - 60 && t < commuteAm[0]) {
    final study = _area(p, 'career')['dsa'] != null ? ' Read today’s DSA problem on a break, not on the ride.' : '';
    return Answer(area: 'all', kind: 'quiet', title: 'Get ready for work.', body: 'Office at ${hm(r['office']['from'] as int)}.$study', ids: ['MO4']);
  }
  return Answer(area: 'all', kind: 'quiet', title: 'Nothing needs you right now.', body: 'Ally will come to you when it matters.', ids: ['GP2']);
}

/* ---------------- tired: the smaller version of whatever is now ---------------- */

Answer _tired(Moment c, Profile p, Day d) {
  final a = _now(c, p, d);
  if (a.kind == 'gym') {
    return _gym(c, p, d, soft: true)
      ..title = 'Tired? A short ${_lc(d.split)} session.'
      ..body = 'Just the 3 main lifts, about 35 minutes. Or rest; it counts, and the split picks up tomorrow.';
  }
  if (a.kind == 'run') return Answer(area: 'body', kind: 'run', title: 'Walk instead.', body: '10 minutes, easy. Or skip it; rest counts too.', acts: ['Walk 10 min', 'Rest'], ids: ['FR2']);
  if (a.kind == 'pick' || a.kind == 'ask') return _free(c.withEnergy('low'), p, d);
  if (d.place == 'office') {
    return Answer(
      area: 'self',
      kind: 'rest',
      title: 'A 5-minute reset.',
      body: 'Water and a short walk away from the desk. Nothing from Ally until ${hm(p['routine']['office']['to'] as int)}.',
      ids: ['OF11'],
    );
  }
  return Answer(area: 'self', kind: 'rest', title: 'Then rest.', body: 'Nothing right now needs pushing. Water, and an early night if you can.', ids: ['FR2']);
}

/* ---------------- understanding the words (rules; AI would only help here) ---------------- */

/// Checked in this order; the first match wins.
final _intents = <(String, RegExp)>[
  ('crisis', RegExp(r'(kill myself|suicid|end it all|want to die|marna hai|no reason to live)')),
  ('remind', RegExp(r'^(please\s+)?remind me|^remember to|\breminder\b')),
  ('idea', RegExp(r'^idea\b|\bidea:')),
  ('routine', RegExp(r"from (now on|tomorrow|next week)|i('|’)?ll (go|do|move).*(morning|evening|night)|change my (routine|gym|wake)")),
  ('sick', RegExp(r'\b(i.?m sick|fever|not well|unwell|bimaar|ill today)\b')),
  ('travel', RegExp(r'\b(travel|travelling|traveling|trip|going to \w+ for)\b')),
  ('festival', RegExp(r'\b(diwali|holi|navratri|eid|festival|wedding today)\b')),
  ('interviewday', RegExp(r'interview (today|tomorrow|at)')),
  (
    'feel',
    RegExp(
      r'\b(feel(ing)? (low|sad|down|bad|anxious|lonely|great|good)|i.?m (low|sad|down|anxious|lonely|angry|frustrated|happy)|overthink\w*|anxious|lonely|heartbroken|breakup|my ex|miss (her|him)|thinking about (her|him|my ex)|udaas|dukhi|panic|stressed)\b',
    ),
  ),
  ('min', RegExp(r'(\d+)\s*(min|mins|minute|minutes|hour|hours|hr|hrs)\b')),
  ('vision', RegExp(r'\b(vision|long.?term|five years|5 years|big picture|why am i doing)\b')),
  ('psych', RegExp(r'\b(psychology|understand people|how people think|manipulat\w*)\b')),
  ('projects', RegExp(r'\b(side projects?|my own projects?|personal projects?)\b')),
  ('mornings', RegExp(r'\b(morning phone|phone in the morning|first unlock|morning card)\b')),
  ('social', RegExp(r'\b(party|social|meeting new people|confiden\w*|event tonight)\b')),
  ('body', RegExp(r'\b(weight|belly|fat|waist|lose|slim)\b')),
  ('strength', RegExp(r'\b(stronger|strength|personal best|pr|lift stuck|plateau)\b')),
  ('protein', RegExp(r'protein')),
  ('eat', RegExp(r'\b(eat|food|diet|meal|breakfast|lunch|dinner|snack|khana|khau|khaun|hungry|bhook|calorie)')),
  ('gym', RegExp(r'\b(gym|workout|exercise|lift|split|bench|squat)\b')),
  ('run', RegExp(r'\b(run|running|cardio|steps|walk)\b')),
  ('tired', RegExp(r'\b(tired|exhausted|no energy|thak|sleepy|lazy today|don.?t feel like)\b')),
  ('sleep', RegExp(r'\b(sleep|bed ?time|lights out|so ja|wake up time|alarm)\b')),
  ('career', RegExp(r'\b(dsa|leetcode|system design|study|job|interview|apply|application|resume|career|switch)\b')),
  ('english', RegExp(r'\b(english|speaking|communication|recording|presentation)\b')),
  ('content', RegExp(r'\b(video|youtube channel|content|editing|film|storytelling)\b')),
  ('guitar', RegExp(r'\bguitar\b')),
  ('money', RegExp(r'\b(invest|investment|stocks?|shares?|mutual funds?|sip|crypto|bitcoin|money|savings|finance)\b')),
  ('business', RegExp(r'\b(business|startup|kiosk|client|b2b|side hustle)\b')),
  ('reading', RegExp(r'\b(book|read|reading|experiment|playbook)\b')),
  ('people', RegExp(r'\b(call|who should i (call|talk|message)|friends?|family|mummy|papa|mom|dad|network|networking|linkedin|birthday)\b')),
  ('errands', RegExp(r'\b(errands?|chores|bills?|haircut|bank|repair)\b')),
  ('fun', RegExp(r'\b(movies?|watch something|tv|series|relax|bored|entertain\w*)\b')),
  ('looks', RegExp(r'\b(skin|hair|beard|style|clothes|look better|grooming)\b')),
  ('reels', RegExp(r'\b(reels|instagram|screen ?time|shorts|phone use)\b')),
  ('work', RegExp(r'\b(office|work|projects?|priority|priorities|meeting)\b')),
  ('week', RegExp(r'\b(week|progress|how am i doing|summary|month|so far)\b')),
  ('now', RegExp(r'(what now|what should i do|what next|kya karu|shu karu|shu karvu|now\??$|next\??$)')),
];

/// What a question is about. [fallback] means nothing matched.
({String intent, int minutes, bool fallback}) parse(String q, [Profile? p]) {
  final s = _lc(q).trim();
  // The assistant's own name never routes.
  List<String> names(String key) => [
    for (final x in _maps(p?[key]))
      if (_lc(x['name']).isNotEmpty && _lc(x['name']) != 'ally') RegExp.escape(_lc(x['name'])),
  ];
  final known = {'projects': names('projects'), 'people': names('people'), 'work': names('work')};
  for (final (k, re) in _intents) {
    final list = known[k];
    if (list != null && list.isNotEmpty && RegExp('\\b(${list.join('|')})\\b').hasMatch(s)) return (intent: k, minutes: 0, fallback: false);
    final m = re.firstMatch(s);
    if (m != null) {
      final minutes = k != 'min' ? 0 : (m.group(2)!.contains('h') ? int.parse(m.group(1)!) * 60 : int.parse(m.group(1)!));
      return (intent: k, minutes: minutes, fallback: false);
    }
  }
  return (intent: 'now', minutes: 0, fallback: true);
}

/// The answer to [q] at moment [c].
Answer answer(String q, Moment c, Profile p) {
  final d = derive(c, p);
  final parsed = parse(q, p);
  final need = _needs[parsed.intent];
  final a = need != null && !need.$3(p)
      ? _unknown(need.$1, need.$2)
      : switch (parsed.intent) {
          'crisis' => _crisis(p),
          'remind' => _remind(q),
          'idea' => _business(p, q, park: true),
          'routine' => _routineChange(p, q),
          'sick' => _dayKindAnswer('sick'),
          'travel' => _dayKindAnswer('travel'),
          'festival' => _dayKindAnswer('festival'),
          'interviewday' => _dayKindAnswer('interview'),
          'feel' => _feelings(p, d, q),
          'min' => _minutes(c, p, d, parsed.minutes),
          'protein' => _protein(c, p, d),
          'eat' => _eat(c, p, d),
          'gym' => _gym(c, p, d),
          'run' => _run(c, p, d),
          'tired' => _tired(c, p, d),
          'sleep' => _sleep(c, p, d),
          'career' => _career(c, p, d, q),
          'english' => _english(p, d),
          'content' => _content(p, d),
          'guitar' => _guitar(p),
          'money' => _money(p, q),
          'business' => _business(p, q),
          'reading' => _reading(p, d),
          'people' => _people(c, p, d, q),
          'errands' => _errands(c, p, d),
          'fun' => _fun(p),
          'looks' => _looks(p),
          'reels' => _reels(c, p),
          'work' => _work(p, d),
          'week' => _week(p),
          'body' => _bodyProgress(p, q),
          'strength' => _strength(p),
          'mornings' => _mornings(d),
          'psych' => _psych(p, q),
          'social' => _social(p),
          'projects' => _projects(p, q),
          'vision' => _vision(p),
          _ => _now(c, p, d),
        };
  a.intent = parsed.intent;
  if (parsed.fallback && _lc(q).trim().isNotEmpty && !RegExp(r'(what|now|next)').hasMatch(_lc(q))) {
    a.note = 'I read that as "what should I do now". Try: what to eat, gym today, I have 30 min, I’m tired.';
  }
  a.why = _why(c, p, d, a.facts);
  return a;
}
