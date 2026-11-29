import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/appearance.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';

/// App lock (plan PV2): when on, Ally asks for the phone's own lock (PIN,
/// pattern or fingerprint, Android's screen) when it opens and when it comes
/// back after a minute away. Nothing is stored by Ally but the switch.
class AppLock {
  static const _channel = MethodChannel('ally/system');
  static const key = 'ally_app_lock_v1';

  /// Away this long and it asks again.
  static const away = Duration(minutes: 1);

  static Future<bool> enabled() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(key) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setEnabled(bool on) async => (await SharedPreferences.getInstance()).setBool(key, on);

  /// The phone has a lock to ask for.
  static Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('lockAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shows the phone's lock screen; true when unlocked. With no lock on the
  /// phone (or off Android) it lets them in rather than locking them out.
  static Future<bool> confirm() async {
    try {
      return await _channel.invokeMethod<bool>('confirmLock') ?? true;
    } catch (_) {
      return true;
    }
  }
}

/// Wraps the signed-in app: covered until unlocked when App lock is on.
class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _asking = false;
  DateTime? _left;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppLock.enabled().then((on) {
      if (on && mounted) {
        setState(() => _locked = true);
        _ask();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    // The lock screen itself pauses the app: that isn't leaving.
    if (_asking) return;
    if (state == AppLifecycleState.paused) _left = DateTime.now();
    if (state == AppLifecycleState.resumed && _left != null) {
      final gone = DateTime.now().difference(_left!);
      _left = null;
      if (gone >= AppLock.away && await AppLock.enabled() && mounted) {
        setState(() => _locked = true);
        _ask();
      }
    }
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    final ok = await AppLock.confirm();
    _asking = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return Theme(
      data: AllyAppearance.themeOf(context),
      child: Builder(builder: (context) {
        final c = context.ac;
        return Scaffold(
          backgroundColor: c.bg,
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(Sp.x6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.lock_outline_rounded, size: 40, color: c.muted),
                  const SizedBox(height: Sp.x4),
                  Text('Ally is locked', style: AllyType.h2(color: c.ink), textAlign: TextAlign.center),
                  const SizedBox(height: Sp.x2),
                  Text('Unlock with your phone’s lock.', style: AllyType.body(color: c.muted), textAlign: TextAlign.center),
                  const SizedBox(height: Sp.x5),
                  AllyButton('Unlock', onPressed: _ask),
                ]),
              ),
            ),
          ),
        );
      }),
    );
  }
}
