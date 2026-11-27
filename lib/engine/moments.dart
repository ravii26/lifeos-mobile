/// When Ally steps in without being asked: the Dart port of
/// `design/prototype/engine/moments.js` (plan Part I).
///
/// The four moments: free time starts, the pause before Reels, the morning
/// card, something you asked for is due. The phone reports a [PhoneEvent];
/// [decide] says whether to show a card; [respond] learns from what the person
/// did with it. Neither changes the state passed in.
///
/// Every [Moment] passed here needs its date ([Moment.dayNo], see [dayNumber]).
library;

import 'dart:convert';

import 'ally_engine.dart';

/// What the phone noticed.
class PhoneEvent {
  /// A natural pause: 'appClosed' | 'callEnded' | 'idleUnlock'.
  const PhoneEvent.pause(String this.kind) : type = 'pause', idleHours = 0, app = null;

  /// Any unlock. Four or more idle hours makes it the first of the day.
  const PhoneEvent.unlock(this.idleHours) : type = 'unlock', kind = null, app = null;

  /// An app the person picked was opened, e.g. 'instagram.reels'.
  const PhoneEvent.openApp(String this.app) : type = 'openApp', kind = null, idleHours = 0;

  /// Time passing (for timed reminders).
  const PhoneEvent.tick() : type = 'tick', kind = null, idleHours = 0, app = null;

  final String type;
  final String? kind;
  final double idleHours;
  final String? app;
}

/// What to show.
class MomentCard {
  const MomentCard({required this.surface, required this.title, this.body, this.list, this.chips, this.acts, this.window, this.itemIds});

  /// 'pause' | 'fullcard' | 'notification'
  final String surface;
  final String title;
  final String? body;
  final List<List<String>>? list;
  final List<String>? chips;
  final List<String>? acts;

  /// The free window it belongs to, for [respond].
  final String? window;

  /// The due items it carries, for [respond].
  final List<String>? itemIds;

  Map<String, dynamic> toJson() => {'surface': surface, 'title': title, 'body': body, 'list': list, 'chips': chips, 'acts': acts, 'window': window, 'itemIds': itemIds};
}

class DueItem {
  DueItem({required this.id, required this.text, required this.at, required this.timed, this.next, this.lastFired});

  factory DueItem.fromJson(Map<String, dynamic> j) =>
      DueItem(id: j['id'] as String, text: j['text'] as String, at: j['at'] as int, timed: j['timed'] as bool, next: j['next'] as int?, lastFired: j['lastFired'] as int?);

  final String id;
  final String text;

  /// Minutes counted from day 0 (see [dayNumber]), so it never wraps with the week.
  final int at;
  bool timed;
  int? next;
  int? lastFired;

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'at': at, 'timed': timed, 'next': next, 'lastFired': lastFired};
}

/// Self-test switches (plan I5).
class Variant {
  const Variant({this.freeTiming = 'pause', this.morningItems = 3, this.reelsShow = 'minutes', this.ignoresToStop = 3});

  factory Variant.fromJson(Map<String, dynamic> j) => Variant(
    freeTiming: j['freeTiming'] as String? ?? 'pause',
    morningItems: j['morningItems'] as int? ?? 3,
    reelsShow: j['reelsShow'] as String? ?? 'minutes',
    ignoresToStop: j['ignoresToStop'] as int? ?? 3,
  );

  final String freeTiming;
  final int morningItems;
  final String reelsShow;
  final int ignoresToStop;

  Map<String, dynamic> toJson() => {'freeTiming': freeTiming, 'morningItems': morningItems, 'reelsShow': reelsShow, 'ignoresToStop': ignoresToStop};
}

/// What Ally remembers between events. The phone saves it as JSON.
class MomentState {
  MomentState._();

  factory MomentState(Profile p, {Variant? variant}) {
    final m = (p['moments'] as Map?) ?? const {};
    return MomentState._()
      ..morningOn = m['morningCard'] != false
      ..reelsOn = m['reelsPause'] != false
      ..variant = variant ?? Variant.fromJson(((m['variant'] as Map?) ?? const {}).cast<String, dynamic>());
  }

  factory MomentState.fromJson(Map<String, dynamic> j) {
    final free = j['free'] as Map;
    final morning = j['morning'] as Map;
    final reels = j['reels'] as Map;
    return MomentState._()
      ..dayNo = j['dayNo'] as int?
      ..shown = j['shown'] as int
      ..log = [for (final e in j['log'] as List) (moment: e['moment'] as String, at: e['at'] as int)]
      ..freeFired = (free['fired'] as Map).cast<String, String>()
      ..freeIgnores = (free['ignores'] as Map).cast<String, int>()
      ..freeOff = (free['off'] as Map).cast<String, bool>()
      ..morningOn = morning['on'] as bool
      ..morningShown = morning['shownToday'] as bool
      ..morningStage = morning['stage'] as String
      ..morningDismissed = morning['dismissStreak'] as int
      ..reelsOn = reels['on'] as bool
      ..reelsCounted = reels['countedToday'] as bool
      ..quietWins = reels['quietWins'] as int
      ..due = [for (final e in j['due'] as List) DueItem.fromJson((e as Map).cast<String, dynamic>())]
      ..said = (j['said'] as Map).cast<String, bool>()
      ..variant = Variant.fromJson((j['variant'] as Map).cast<String, dynamic>())
      ..askedThisMoment = j['askedThisMoment'] == true;
  }

  /// The date the daily counters belong to.
  int? dayNo;

  /// Unasked buzzes today (I3).
  int shown = 0;

  /// Today's cards, for the tests and Looking back.
  List<({String moment, int at})> log = [];

  /// Per free window: 'done' or 'snoozed' today.
  Map<String, String> freeFired = {};
  Map<String, int> freeIgnores = {};
  Map<String, bool> freeOff = {};

  bool morningOn = true;
  bool morningShown = false;

  /// 'full' | 'line' | 'off'
  String morningStage = 'full';
  int morningDismissed = 0;

  bool reelsOn = true;
  bool reelsCounted = false;
  int quietWins = 0;

  List<DueItem> due = [];

  /// One-time lines already said.
  Map<String, bool> said = {};
  Variant variant = const Variant();
  bool askedThisMoment = false;

  Map<String, dynamic> toJson() => {
    'dayNo': dayNo,
    'shown': shown,
    'log': [
      for (final e in log) {'moment': e.moment, 'at': e.at},
    ],
    'free': {'fired': freeFired, 'ignores': freeIgnores, 'off': freeOff},
    'morning': {'on': morningOn, 'shownToday': morningShown, 'stage': morningStage, 'dismissStreak': morningDismissed},
    'reels': {'on': reelsOn, 'countedToday': reelsCounted, 'quietWins': quietWins},
    'due': [for (final i in due) i.toJson()],
    'said': said,
    'variant': variant.toJson(),
    'askedThisMoment': askedThisMoment,
  };

  MomentState copy() => MomentState.fromJson(jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>);
}

class Decision {
  Decision._(this.reason, {this.moment, this.card, this.ids = const []});

  /// 'free' | 'morning' | 'reels' | 'due', or null when Ally stays quiet.
  final String? moment;
  final MomentCard? card;

  /// Why Ally spoke or stayed quiet.
  final String reason;

  /// Plan situations behind it.
  final List<String> ids;
  late final MomentState state;

  bool get fire => card != null;
}

const _pauseStrength = {'idleUnlock': 3, 'callEnded': 2, 'appClosed': 1};

/// A local date as a day number that never wraps; 0 mod 7 is a Monday.
int dayNumber(DateTime local) => DateTime.utc(local.year, local.month, local.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay + 3;

/// The date is required: with weekdays only, Sunday night and the coming Monday
/// look a week apart the wrong way.
int _dayNo(Moment c) {
  final n = c.dayNo;
  if (n == null || days[n % 7] != c.day) throw ArgumentError('Moment.dayNo must be the date of ${c.day}, got $n');
  return n;
}

/// If a profile names none.
const _defaultDueSlots = [540, 1260];

List<int> _slots(Profile p) {
  final slots = ((p['moments']?['dueSlots'] as List?) ?? const []).cast<int>();
  return slots.isEmpty ? _defaultDueSlots : slots;
}

/// The person's choice at setup.
bool _switchedOff(Profile p, String name) => p['moments']?[name] == false;

/// Minutes, counting on across weeks.
int _abs(Moment c) => _dayNo(c) * 1440 + c.t;

/// A new day: daily counters reset; learning (ignores, stage, wins) stays.
void _rollDay(MomentState s, Moment c) {
  if (s.dayNo == _dayNo(c)) return;
  s
    ..dayNo = c.dayNo
    ..shown = 0
    ..log = []
    ..freeFired = {}
    ..morningShown = false
    ..reelsCounted = false;
}

/// I3: the cap. A low day, a different day or a rest weekend: 1, and only for due items.
int capFor(Moment c) => (c.mood == 'low' || (c.dayKind.isNotEmpty && c.dayKind != 'normal') || c.restWeekend) ? 1 : 3;
bool _quietDay(Moment c) => capFor(c) == 1;

List<List<int>> freeWindows(Profile p, String day) {
  final w = (p['moments']?['freeWindows'] as Map?) ?? const {};
  if (w.containsKey(day)) return [for (final x in w[day] as List) (x as List).cast<int>()];
  final free = p['routine']['free'];
  return [
    [free['from'] as int, free['to'] as int],
  ];
}

String _partOfDay(int from) => from >= 1080 ? 'nights' : (from >= 720 ? 'afternoons' : 'mornings');

/// I4: the one-question rule.
bool mayAsk({required bool changesNext, required bool knowable, required int options, required MomentState state}) => changesNext && !knowable && options <= 4 && !state.askedThisMoment;

/* ---------------- the four moments ---------------- */

// 2. The pause before Reels. The person opened the app, so it always shows (if they chose it); never a lock.
Decision _reelsPause(PhoneEvent ev, Moment c, MomentState s, Profile p) {
  if (!s.reelsOn) return Decision._('Reels pause is off (your choice)');
  if (!((p['reels']?['apps'] as List?) ?? const []).contains(ev.app)) return Decision._('Not an app you picked');
  final lo = hm(p['routine']['lightsOut'] as int);
  final minutes = s.variant.reelsShow == 'minutes';
  if (!s.reelsCounted) {
    s.reelsCounted = true;
    s.shown++;
  }
  return Decision._(
    'You opened an app you picked; Open always works in one tap',
    moment: 'reels',
    card: MomentCard(
      surface: 'pause',
      title: minutes ? 'Reels today: ${c.reelsMin} min.' : 'Lights out at $lo.',
      body: minutes ? 'Lights out at $lo.' : '',
      acts: ['Open for 10 min', 'A 2-minute thing instead', 'Open'],
    ),
    ids: ['PH1', 'PH2', 'F7'],
  );
}

// 3. The morning card, on the first unlock after ≥4 hours idle.
Decision _morningCard(PhoneEvent ev, Moment c, MomentState s, Profile p) {
  final d = derive(c, p);
  if (!s.morningOn || s.morningStage == 'off') return Decision._('Morning card is off');
  if (s.morningShown) return Decision._('Already shown this morning');
  if (ev.idleHours < 4) return Decision._('Not the first unlock (under 4 h idle)');
  if (c.t < 240 || c.t > 720) return Decision._('Not morning');
  if (s.shown >= capFor(c) || _quietDay(c)) return Decision._('A quiet day: only things you asked for');
  s.morningShown = true;
  s.shown++;
  final r = p['routine'];
  final items = [
    for (final i in (p['morning']?['items'] as List?) ?? const [])
      if (i['automatic'] != true) '${i['text']}',
  ];
  final first = d.runToday && d.gymMorning
      ? 'Easy run at ${hm(r['run']['t'] as int)}, then the gym'
      : (d.gymMorning
            ? 'Gym at ${hm(d.gymT)}: ${d.split!.toLowerCase()}'
            : d.runToday
            ? 'Easy run at ${hm(r['run']['t'] as int)}'
            : (d.split != null ? 'Gym moved to ${hm(r['gym']['fallbackT'] as int)}' : 'An easy start'));
  if (s.morningStage == 'line' || c.late) {
    return Decision._(
      c.late ? 'Late night: the short version' : 'Shrunk to one line after 3 dismissals',
      moment: 'morning',
      card: MomentCard(
        surface: 'fullcard',
        title: c.late ? 'Late night. A short morning.' : 'Morning: ${items.isNotEmpty ? '${items.first.toLowerCase()}, then ' : ''}${first.toLowerCase()}.',
        body: c.late ? '${items.isNotEmpty ? items.first : 'Water'} first. $first.' : '',
        acts: ['Okay'],
      ),
      ids: ['WK1', 'WK7', 'F6'],
    );
  }
  final keep = s.variant.morningItems - 1;
  return Decision._(
    'First unlock after the night',
    moment: 'morning',
    card: MomentCard(
      surface: 'fullcard',
      title: 'Good morning.',
      list: [
        for (final x in [...items.take(keep > 0 ? keep : 0), first]) [x],
      ],
      acts: ['Okay'],
    ),
    ids: ['WK1', 'WK2', 'F6'],
  );
}

// 4. Due items: timed ones at their time (or the next pause after it); untimed ones batched into ≤3 slots.
Decision? _dueNow(Moment c, MomentState s, Profile p) {
  final now = _abs(c);
  final d = derive(c, p);
  if (_switchedOff(p, 'due')) return null;
  if (c.moving || d.place == 'commute') return null;
  if (c.calendarBusy) return null; // after the meeting
  final ready = s.due.where((i) => (i.next ?? i.at) <= now && !(i.lastFired != null && now - i.lastFired! < 90)).toList();
  if (ready.isEmpty) return null;
  const acts = ['Done', 'Later today', 'Tomorrow morning'];
  final timed = ready.where((i) => i.timed);
  if (timed.isNotEmpty) {
    final i = timed.first..lastFired = now;
    return Decision._(
      'You asked for this at ${hm(i.at % 1440)}',
      moment: 'due',
      card: MomentCard(surface: 'notification', title: i.text, body: '', acts: acts, itemIds: [i.id]),
      ids: ['CP7', 'WK5'],
    );
  }
  final slots = _slots(p);
  if (!slots.any((sl) => c.t >= sl && c.t < sl + 45) || d.place == 'office') return null;
  for (final i in ready) {
    i.lastFired = now;
  }
  return Decision._(
    'Batched into one of 3 slots a day',
    moment: 'due',
    card: MomentCard(
      surface: 'notification',
      title: ready.length == 1 ? ready.first.text : '${ready.length} small things for now',
      list: ready.length > 1
          ? [
              for (final i in ready) [i.text],
            ]
          : null,
      acts: acts,
      itemIds: [for (final i in ready) i.id],
    ),
    ids: ['GP1', 'F25'],
  );
}

// 1. Free time starts: once per window, at the first natural pause; backs off when ignored.
Decision _freeTime(PhoneEvent ev, Moment c, MomentState s, Profile p) {
  if (_switchedOff(p, 'freeTime')) return Decision._('Free-time card is off (your choice)');
  final open = freeWindows(p, c.day).where((w) => c.t >= w[0] && c.t < w[1]);
  if (open.isEmpty) return Decision._('Not a free window');
  final win = open.first;
  final key = '${c.day}-${win[0]}';
  final fired = s.freeFired[key];
  if (fired == 'done') return Decision._('Already suggested in this window');
  if (s.freeOff[key] == true) return Decision._('Turned off for ${fullDays[c.day]} ${_partOfDay(win[0])} after 3 ignores');
  if (_quietDay(c)) return Decision._('A quiet day: only things you asked for');
  if (c.moving || c.battery < 20) return Decision._(c.moving ? 'You’re moving' : 'Battery under 20%');
  if (s.shown >= capFor(c)) return Decision._('Daily limit of 3 reached');
  final ignored = s.freeIgnores[key] ?? 0;
  final kind = ev.type == 'pause' ? ev.kind : (ev.type == 'tick' && s.variant.freeTiming == 'start' && c.t - win[0] < 5 ? 'start' : null);
  if (kind == null) return Decision._('Waiting for a natural pause');
  // Fewer, and only at the best pauses, after ignores or a busy day.
  final need = (ignored >= 1 || s.shown >= 2) ? 3 : 1;
  if (kind != 'start' && _pauseStrength[kind]! < need) return Decision._('Waiting for a better pause (backing off)');
  s.freeFired[key] = 'done';
  s.shown++;
  final a = answer('what now', c, p);
  final acts = [
    ...(a.acts ?? ['Start', 'Not now']).take(2),
    if (fired != 'snoozed') 'Still at work',
  ];
  return Decision._(
    'Free till ${hm(win[1])}, at a natural pause',
    moment: 'free',
    card: MomentCard(
      surface: 'notification',
      title: a.title,
      body: a.body,
      chips: a.chips,
      acts: a.chips != null ? (fired == 'snoozed' ? null : ['Still at work']) : acts.take(3).toList(),
      window: key,
    ),
    ids: ['FR1', 'I2'],
  );
}

/* ---------------- decide: one event → at most one card ---------------- */

Decision decide(PhoneEvent event, Moment c, MomentState state, Profile p) {
  final s = state.copy();
  _rollDay(s, c);
  s.askedThisMoment = false;
  var ev = event;
  Decision? r;
  if (ev.type == 'openApp') {
    r = _reelsPause(ev, c, s, p);
  } else {
    if (ev.type == 'unlock' && ev.idleHours >= 4) {
      final morning = _morningCard(ev, c, s, p);
      if (morning.fire) r = morning;
    }
    if (r == null) {
      if (ev.type == 'unlock') ev = const PhoneEvent.pause('idleUnlock');
      r = _dueNow(c, s, p) ?? _freeTime(ev, c, s, p);
    }
  }
  if (r.fire) s.log.add((moment: r.moment!, at: c.t));
  return r..state = s;
}

/* ---------------- respond: what the person did with it ---------------- */

int _nextSlot(Profile p, Moment c, {required bool tomorrow}) {
  final slots = _slots(p);
  final base = _dayNo(c) * 1440;
  if (!tomorrow) {
    for (final sl in slots) {
      if (sl > c.t + 30) return base + sl;
    }
  }
  return base + 1440 + slots.first;
}

/// [say] is a one-time line to show, e.g. "I'll stop suggesting…".
({MomentState state, String? say}) respond(String moment, String action, Moment c, MomentState state, Profile p, [MomentCard? card]) {
  final s = state.copy();
  String? say;
  if (moment == 'free') {
    final key = card?.window;
    if (key != null) {
      if (action == 'ignored') {
        s.freeIgnores[key] = (s.freeIgnores[key] ?? 0) + 1;
        if (s.freeIgnores[key]! >= s.variant.ignoresToStop) {
          s.freeOff[key] = true;
          final parts = key.split('-');
          say = 'I’ll stop suggesting things on ${fullDays[parts[0]]} ${_partOfDay(int.parse(parts[1]))}. Turn it back on any time.';
        }
      } else if (action == 'still_at_work') {
        s.freeFired[key] = 'snoozed';
        s.shown = s.shown > 0 ? s.shown - 1 : 0;
      } else if (action == 'start' || action == 'done') {
        s.freeIgnores[key] = 0;
      } else if (action == 'turn_on') {
        s.freeOff.remove(key);
        s.freeIgnores[key] = 0;
      }
    }
  }
  if (moment == 'morning') {
    if (action == 'dismissed' || action == 'ignored') {
      s.morningDismissed++;
      if (s.morningDismissed >= 3 && s.morningStage == 'full') {
        s.morningStage = 'line';
        s.morningDismissed = 0;
      } else if (s.morningDismissed >= 3 && s.morningStage == 'line') {
        s.morningStage = 'off';
        say = 'The morning card is off now. Turn it on any time in You.';
      }
    } else if (action == 'okay' || action == 'done') {
      s.morningDismissed = 0;
    }
  }
  if (moment == 'reels') {
    if (action == 'backout' || action == 'instead') s.quietWins++; // a quiet win, never shown as a score
    if (action == 'off') s.reelsOn = false; // no guilt, no re-asking
  }
  if (moment == 'due') {
    final ids = card?.itemIds ?? const [];
    final kept = <DueItem>[];
    for (final i in s.due) {
      if (!ids.contains(i.id)) {
        kept.add(i);
        continue;
      }
      if (action == 'done') continue;
      i
        ..next = _nextSlot(p, c, tomorrow: action == 'tomorrow')
        ..timed = false;
      // Ignored: moves silently to the next fitting moment, still counting as just shown.
      if (action == 'later' || action == 'tomorrow') i.lastFired = null;
      kept.add(i);
    }
    s.due = kept;
  }
  if (say != null) {
    if (s.said[say] == true) {
      say = null;
    } else {
      s.said[say] = true;
    }
  }
  return (state: s, say: say);
}

/// Adds a due item: a reminder ([time] set) or a capture without a time.
/// [dayNo] is for a later date.
MomentState addDue(MomentState state, Moment c, {required String text, int? time, int? dayNo, String? id}) {
  final s = state.copy();
  final at = (dayNo ?? _dayNo(c)) * 1440 + (time ?? c.t);
  s.due.add(DueItem(id: id ?? 'd${s.due.length + 1}', text: text, at: at, timed: time != null));
  return s;
}
