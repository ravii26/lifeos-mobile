import 'package:flutter/material.dart';

import '../../core/life/app_lock.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import 'you_page.dart';

/// You → App lock: one switch. Asks for the phone's lock when Ally opens.
class AppLockPage extends StatefulWidget {
  /// For tests: whether the phone has a lock, and what unlocking returns.
  final Future<bool> Function()? available;
  final Future<bool> Function()? confirm;
  const AppLockPage({super.key, this.available, this.confirm});

  @override
  State<AppLockPage> createState() => _AppLockPageState();
}

class _AppLockPageState extends State<AppLockPage> {
  bool? _on;
  bool _can = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final on = await AppLock.enabled();
    final can = await (widget.available ?? AppLock.available)();
    if (!mounted) return;
    setState(() {
      _on = on;
      _can = can;
    });
  }

  Future<void> _set(bool on) async {
    // Turning it on asks once, so nobody locks themselves out by mistake.
    if (on && !await (widget.confirm ?? AppLock.confirm)()) return;
    await AppLock.setEnabled(on);
    if (mounted) setState(() => _on = on);
  }

  @override
  Widget build(BuildContext context) => YouPage(
        title: 'App lock',
        sub: 'Ally asks for your phone’s own lock when it opens, and again after a minute away.',
        loading: _on == null,
        children: (themed, c) => [
          youRows(c, [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Sp.x3),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Lock Ally', style: AllyType.body(color: c.ink, w: FontWeight.w500)),
                    Text(_can ? 'PIN, pattern or fingerprint, as your phone uses' : 'Set a screen lock on your phone first', style: AllyType.small(color: c.muted)),
                  ]),
                ),
                const SizedBox(width: Sp.x3),
                AllySwitch(value: _on == true, semanticLabel: 'Lock Ally', onChanged: _can || _on == true ? _set : null),
              ]),
            ),
          ]),
          Text('Ally keeps only this switch. Your phone checks the lock.', style: AllyType.small(color: c.faint)),
        ],
      );
}
