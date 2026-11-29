import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_mobile/core/api/pending_talk.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('told offline: kept in order on the phone, dropped once sent (CP10)', () async {
    await PendingTalk.add('call bank tmrw 11');
    await PendingTalk.add('idea: sell online');
    await PendingTalk.add('   ');
    expect(await PendingTalk.all(), ['call bank tmrw 11', 'idea: sell online']);
    await PendingTalk.drop('call bank tmrw 11');
    expect(await PendingTalk.all(), ['idea: sell online']);
  });
}
