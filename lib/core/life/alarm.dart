import 'package:flutter/services.dart';

/// "Wake me at 6:30", "set an alarm for 7", "alarm 5:45 am": the time asked
/// for, or null. A bare hour before noon is the morning; "pm" or a 24-hour
/// time is taken as written. Nothing else is read as an alarm.
({int hour, int minute})? alarmAsked(String text) {
  final t = text.trim().toLowerCase();
  final m = RegExp(r'^(?:please\s+)?(?:wake me(?: up)?|set (?:an |my |the )?alarm|alarm)\s*(?:at|for)?\s*(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)?\s*(?:tomorrow|today)?\s*[.!]?$')
      .firstMatch(t);
  if (m == null) return null;
  var hour = int.parse(m.group(1)!);
  final minute = int.tryParse(m.group(2) ?? '0') ?? 0;
  final half = m.group(3)?.replaceAll('.', '');
  if (hour > 23 || minute > 59) return null;
  if (half == 'pm' && hour < 12) hour += 12;
  if (half == 'am' && hour == 12) hour = 0;
  return (hour: hour, minute: minute);
}

String alarmText(int hour, int minute) => '$hour:${minute.toString().padLeft(2, '0')}';

/// Opens the phone's clock with the alarm filled in; the person saves it there.
Future<bool> openAlarm(int hour, int minute, {String label = 'Ally'}) async {
  try {
    return await const MethodChannel('ally/alarm').invokeMethod<bool>('set', {'hour': hour, 'minute': minute, 'label': label}) ?? false;
  } catch (_) {
    return false;
  }
}
