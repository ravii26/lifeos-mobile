import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../give/give_screen.dart';
import '../give/kept_screen.dart';
import '../../core/api/api_exception.dart';
import '../../core/di/service_locator.dart';
import '../../core/notifications/agenda_sync.dart';
import '../../data/models/user.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/appearance.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../auth/bloc/auth_bloc.dart';
import '../guide/guide_style.dart' show G;
import '../more/reminders_check_screen.dart';
import '../shell/life_cubit.dart';
import '../tasks/task_detail_screen.dart';
import '../design_preview/design_preview_screen.dart';
import '../firstrun/save_account.dart';
import '../library/library_page.dart';
import '../areas/area_page.dart';
import '../areas/areas_overview.dart';
import 'account_page.dart';
import 'ally_works_page.dart';
import 'appearance_page.dart';
import 'decide_screen.dart';
import 'history_page.dart';
import 'memories_page.dart';
import '../life/life_page.dart';
import 'day_learning_page.dart';
import 'moments_page.dart';
import 'app_lock_page.dart';
import 'food_page.dart';
import 'private_page.dart';
import 'reels_page.dart';
import 'reminders_page.dart';
import 'search_page.dart';
import 'your_week_page.dart';
import 'you_page.dart';

/// One row on the You tab.
class _Entry {
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _Entry(this.icon, this.title, this.sub, this.onTap);
}

/// You: everything that is not today, an area or the week. It replaces My
/// life; every place My life reached is still here. Pages not rebuilt yet
/// open in the earlier look.
class YouTab extends StatefulWidget {
  final AppUser user;

  /// For tests.
  final LifeRepository? repo;

  /// For tests: saving a guest account.
  final Claim? claim;
  const YouTab({super.key, required this.user, this.repo, this.claim});

  @override
  State<YouTab> createState() => _YouTabState();
}

class _YouTabState extends State<YouTab> {
  late final LifeRepository _repo = widget.repo ?? getIt<LifeRepository>();

  /// Opens an earlier-look page with what it reads from above.
  void _push(Widget page, {String? title}) {
    final life = context.read<LifeCubit?>();
    Widget body = title == null
        ? page
        : Scaffold(
            backgroundColor: G.bg,
            appBar: AppBar(backgroundColor: G.bg, surfaceTintColor: G.bg, foregroundColor: G.ink, elevation: 0, title: Text(title)),
            body: page,
          );
    if (life != null) body = BlocProvider.value(value: life, child: body);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => body));
  }

  /// A to-do found in Search opens its step sheet inside its area. A to-do
  /// with no area (or one past the area's next steps) opens the earlier page.
  Future<void> _openTask(String id) async {
    try {
      final data = await loadAreasOverview(_repo);
      for (var i = 0; i < data.areas.length; i++) {
        final area = data.areas[i];
        if (area.nextSteps.any((s) => s.id == id)) {
          if (!mounted) return;
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => AreaPage(area: area, colorIndex: i, canSetTime: data.full, repo: _repo, openStepId: id),
          ));
          return;
        }
      }
    } on ApiException {
      // Falls through to the earlier page.
    }
    if (mounted) _push(TaskDetailScreen(taskId: id));
  }

  Claim get _claim => widget.claim ?? getIt<AuthRepository>().claim;

  void _saveAccount() {
    final auth = context.read<AuthBloc?>();
    _push(YouPage(
      title: '',
      children: (themed, c) => [
        SaveAccountForm(
          claim: _claim,
          onSaved: (u) {
            Navigator.of(themed).pop();
            auth?.add(AuthUserUpdated(u));
            showAllyToast(themed, 'Saved. Sign in with ${u.email} on any phone.');
          },
        ),
      ],
    ));
  }

  /// An unsaved account cannot be signed back into, so ask first.
  Future<void> _signOut(BuildContext themed) async {
    final auth = context.read<AuthBloc?>();
    if (!widget.user.guest) {
      auth?.add(const AuthLogoutRequested());
      return;
    }
    final choice = await showAllySheet<String>(
      themed,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Save before signing out?', style: AllyType.h2(color: ctx.ac.ink)),
        const SizedBox(height: Sp.x1),
        Text('This account has no email yet, so after signing out nobody can open it again, including you.', style: AllyType.body(color: ctx.ac.muted)),
        const SizedBox(height: Sp.x4),
        AllyButton('Save my account', wide: true, onPressed: () => Navigator.of(ctx).pop('save')),
        const SizedBox(height: Sp.x2),
        AllyButton('Sign out and lose it', kind: AllyButtonKind.danger, wide: true, onPressed: () => Navigator.of(ctx).pop('out')),
      ]),
    );
    if (choice == 'save') _saveAccount();
    if (choice == 'out') auth?.add(const AuthLogoutRequested());
  }

  void _search() => _push(SearchPage(
        repo: _repo,
        onOpen: (hit) => switch (hit.kind) {
          'MEMORY' => _push(MemoriesPage(repo: _repo)),
          'TASK' => _openTask(hit.id),
          'NOTE' => _push(LibraryPage(repo: _repo)),
          'SAVE' => _push(LibraryPage(repo: _repo, start: LibrarySection.saved)),
          'ENTRY' => _push(KeptScreen(repo: _repo)),
          _ => null,
        },
      ));

  static String _levelWords(String l) => switch (l) {
        'QUIETER' => 'Quieter: only things that are due',
        'SILENT' => 'Silent: only the reminders you set',
        _ => 'Normal: things that are due, one message when your free time starts, follow-ups',
      };

  Future<void> _speakUp(BuildContext themed) async {
    String current = 'NORMAL';
    try {
      current = await _repo.proactivity();
    } on ApiException {
      // Shown as Normal; the choice still saves when the server answers.
    }
    if (!themed.mounted) return;
    final picked = await showAllySheet<String>(
      themed,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('How much should Ally speak up?', style: AllyType.h2(color: ctx.ac.ink)),
        const SizedBox(height: Sp.x1),
        Text('Never during your night. Reminders you set always come.', style: AllyType.body(color: ctx.ac.muted)),
        const SizedBox(height: Sp.x4),
        for (final l in const ['NORMAL', 'QUIETER', 'SILENT']) ...[
          AllyCard(
            strong: l == current,
            onTap: () => Navigator.of(ctx).pop(l),
            padding: const EdgeInsets.all(Sp.x4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_levelWords(l).split(':').first, style: AllyType.body(color: ctx.ac.ink, w: FontWeight.w600)),
              Text(_levelWords(l).split(': ').last, style: AllyType.small(color: ctx.ac.muted)),
            ]),
          ),
          const SizedBox(height: Sp.x2),
        ],
      ]),
    );
    if (picked == null || picked == current || !themed.mounted) return;
    try {
      await _repo.setProactivity(picked);
      await AgendaSync.now();
      if (themed.mounted) {
        showAllyToast(themed, '${_levelWords(picked).split(':').first} from now on.', onUndo: () async {
          try {
            await _repo.setProactivity(current);
            await AgendaSync.now();
          } catch (_) {}
        });
      }
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(data: AllyAppearance.themeOf(context), child: Builder(builder: _page));

  Widget _page(BuildContext themed) {
    final c = themed.ac;
    final things = [
      _Entry(Icons.view_agenda_outlined, 'Your life', 'Your picture, trying, ideas, rules, wins', () => _push(LifePage(repo: _repo))),
      _Entry(Icons.restaurant_outlined, 'Food log', 'Off unless you want it; a rough protein count', () => _push(FoodPage(repo: _repo))),
      _Entry(Icons.lock_outline_rounded, 'Private', 'Writing and recordings, only on this phone', () => _push(const PrivatePage())),
      _Entry(Icons.fingerprint_rounded, 'App lock', 'Ask for your phone’s lock when Ally opens', () => _push(const AppLockPage())),
      _Entry(Icons.post_add_rounded, 'Give Ally something', 'Words or a document, about anything', () => _push(GiveScreen(repo: _repo))),
      _Entry(Icons.inventory_2_outlined, 'What Ally keeps', 'What you gave it, by part of life', () => _push(KeptScreen(repo: _repo))),
      _Entry(Icons.menu_book_outlined, 'Library', 'Notes, people, saved links', () => _push(LibraryPage(repo: _repo))),
      _Entry(Icons.notifications_none_rounded, 'Reminders', 'Upcoming, and a check that they arrive',
          () => _push(RemindersPage(repo: _repo, onCheckDelivery: () => _push(const RemindersCheckScreen())))),
    ];
    final ally = [
      _Entry(Icons.auto_awesome_outlined, 'What Ally remembers', 'In your own words; private, still true, or forget', () => _push(MemoriesPage(repo: _repo))),
      _Entry(Icons.history_rounded, 'History', 'Everything Ally did, with Undo', () => _push(HistoryPage(repo: _repo))),
      _Entry(Icons.call_split_rounded, 'Help me decide', 'Two options, a suggestion, a check-in', () => _push(DecideScreen(repo: _repo))),
      if (reelsPauseOffered) _Entry(Icons.pause_circle_outline_rounded, 'Pause before Reels', 'A breath before Reels and Shorts', () => _push(const ReelsPage())),
      _Entry(Icons.notifications_none_rounded, 'When Ally speaks up', 'Morning, free time, things you asked for', () => _push(const MomentsPage())),
      _Entry(Icons.campaign_outlined, 'How much Ally speaks up', 'Normal, quieter or silent', () => _speakUp(themed)),
      _Entry(Icons.tune_rounded, 'How Ally works for you', 'What it helps with most, and how it talks', () => _push(AllyWorksPage(repo: _repo))),
      _Entry(Icons.schedule_rounded, 'Your normal day', 'Work hours, sleep, free time', () => _push(const YourWeekPage())),
      _Entry(Icons.bedtime_outlined, 'Your day, learned', 'Real sleep and wake times; bedtime a little earlier', () => _push(DayLearningPage(repo: _repo))),
    ];
    final account = [
      _Entry(Icons.contrast_rounded, 'Appearance', 'Theme, larger text, reduce motion', () => _push(const AppearancePage())),
      _Entry(Icons.shield_outlined, 'Account and privacy', 'What goes to AI, your data, delete', () {
        final auth = context.read<AuthBloc?>();
        _push(AccountPage(
          user: widget.user,
          repo: _repo,
          onSignOut: () {
            Navigator.of(context).popUntil((r) => r.isFirst);
            auth?.add(const AuthLogoutRequested());
          },
          onDesignPreview: () => _push(const DesignPreviewScreen()),
        ));
      }),
    ];
    return ColoredBox(
      color: c.bg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Sp.side, Sp.x4, Sp.side, Sp.x6),
          children: [
            Stagger(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.user.guest ? 'Not saved yet' : widget.user.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: AllyType.eyebrow(color: c.faint)),
                const SizedBox(height: Sp.x1),
                Text(widget.user.name.trim().isEmpty ? 'You' : widget.user.name, style: AllyType.h1(color: c.ink)),
              ]),
              if (widget.user.guest)
                AllyCard(
                  strong: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Save your plan', style: AllyType.h2(color: c.ink)),
                    const SizedBox(height: Sp.x1),
                    Text('Add an email so your areas and steps are kept if you change or lose this phone.', style: AllyType.body(color: c.muted)),
                    const SizedBox(height: Sp.x3),
                    AllyButton('Save my account', onPressed: _saveAccount),
                  ]),
                ),
              Pressable(
                onTap: _search,
                semanticLabel: 'Search',
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(horizontal: Sp.x4),
                  decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Rad.button), border: Border.all(color: c.line)),
                  child: Row(children: [
                    Icon(Icons.search_rounded, color: c.faint),
                    const SizedBox(width: Sp.x3),
                    Expanded(child: Text('Search notes, to-dos, saves, goals', style: AllyType.body(color: c.faint))),
                  ]),
                ),
              ),
              _group(c, 'Your things', things),
              _group(c, 'Ally', ally),
              _group(c, 'Account', account),
              AllyButton('Sign out', kind: AllyButtonKind.ghost, onPressed: () => _signOut(themed)),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _group(AllyColors c, String title, List<_Entry> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: AllyType.eyebrow(color: c.faint)),
        const SizedBox(height: Sp.x2),
        AllyCard(
          padding: const EdgeInsets.symmetric(horizontal: Sp.x3, vertical: Sp.x1),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(color: c.line, height: 1),
              Pressable(
                scale: 0.985,
                onTap: rows[i].onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Sp.x3),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(12)),
                      child: Icon(rows[i].icon, color: c.muted, size: 20),
                    ),
                    const SizedBox(width: Sp.x3),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(rows[i].title, style: AllyType.body(color: c.ink, w: FontWeight.w500)),
                        Text(rows[i].sub, style: AllyType.small(color: c.faint)),
                      ]),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.faint),
                  ]),
                ),
              ),
            ],
          ]),
        ),
      ]);
}
