import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Private writing and voice recordings (plan F12, F22, EM11, PV8). They stay
/// in the app's own folder on this phone: never sent to the server or to AI,
/// not in exports, and removed on sign-out.
class PrivateStore {
  /// Set once anything private is kept, so sign-out only touches files when there are some.
  static const usedKey = 'ally_private_used_v1';

  static Future<void> _markUsed() async => (await SharedPreferences.getInstance()).setBool(usedKey, true);

  static Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/private');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<File> _notesFile() async => File('${(await _dir()).path}/writing.json');

  /// Newest first.
  static Future<List<PrivateNote>> notes() async {
    try {
      final f = await _notesFile();
      if (!await f.exists()) return [];
      final list = (jsonDecode(await f.readAsString()) as List).whereType<Map>().map((m) => PrivateNote.fromJson(m.cast<String, dynamic>())).toList();
      list.sort((a, b) => b.at.compareTo(a.at));
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<PrivateNote> list) async =>
      (await _notesFile()).writeAsString(jsonEncode(list.map((n) => n.toJson()).toList()));

  static Future<PrivateNote> addNote(String text, {DateTime? at}) async {
    final n = PrivateNote('${DateTime.now().microsecondsSinceEpoch}', text, at ?? DateTime.now());
    await _write([n, ...await notes()]);
    await _markUsed();
    return n;
  }

  static Future<void> removeNote(String id) async => _write((await notes()).where((n) => n.id != id).toList());

  static Future<void> restoreNote(PrivateNote n) async => _write([n, ...(await notes()).where((x) => x.id != n.id)]);

  // ---- recordings ----

  static const _rec = MethodChannel('ally/record');

  static Future<Directory> _recDir() async {
    final d = Directory('${(await _dir()).path}/recordings');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// "recording", "needsPermission", or null when it couldn't start.
  static Future<String?> startRecording() async {
    try {
      await _markUsed();
      final path = '${(await _recDir()).path}/${DateTime.now().millisecondsSinceEpoch}.m4a';
      return await _rec.invokeMethod<String>('start', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// The file, or null when nothing was kept.
  static Future<File?> stopRecording() async {
    try {
      final p = await _rec.invokeMethod<String>('stop');
      return p == null ? null : File(p);
    } catch (_) {
      return null;
    }
  }

  /// Newest first.
  static Future<List<File>> recordings() async {
    try {
      final files = (await _recDir()).listSync().whereType<File>().where((f) => f.path.endsWith('.m4a')).toList();
      files.sort((a, b) => b.path.compareTo(a.path));
      return files;
    } catch (_) {
      return [];
    }
  }

  static DateTime recordedAt(File f) {
    final ms = int.tryParse(f.uri.pathSegments.last.replaceAll('.m4a', ''));
    return ms == null ? f.lastModifiedSync() : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Everything private, on sign-out.
  static Future<void> wipe() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(usedKey) != true) return;
      final d = Directory('${(await getApplicationDocumentsDirectory()).path}/private');
      if (await d.exists()) await d.delete(recursive: true);
      await prefs.remove(usedKey);
    } catch (_) {}
  }
}

class PrivateNote {
  final String id;
  final String text;
  final DateTime at;
  const PrivateNote(this.id, this.text, this.at);

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'at': at.toIso8601String()};
  factory PrivateNote.fromJson(Map<String, dynamic> j) => PrivateNote('${j['id']}', '${j['text']}', DateTime.tryParse('${j['at']}') ?? DateTime.now());
}
