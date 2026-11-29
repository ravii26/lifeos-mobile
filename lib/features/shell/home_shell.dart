import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/api/api_client.dart';
import '../../core/di/service_locator.dart';
import '../../core/life/timezone_sync.dart';
import '../../core/intents/capture_intent_bus.dart';
import '../../core/notifications/agenda_sync.dart';
import '../../core/notifications/notification_service.dart';
import '../../data/models/user.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/appearance.dart';
import '../../design/components.dart' show showAllyToast;
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../areas/areas_home_screen.dart';
import '../chat/chat_cubit.dart';
import '../chat/starters.dart';
import '../library/save_flow.dart';
import '../talk/talk_screen.dart';
import '../guide/tonight_cubit.dart';
import '../places/now_cubit.dart';
import '../you/you_tab.dart';
import '../today/today_screen.dart';
import '../week/week_screen.dart';
import 'life_cubit.dart';

// The four tabs of the frozen design: Now · Life · Looking back · You.
// Talk opens over them from the capture bar on Now (no + in the bar).
const _nowPlace = 0;
const _lifePlace = 1;
const _backPlace = 2;
const _youPlace = 3;
const _talkPlace = 4;

class HomeShell extends StatefulWidget {
  final AppUser user;
  const HomeShell({super.key, required this.user});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  // The `LifeCubit`-scoped context, captured each build — needed so a
  // capture intent (share/voice) that arrives outside the widget tree's own
  // event handlers can still open the Capture sheet with the Cubit in scope.
  BuildContext? _cubitContext;
  StreamSubscription<PendingCaptureIntent>? _captureIntentSub;
  StreamSubscription<String>? _openedSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // No permission pop-up here: notifications are asked for when the first
    // reminder is set, with the reason (doc 17).
    // Behaviour signal: the app was opened (once per session, on shell mount).
    getIt<LifeRepository>().recordBehavior('APP_OPEN').ignore();
    // A new time zone: the day follows local time (TC8). Behind the first frame.
    TimezoneSync.check(getIt<ApiClient>()).ignore();

    starterRequest.addListener(_toTalk);
    talkRequest.addListener(_openTalk);
    talkListenRequest.addListener(_openTalk);
    lifeTabRequest.addListener(_openLife);
    talkPrefill.addListener(_toTalkWithWords);
    // What Ally says on its own follows every change (debounced), and a tapped
    // notification opens the right place (ADR 0027).
    placesRefresh.addListener(AgendaSync.soon);
    _openedSub = NotificationService.instance.opened.listen(_onNotificationOpened);
    NotificationService.instance.launchKind().then((k) {
      if (k != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onNotificationOpened(k));
    }).ignore();

    final bus = getIt<CaptureIntentBus>();
    _captureIntentSub = bus.stream.listen(_handleCaptureIntent);
    final pending = bus.pending;
    if (pending != null) {
      bus.consumePending();
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _handleCaptureIntent(pending));
    }
  }

  /// The Sunday review opens the week in Talk; anything else opens Now.
  void _onNotificationOpened(String kind) {
    if (!mounted) return;
    final ctx = _cubitContext;
    final review = kind == 'WEEKLY_REVIEW' && ctx != null && ctx.mounted;
    setState(() => _index = review ? _talkPlace : _nowPlace);
    if (kind == 'MORNING') morningOpenRequest.value++;
    if (review) ctx.read<ChatCubit>().send('How was my week?').ignore();
  }

  void _openTalk() => setState(() => _index = _talkPlace);

  void _openLife() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _index = _lifePlace);
    placesRefresh.value++;
  }

  // Words to finish in Talk (a note's "Add to this note"): Talk fills its box.
  void _toTalkWithWords() {
    if (talkPrefill.value == null) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (_index != _talkPlace) setState(() => _index = _talkPlace);
  }

  // A starter tapped on any screen: leave pages opened from My life and go to Talk.
  void _toTalk() {
    if (starterRequest.value == null) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (_index != _talkPlace) setState(() => _index = _talkPlace);
  }

  @override
  void dispose() {
    starterRequest.removeListener(_toTalk);
    talkRequest.removeListener(_openTalk);
    talkListenRequest.removeListener(_openTalk);
    lifeTabRequest.removeListener(_openLife);
    talkPrefill.removeListener(_toTalkWithWords);
    placesRefresh.removeListener(AgendaSync.soon);
    _openedSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _captureIntentSub?.cancel();
    super.dispose();
  }

  /// Back in the app: send anything done offline, then refresh the card and
  /// answer chat messages written without a connection.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    TimezoneSync.check(getIt<ApiClient>()).ignore();
    final context = _cubitContext;
    getIt<LifeRepository>().syncOffline().then((_) {
      if (context == null || !context.mounted) return;
      context.read<TonightCubit>().load();
      context.read<NowCubit>().load();
      context.read<ChatCubit>().retryPending();
      placesRefresh.value++;
    }).ignore();
    AgendaSync.now();
  }

  void _handleCaptureIntent(PendingCaptureIntent intent) {
    getIt<CaptureIntentBus>().consumePending();
    final context = _cubitContext;
    if (context == null || !context.mounted) return;
    // A shared link or screenshot is a save: turn it into an action instead
    // of filing it. Plain shared text stays a normal capture.
    final isSave = intent.fromShare &&
        (intent.imagePath != null ||
            RegExp(r'https?://').hasMatch(intent.text ?? ''));
    if (isSave) {
      final tonight = context.read<TonightCubit>();
      final now = context.read<NowCubit>();
      openSaveFlow(
        context,
        SaveSource(
            text: intent.text,
            imagePath: intent.imagePath,
            imageMime: intent.imageMime),
      ).then((changed) {
        if (changed) {
          tonight.load();
          now.load();
          placesRefresh.value++;
        }
      });
      return;
    }
    // Words shared from another app, or "capture by voice": Talk, with the words started.
    final words = intent.text?.trim();
    if (words != null && words.isNotEmpty) {
      talkPrefill.value = words;
    } else {
      setState(() => _index = _talkPlace);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => LifeCubit(getIt<LifeRepository>())..load()),
        // Still loaded: it schedules the nightly nudge and answers it from the notification.
        BlocProvider(create: (_) => TonightCubit(getIt<LifeRepository>())..load()),
        BlocProvider(create: (_) => NowCubit(getIt<LifeRepository>())..load()),
        // Anything told while offline is sent once Ally can be reached (CP10).
        BlocProvider(create: (_) => ChatCubit(getIt<LifeRepository>())..retryPending()),
      ],
      child: Builder(builder: (context) {
        _cubitContext = context;
        return PopScope(
          // Back from My life or Talk returns to Now; back on Now leaves the app.
          canPop: _index == _nowPlace,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(() => _index = _nowPlace);
          },
          child: Scaffold(
            backgroundColor: AllyAppearance.colorsOf(context).bg,
            body: BlocListener<LifeCubit, LifeState>(
              listenWhen: (prev, curr) => curr.error != null && curr.error != prev.error,
              listener: (context, state) {
                showAllyToast(context, state.error!);
                context.read<LifeCubit>().clearError();
              },
              child: IndexedStack(
                index: _index,
                children: [
                  TodayScreen(firstName: widget.user.firstName),
                  const AreasHomeScreen(),
                  const WeekScreen(),
                  YouTab(user: widget.user),
                  TalkScreen(onClose: () => setState(() => _index = _nowPlace)),
                ],
              ),
            ),
            bottomNavigationBar: _index == _talkPlace
                ? null
                : _BottomNav(
                    index: _index,
                    onTalk: () => setState(() => _index = _talkPlace),
                    onListen: () => talkListenRequest.value++,
                    onTap: (i) {
                      setState(() => _index = i);
                      // Looking at a place again always shows what is true now.
                      placesRefresh.value++;
                    },
                  ),
          ),
        );
      }),
    );
  }
}

/// The bottom of every tab: on Now, the capture bar ("Capture anything…",
/// with the mic); then the four tabs, each an icon over a word.
class _BottomNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onTalk;
  final VoidCallback onListen;
  const _BottomNav({required this.index, required this.onTap, required this.onTalk, required this.onListen});

  static const _tabs = [
    (_nowPlace, 'Now', Icons.wb_sunny_outlined, Icons.wb_sunny_rounded),
    (_lifePlace, 'Life', Icons.spa_outlined, Icons.spa_rounded),
    (_backPlace, 'Looking back', Icons.history_rounded, Icons.history_rounded),
    (_youPlace, 'You', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  Widget _tab(AllyColors c, (int, String, IconData, IconData) t) {
    final on = index == t.$1;
    final color = on ? c.accentInk : c.faint;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: t.$2,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(t.$1),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: Motion.d2,
              curve: Motion.ease,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
              decoration: BoxDecoration(
                color: on ? c.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(Rad.chip),
              ),
              child: Icon(on ? t.$4 : t.$3, size: 22, color: color),
            ),
            const SizedBox(height: 3),
            Text(t.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AllyType.eyebrow(color: color).copyWith(fontSize: 12, fontWeight: on ? FontWeight.w700 : FontWeight.w600)),
          ]),
        ),
      ),
    );
  }

  Widget _capture(AllyColors c) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.side, Sp.x2, Sp.side, Sp.x2),
        child: Material(
          color: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Rad.button),
            side: BorderSide(color: c.line),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rad.button)),
            onTap: onTalk,
            child: SizedBox(
              height: 52,
              child: Row(children: [
                const SizedBox(width: 14),
                Icon(Icons.edit_outlined, size: 20, color: c.muted),
                const SizedBox(width: Sp.x3),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Tell Ally something',
                    excludeSemantics: true,
                    child: Text('Capture anything…', maxLines: 1, overflow: TextOverflow.ellipsis, style: AllyType.body(color: c.faint)),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Speak to Ally',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.all(Sp.x2),
                    child: Material(
                      color: c.raised,
                      borderRadius: BorderRadius.circular(11),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: onListen,
                        child: SizedBox(width: 36, height: 36, child: Icon(Icons.mic_none_rounded, size: 20, color: c.ink)),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = AllyAppearance.colorsOf(context);
    return Material(
      color: c.bg,
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (index == _nowPlace) _capture(c),
          DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line, width: 0.5))),
            child: SizedBox(
              height: 64,
              child: Row(children: [for (final t in _tabs) _tab(c, t)]),
            ),
          ),
        ]),
      ),
    );
  }
}
