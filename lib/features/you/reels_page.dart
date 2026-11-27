import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/appearance.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../firstrun/first_run_data.dart' show clockText;
import '../firstrun/setup_store.dart';

/// Off in builds installed from a file: Play Protect blocks the accessibility
/// permission it needs (AndroidManifest.xml).
const reelsPauseOffered = false;

/// The pause before Reels and Shorts: what it does, consent, on or off.
/// Android only; the work is done by ReelsPauseService.
class ReelsPage extends StatefulWidget {
  const ReelsPage({super.key});

  static const channel = MethodChannel('ally/reels');

  @override
  State<ReelsPage> createState() => _ReelsPageState();
}

class _ReelsPageState extends State<ReelsPage> with WidgetsBindingObserver {
  bool? _on;
  bool _allowed = false;
  int _minutes = 0;
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's settings: look again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final s = (await ReelsPage.channel.invokeMapMethod<String, dynamic>('status'))!;
      if (!mounted) return;
      setState(() {
        _on = s['enabled'] == true;
        _allowed = s['serviceOn'] == true;
        _minutes = (s['minutes'] as int?) ?? 0;
      });
    } catch (_) {
      if (mounted) setState(() => _unavailable = true);
    }
  }

  Future<void> _set(bool on) async {
    var lightsOut = '';
    final profile = await SetupStore.load();
    final minute = profile?['routine']?['lightsOut'] as int?;
    if (minute != null) lightsOut = clockText(minute);
    await ReelsPage.channel.invokeMethod('set', {'enabled': on, 'lightsOut': lightsOut});
    if (on && !_allowed) await ReelsPage.channel.invokeMethod('openAccessibilitySettings');
    await _load();
  }

  @override
  Widget build(BuildContext context) => Theme(data: AllyAppearance.themeOf(context), child: Builder(builder: _page));

  Widget _page(BuildContext themed) {
    final c = themed.ac;
    final on = _on;
    Widget line(String s) => Padding(padding: const EdgeInsets.only(bottom: Sp.x3), child: Text(s, style: AllyType.body(color: c.muted)));
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(backgroundColor: c.bg, foregroundColor: c.ink, elevation: 0, scrolledUnderElevation: 0),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Sp.side, 0, Sp.side, Sp.x6),
          children: [
            Text('Pause before Reels', style: AllyType.h1(color: c.ink)),
            const SizedBox(height: Sp.x3),
            if (_unavailable)
              line('This works on Android phones only.')
            else if (on == null)
              const AllySkeleton(height: 160, radius: Rad.card)
            else ...[
              line('When you open Reels in Instagram or Shorts in YouTube, Ally shows a short pause: today’s minutes, your lights-out time, and “Open”, which always works in one tap.'),
              line('To do this it uses Android’s accessibility permission, only to notice that Reels or Shorts is on screen. It does not read, keep or send anything you see or type.'),
              if (!on)
                AllyButton('I agree, turn it on', wide: true, onPressed: () => _set(true))
              else ...[
                AllyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(_allowed ? 'The pause is on.' : 'One step left: allow it in Android.', style: AllyType.h2(color: c.ink)),
                      const SizedBox(height: Sp.x1),
                      Text(
                        _allowed
                            ? (_minutes > 0 ? 'Reels and Shorts today: $_minutes min.' : 'It shows the next time you open Reels or Shorts.')
                            : 'In Accessibility, open Ally’s pause and switch it on. If Android says it is restricted: hold the Ally icon, open App info, tap ⋮, then “Allow restricted settings”.',
                        style: AllyType.body(color: c.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Sp.x3),
                if (!_allowed) AllyButton('Open Accessibility settings', wide: true, onPressed: () => ReelsPage.channel.invokeMethod('openAccessibilitySettings')),
                AllyButton('Turn the pause off', kind: AllyButtonKind.ghost, wide: true, onPressed: () => _set(false)),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
