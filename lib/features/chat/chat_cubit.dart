import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/api/pending_talk.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/api_exception.dart';
import '../../core/notifications/agenda_sync.dart';
import '../../core/notifications/notification_service.dart';
import '../../data/models/chat.dart';
import '../../data/repositories/life_repository.dart';
import '../places/now_cubit.dart' show lowEnergyRequest;

class ChatState extends Equatable {
  final List<ChatMessage> messages;
  final bool sending;
  final String? error;
  // Set when the assistant hands off to the save → action flow.
  final String? openSave;
  // A reminder was just set but the phone can't show it yet: ask, with the reason.
  final bool askNotifications;

  const ChatState({
    this.messages = const [],
    this.sending = false,
    this.error,
    this.openSave,
    this.askNotifications = false,
  });

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? sending,
    String? error,
    String? openSave,
    bool? askNotifications,
  }) =>
      ChatState(
        messages: messages ?? this.messages,
        sending: sending ?? this.sending,
        error: error,
        openSave: openSave,
        askNotifications: askNotifications ?? this.askNotifications,
      );

  @override
  List<Object?> get props => [messages, sending, error, openSave, askNotifications];
}

/// One chat that also acts. History lives on this device (last 60 messages)
/// and the last 10 go to the server for context.
class ChatCubit extends Cubit<ChatState> {
  final LifeRepository _repo;
  static const _prefsKey = 'chat_history_v1';
  static const _keep = 60;

  ChatCubit(this._repo) : super(const ChatState()) {
    _restore();
    _syncReminders();
    _applyMode();
    AgendaSync.now();
  }

  Future<void> _restore() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_prefsKey);
      if (raw == null) return;
      final list = (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList();
      emit(state.copyWith(messages: list));
    } catch (_) {
      // a corrupt history just starts fresh
    }
  }

  Future<void> _persist(List<ChatMessage> list) async {
    try {
      final keep = list.length > _keep ? list.sublist(list.length - _keep) : list;
      await (await SharedPreferences.getInstance())
          .setString(_prefsKey, jsonEncode([for (final m in keep) m.toJson()]));
    } catch (_) {}
  }

  // Reminders set on another device, or before a reinstall, still fire here.
  // Sick, travel and holiday mode pause everything Ally starts on its own.
  // The server holds the mode; the phone follows it.
  Future<void> _applyMode() async {
    try {
      final mode = await _repo.mode();
      final paused = mode == 'SICK' || mode == 'TRAVEL' || mode == 'HOLIDAY';
      await NotificationService.instance.setPaused(paused);
      await NotificationService.instance.syncHabitReminders(await _repo.habits());
    } catch (_) {}
  }

  Future<void> _syncReminders() async {
    try {
      await NotificationService.instance.syncReminders(await _repo.reminders());
    } catch (_) {}
  }

  /// Sends a message. Returns Ally's reply text (null when offline or on an error) so Talk mode can
  /// read it out; [spoken] asks the server to write a reply that sounds right when heard.
  Future<String?> send(String text, {bool spoken = false}) async {
    final message = text.trim();
    if (message.isEmpty || state.sending) return null;
    final history = state.messages;
    final withUser = [...history, ChatMessage(fromUser: true, text: message)];
    emit(state.copyWith(messages: withUser, sending: true));
    try {
      final reply = await _repo.chat(message, history, spoken: spoken);
      for (final a in reply.actions) {
        if (a.type == 'REMINDER_SET' && a.id != null && a.remindAt != null) {
          await NotificationService.instance.scheduleReminder(a.id!, a.text, a.remindAt!, windowEnd: a.windowEnd);
        } else if (a.type == 'ITEM_UPDATED' && a.kind == 'TASK' && a.id != null && a.remindAt != null) {
          // "Move it to Friday", "change it to 7 pm": the notification moves too.
          await NotificationService.instance.cancelReminder(a.id!);
          await NotificationService.instance.scheduleReminder(a.id!, a.text, a.remindAt!, windowEnd: a.windowEnd);
        } else if (a.type == 'ITEM_UPDATED' && a.kind == 'HABIT') {
          await NotificationService.instance.syncHabitReminders(await _repo.habits());
        } else if (a.type == 'UNDONE' && a.kind == 'TASK' && a.id != null) {
          await _syncReminders();
        } else if (a.type == 'LOW_ENERGY') {
          lowEnergyRequest.value = a.kind == 'ON';
        } else if (a.type == 'PREFERENCE_SET') {
          // "Be quieter" / "go silent": the briefing, nudges and wrap-up are rescheduled to match.
          AgendaSync.now();
        } else if (a.type == 'ITEM_REMOVED' && a.kind == 'TASK' && a.id != null) {
          // "Delete my passport reminder": the alarm goes with it.
          await NotificationService.instance.cancelReminder(a.id!);
        } else if (a.type == 'ITEM_REMOVED' && a.kind == 'HABIT' || a.type == 'UNDONE' && a.kind == 'HABIT') {
          await NotificationService.instance.syncHabitReminders(await _repo.habits());
        } else if (a.type == 'MODE_SET') {
          await _applyMode();
        } else if (a.type == 'NUDGE_SET') {
          // The Tonight screen reloads after any action and reschedules from these.
          a.kind == 'MORNING'
              ? await NotificationService.instance.setMorningTime(a.time)
              : await NotificationService.instance.setNightlyTime(a.time);
        }
      }
      final needsAlerts = reply.actions.any((a) =>
          !a.undone && (a.type == 'REMINDER_SET' || (a.type == 'NUDGE_SET' && a.time != null)));
      final ask = needsAlerts && !_notifyAnswered && await _alertsBlocked();
      // Anything changed: the day's briefing, nudges and wrap-up follow.
      if (reply.actions.isNotEmpty) AgendaSync.soon();
      final save = reply.actions.where((a) => a.type == 'OPEN_SAVE').firstOrNull;
      final list = [
        ...withUser,
        ChatMessage(
          fromUser: false,
          text: reply.reply,
          role: reply.role,
          actions: reply.actions.where((a) => a.type != 'OPEN_SAVE').toList(),
          suggestions: reply.suggestions,
          capacity: reply.capacity,
          aiDown: reply.aiDown,
          aiLimit: reply.aiLimit,
        ),
      ];
      emit(state.copyWith(messages: list, sending: false, openSave: save?.text, askNotifications: ask ? true : null));
      await _persist(list);
      return reply.reply;
    } on ApiException catch (e) {
      if (e.statusCode == null || e.statusCode == 502 || e.statusCode == 503 || e.statusCode == 504) {
        // Offline or the server is down or waking: kept on the phone and sent later (CP10).
        _pending.add(message);
        await PendingTalk.add(message);
        final list = [
          ...withUser,
          const ChatMessage(fromUser: false, text: "You're offline right now. I'll answer this as soon as you're back."),
        ];
        emit(state.copyWith(messages: list, sending: false));
        await _persist(list);
        return null;
      }
      emit(state.copyWith(sending: false, error: e.message));
    }
    return null;
  }

  final List<String> _pending = [];

  // "Not now" on the notification card holds until the app is opened again.
  bool _notifyAnswered = false;

  Future<bool> _alertsBlocked() async {
    final n = NotificationService.instance;
    return !await n.notificationsAllowed() || !await n.canScheduleExact();
  }

  /// The notification card was answered. Reminders set before permission was
  /// given are scheduled again now that they can be shown.
  Future<void> notificationsHandled({required bool allowed}) async {
    _notifyAnswered = true;
    emit(state.copyWith(askNotifications: false));
    if (allowed) {
      await NotificationService.instance.refreshExactMode();
      await _syncReminders();
    }
  }

  /// Sends messages written while offline (called when the app comes back).
  Future<void> retryPending() async {
    // Also what was kept on the phone: from before the app closed, or typed on a notification.
    for (final w in await PendingTalk.all()) {
      if (!_pending.contains(w)) _pending.add(w);
    }
    while (_pending.isNotEmpty && !state.sending) {
      final next = _pending.removeAt(0);
      await PendingTalk.drop(next);
      // Drop the "you're offline" placeholder and the duplicate user line.
      final msgs = [...state.messages];
      final i = msgs.lastIndexWhere((m) => m.fromUser && m.text == next);
      if (i >= 0) {
        msgs.removeAt(i);
        if (i < msgs.length && !msgs[i].fromUser && msgs[i].text.startsWith("You're offline")) msgs.removeAt(i);
      }
      emit(state.copyWith(messages: msgs));
      await send(next);
    }
  }

  /// Undo one thing Ally did (a task, reminder, memory, nudge…).
  Future<void> undoAction(int messageIndex, int actionIndex) async {
    final m = state.messages[messageIndex];
    final a = m.actions[actionIndex];
    if (a.activityId == null || a.undone) return;
    try {
      await _repo.undo(a.activityId!);
      if ((a.type == 'REMINDER_SET' || a.type == 'TASK_ADDED') && a.id != null) {
        await NotificationService.instance.cancelReminder(a.id!);
      }
      if (a.type == 'MODE_SET') await _applyMode();
      // Undoing a removal or a rename puts the alarms back the way they were.
      if (a.type == 'PREFERENCE_SET') AgendaSync.now();
      if (a.type == 'ITEM_REMOVED' || a.type == 'ITEM_UPDATED') {
        if (a.kind == 'TASK') await _syncReminders();
        if (a.kind == 'HABIT') await NotificationService.instance.syncHabitReminders(await _repo.habits());
      }
      final actions = [...m.actions]..[actionIndex] = a.markUndone();
      final msgs = [...state.messages]..[messageIndex] = m.copyWith(actions: actions);
      emit(state.copyWith(messages: msgs));
      await _persist(msgs);
    } on ApiException catch (e) {
      emit(state.copyWith(error: e.message));
    }
  }

  /// "Undo all" on the Saved-N-things card.
  Future<void> undoAll(int messageIndex) async {
    final count = state.messages[messageIndex].actions.length;
    for (var i = 0; i < count; i++) {
      final a = state.messages[messageIndex].actions[i];
      if (a.isCreation && !a.undone) await undoAction(messageIndex, i);
    }
  }

  /// "Edit" on the card: fix the title of one saved thing.
  Future<void> rename(int messageIndex, int actionIndex, String title) async {
    final t = title.trim();
    final m = state.messages[messageIndex];
    final a = m.actions[actionIndex];
    if (t.isEmpty || a.id == null || a.itemType == null || t == a.text) return;
    try {
      await _repo.renameCaptured(a.itemType!, a.id!, t);
      final actions = [...m.actions]..[actionIndex] = a.copyWith(text: t);
      final msgs = [...state.messages]..[messageIndex] = m.copyWith(actions: actions);
      emit(state.copyWith(messages: msgs));
      await _persist(msgs);
    } on ApiException catch (e) {
      emit(state.copyWith(error: e.message));
    }
  }

  /// Shows a new title on a saved thing after it was changed somewhere else
  /// (the edit sheet saved it already).
  Future<void> retitle(int messageIndex, int actionIndex, String title) async {
    final m = state.messages[messageIndex];
    final a = m.actions[actionIndex];
    if (title.trim().isEmpty || title == a.text) return;
    final actions = [...m.actions]..[actionIndex] = a.copyWith(text: title.trim());
    final msgs = [...state.messages]..[messageIndex] = m.copyWith(actions: actions);
    emit(state.copyWith(messages: msgs));
    await _persist(msgs);
  }

  /// "Move to later" on the too-much-today card.
  Future<void> moveToLater(int messageIndex) async {
    final m = state.messages[messageIndex];
    final c = m.capacity;
    if (c == null || c.moved) return;
    try {
      final undoId = await _repo.moveToLater(c.moveIds);
      final msgs = [...state.messages]
        ..[messageIndex] = m.copyWith(capacity: c.copyWith(moved: true, moveActivityId: undoId));
      emit(state.copyWith(messages: msgs));
      await _persist(msgs);
    } on ApiException catch (e) {
      emit(state.copyWith(error: e.message));
    }
  }

  Future<void> undoMove(int messageIndex) async {
    final m = state.messages[messageIndex];
    final c = m.capacity;
    if (c?.moveActivityId == null || c!.undone) return;
    try {
      await _repo.undo(c.moveActivityId!);
      final msgs = [...state.messages]..[messageIndex] = m.copyWith(capacity: c.copyWith(undone: true));
      emit(state.copyWith(messages: msgs));
      await _persist(msgs);
    } on ApiException catch (e) {
      emit(state.copyWith(error: e.message));
    }
  }

  /// Ally offered a habit; it is only added on this tap.
  Future<void> acceptSuggestion(int messageIndex, String title) async {
    final m = state.messages[messageIndex];
    final msgs = [...state.messages]
      ..[messageIndex] = m.copyWith(suggestions: m.suggestions.where((s) => s != title).toList());
    emit(state.copyWith(messages: msgs));
    await send('Yes, add the habit: $title');
  }

  void saveHandled() => emit(state.copyWith());

  /// A card changed what it holds (a goal plan was kept or undone): save the
  /// history so it still shows that after the app is reopened.
  Future<void> saveHistory() => _persist(state.messages);

  Future<void> clear() async {
    emit(const ChatState());
    await _persist(const []);
  }
}
