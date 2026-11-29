// A photo of a book page (plan Part J: CP5): the line worth keeping, picked by
// code, so it can be offered as something to try. Null when the page isn't
// prose (a bill, a list, a timetable) or is too short.

const _advice = r"\b(?:you|your|try|start|stop|instead|never|always|every|habit|small|one|first|best|key|secret|if|when|because)\b";

String? pageHighlight(String text) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.split(' ').length < 40) return null;
  // Mostly words, not numbers: prose, not a bill or a table.
  final digits = RegExp(r'\d').allMatches(clean).length;
  if (digits > clean.length * 0.08) return null;
  final sentences = clean
      .split(RegExp(r'(?<=[.!?])\s+'))
      .map((s) => s.trim())
      .where((s) {
        final n = s.split(' ').length;
        return n >= 7 && n <= 32 && RegExp(r'[.!?]$').hasMatch(s);
      })
      .toList();
  if (sentences.isEmpty) return null;
  int score(String s) => RegExp(_advice, caseSensitive: false).allMatches(s).length * 3 - (s.split(' ').length - 16).abs() ~/ 4;
  sentences.sort((a, b) => score(b).compareTo(score(a)));
  return sentences.first;
}
