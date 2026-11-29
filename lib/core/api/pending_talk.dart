import 'package:shared_preferences/shared_preferences.dart';

/// Words told to Ally while offline or while the server is down (plan Part J:
/// CP10): from Talk, or typed on a notification's "Tell Ally". Kept on the
/// phone, so closing the app loses nothing, and sent in order when Ally can
/// be reached again (ChatCubit.retryPending).
class PendingTalk {
  static const key = 'ally_pending_talk_v1';
  static const _max = 50;

  static Future<List<String>> all() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload(); // the notification's background isolate may have written
      return p.getStringList(key) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> add(String words) async {
    final w = words.trim();
    if (w.isEmpty) return;
    try {
      final p = await SharedPreferences.getInstance();
      final list = [...(p.getStringList(key) ?? const <String>[]), w];
      await p.setStringList(key, list.length > _max ? list.sublist(list.length - _max) : list);
    } catch (_) {}
  }

  /// Takes the oldest one off once it was sent.
  static Future<void> drop(String words) async {
    try {
      final p = await SharedPreferences.getInstance();
      final list = [...(p.getStringList(key) ?? const <String>[])];
      final i = list.indexOf(words);
      if (i >= 0) list.removeAt(i);
      await p.setStringList(key, list);
    } catch (_) {}
  }
}
