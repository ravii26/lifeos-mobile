import '../../data/models/json.dart';

/// The four general kinds, whatever the subject (server: entry.rules.ts).
const givenKinds = {'PLAN': 'Plan', 'TODO': 'To do', 'LOOKUP': 'Look up', 'HAPPENED': 'Happened'};

const _dayNames = {'MON': 'Mon', 'TUE': 'Tue', 'WED': 'Wed', 'THU': 'Thu', 'FRI': 'Fri', 'SAT': 'Sat', 'SUN': 'Sun'};
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// One thing Ally read from what the person gave, or one it keeps.
class GivenItem {
  String kind;
  String topic;
  String title;
  final String? id;
  final String? detail;
  final List<String> days;
  final String? time;
  final String? date;
  final List<Json> numbers;
  final String? quote;

  GivenItem({required this.kind, required this.topic, required this.title, this.id, this.detail, this.days = const [], this.time, this.date, this.numbers = const [], this.quote});

  factory GivenItem.fromJson(Json j) => GivenItem(
    id: asStringOrNull(j['id']),
    kind: asString(j['kind'], 'LOOKUP'),
    topic: asString(j['topic'], 'Other'),
    title: asString(j['title']),
    detail: asStringOrNull(j['detail']),
    days: [for (final d in (j['days'] as List?) ?? const []) '$d'],
    time: asStringOrNull(j['time']),
    date: asStringOrNull(j['date']),
    numbers: ((j['numbers'] as List?) ?? const []).whereType<Json>().toList(),
    quote: asStringOrNull(j['quote']),
  );

  Json toSave() => {'kind': kind, 'topic': topic, 'title': title, 'detail': detail, 'days': days, 'time': time, 'date': date, 'numbers': numbers, 'quote': quote};

  /// "Mon, Wed · 19:00", "28 Nov · 500", whatever is known.
  String get facts {
    final when = date == null ? null : DateTime.tryParse(date!);
    return [
      if (days.length == 7) 'Every day' else if (days.isNotEmpty) days.map((d) => _dayNames[d] ?? d).join(', '),
      ?time,
      if (when != null) '${when.day} ${_months[when.month - 1]}',
      for (final n in numbers) [if (n['label'] != null) '${n['label']}', '${_number(n['value'])}${n['unit'] == null ? '' : ' ${n['unit']}'}'].join(' '),
    ].join(' · ');
  }

  static String _number(Object? v) => v is double && v == v.roundToDouble() ? '${v.toInt()}' : '$v';
}

/// Items under their part of life, in the order first seen.
Map<String, List<GivenItem>> byTopic(List<GivenItem> items) {
  final out = <String, List<GivenItem>>{};
  for (final i in items) {
    (out[i.topic] ??= []).add(i);
  }
  return out;
}
