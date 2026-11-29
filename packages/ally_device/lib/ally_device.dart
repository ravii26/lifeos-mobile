import 'package:flutter/services.dart';

/// Readings that work in the hourly background job as well as in the app.
/// Everything returns null when it can't be read; nothing is sent anywhere.
class AllyDevice {
  static const _channel = MethodChannel('ally/device');

  /// Screen on/off times over the last [hours], oldest first, or null
  /// without usage access (or off Android).
  static Future<List<(DateTime, bool)>?> screenEvents({int hours = 24}) async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('screenEvents', {'hours': hours});
      if (raw == null) return null;
      return [
        for (final e in raw)
          if (e is List && e.length == 2) (DateTime.fromMillisecondsSinceEpoch((e[0] as num).toInt()), e[1] == true),
      ];
    } catch (_) {
      return null;
    }
  }

  /// The battery now, or null when it can't be read.
  static Future<({int level, bool charging, bool saver})?> battery() async {
    try {
      final m = await _channel.invokeMethod<Map<Object?, Object?>>('battery');
      if (m == null) return null;
      return (level: (m['level'] as num?)?.toInt() ?? 100, charging: m['charging'] == true, saver: m['saver'] == true);
    } catch (_) {
      return null;
    }
  }
}
