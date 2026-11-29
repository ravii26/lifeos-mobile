import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/notifications/notification_service.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import 'day_shape.dart';

/// Open Ally at night (plan Part J: NT2): what got done today, in wins-only
/// words, and that tomorrow starts fresh. Nothing is asked; nothing has to be
/// set for tomorrow. From 9 PM until 3 AM.
class NightCard extends StatelessWidget {
  final List<TodayItem> items;
  final DateTime now;
  const NightCard({super.key, required this.items, required this.now});

  static bool showsAt(DateTime now) => now.hour >= 21 || now.hour < 3;

  @override
  Widget build(BuildContext context) {
    if (!showsAt(now)) return const SizedBox.shrink();
    final c = context.ac;
    final done = items.where((i) => i.done).map((i) => i.title).toList();
    return AllyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AllyKick('Today, done', icon: Icons.nightlight_outlined),
        const SizedBox(height: Sp.x3),
        if (done.isEmpty)
          Text('A quieter day. Rest counts too.', style: AllyType.body(color: c.ink))
        else ...[
          for (final t in done.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 3), child: Icon(Icons.check_rounded, size: 16, color: c.done)),
                const SizedBox(width: Sp.x2),
                Expanded(child: Text(t, style: AllyType.body(color: c.ink))),
              ]),
            ),
          if (done.length > 4) Text('and ${done.length - 4} more', style: AllyType.small(color: c.faint)),
        ],
        const SizedBox(height: Sp.x2),
        Text("Tomorrow's first thing will be here in the morning. Nothing to set now.", style: AllyType.small(color: c.muted)),
      ]),
    );
  }
}

/// Notifications turned off for Ally (TC4): said once, then pull-only. Ally
/// keeps everything on Now and never asks again.
class NotificationsOffNote extends StatefulWidget {
  /// For tests: whether notifications are allowed.
  final Future<bool> Function()? allowed;
  const NotificationsOffNote({super.key, this.allowed});

  static const toldKey = 'ally_notifications_off_told_v1';

  @override
  State<NotificationsOffNote> createState() => _NotificationsOffNoteState();
}

class _NotificationsOffNoteState extends State<NotificationsOffNote> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final ok = await (widget.allowed ?? NotificationService.instance.notificationsAllowed)();
      if (ok) return;
      final p = await SharedPreferences.getInstance();
      if (p.getBool(NotificationsOffNote.toldKey) == true) return;
      await p.setBool(NotificationsOffNote.toldKey, true);
      if (mounted) setState(() => _show = true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return AllyBanner(
      "Notifications are off for Ally, so it won't speak up. Everything stays here on Now; that's fine too.",
      icon: Icons.notifications_off_outlined,
    );
  }
}
