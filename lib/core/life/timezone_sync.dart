import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';

/// The phone moved to another time zone (plan Part J: TC8): the server's day
/// shape follows local time. Sent only when the phone's zone differs from the
/// last one sent; never throws, never blocks the first frame.
class TimezoneSync {
  static const sentKey = 'ally_tz_sent_v1';

  static Future<void> check(ApiClient api) async {
    try {
      final tz = await FlutterTimezone.getLocalTimezone();
      if (tz.isEmpty) return;
      final p = await SharedPreferences.getInstance();
      if (p.getString(sentKey) == tz) return;
      await api.put('/auth/timezone', body: {'timezone': tz});
      await p.setString(sentKey, tz);
    } catch (_) {
      // Offline or an older server: tried again next time the app opens.
    }
  }
}
