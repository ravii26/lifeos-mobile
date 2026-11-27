import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/features/firstrun/setup_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a message switched off at setup is not scheduled; without setup all are', () async {
    SharedPreferences.setMockInitialValues({});
    final none = await SetupStore.moments();
    for (final kind in ['MORNING', 'FREE', 'DUE']) {
      expect(SetupStore.allows(none, kind), isTrue);
    }
    SharedPreferences.setMockInitialValues({
      SetupStore.key: jsonEncode({
        'moments': {'morningCard': false, 'freeTime': true},
      }),
    });
    final chosen = await SetupStore.moments();
    expect(SetupStore.allows(chosen, 'MORNING'), isFalse);
    expect(SetupStore.allows(chosen, 'FREE'), isTrue);
    expect(SetupStore.allows(chosen, 'DUE'), isTrue);
  });
}
