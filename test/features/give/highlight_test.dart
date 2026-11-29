import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/features/give/highlight.dart';

void main() {
  test('a book page: the line worth trying (CP5)', () {
    const page = 'Most people think change needs a big start. It rarely does. The research on habits keeps finding the same thing across many groups of people and many years of study. '
        'If you want a habit to stick, make the first step so small that you cannot say no to it. Motivation comes and goes like weather in the hills. '
        'Systems stay when the mood is gone, and that is the whole point of having them in the first place.';
    expect(pageHighlight(page), 'If you want a habit to stick, make the first step so small that you cannot say no to it.');
  });

  test('a bill, a list or a short note: nothing', () {
    expect(pageHighlight('Milk 2, eggs 12, bread 1'), isNull);
    expect(pageHighlight(List.filled(30, 'Item 12 qty 3 rate 45.00 total 135.00').join(' ')), isNull);
  });
}
