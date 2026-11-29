import '../life/private_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/offline_store.dart';
import '../notifications/notification_service.dart';

/// Everything this phone keeps for one account: offline copies of reads and
/// queued actions, the chat history, first-run and focus markers, nudge
/// times, and every scheduled notification. One person's data must never
/// show up in another person's account on the same phone.
class LocalData {
  static const _ownerKey = 'local_data_owner';

  // Per-account keys outside the offline cache. Device preferences (voice
  // language, appearance) are not here on purpose.
  static const _accountKeys = [
    'chat_history_v1',
    'ally_setup_v1', // SetupStore.key: what setup told Ally
    'ally_moment_switches_v1', // SetupStore.switchesKey: switches changed in You
    'ally_moment_backoff_v1', // MomentBackoff.key: which messages were answered
    'ally_bedtime_target_v1', // DayLearning.targetKey: where bedtime is moving to
    'ally_app_lock_v1', // AppLock.key: a new person on this phone starts unlocked
    'ally_quiet_times_v1', // QuietTimes.key: times messages wait
    'ally_wake_target_v1', // DayLearning.wakeTargetKey: wake moving with bedtime
    'ally_wake_check_v1', // WakeCheckStore.askedKey: the early-morning question, asked once
    'ally_wake_before_v1', // WakeCheckStore.beforeKey: wake time before a routine change
    'ally_morning_put_away_v1', // morning_card.dart: "Not today" on the morning card
    'ally_notifications_off_told_v1', // quiet_notes.dart: notifications off, said once
    'ally_tz_sent_v1', // TimezoneSync.sentKey: the time zone last sent
    'ally_pending_talk_v1', // PendingTalk.key: words told offline, not sent yet
    'ally_morning_moved_v1', // the day this morning's plans moved to the evening
    'ally_moment_tuning_v1', // MomentTuning.key: versions of messages kept
    'first_run_draft_v2', // the words typed in setup, if left midway
    'ally_first_run_seen',
    'active_focus_session_id',
    'active_focus_started_at',
    'active_focus_label',
    'guide_nightly_time',
    'guide_morning_time',
    'ally_paused',
    'cached_user_v1', // AuthRepository.cachedUserKey: lets launch skip the server wait
  ];

  /// Removes all of it. Used on sign-out.
  static Future<void> wipe() async {
    await OfflineStore().clear();
    final prefs = await SharedPreferences.getInstance();
    for (final k in _accountKeys) {
      await prefs.remove(k);
    }
    await prefs.remove(_ownerKey);
    await NotificationService.instance.cancelAll();
    // Private writing and recordings belong to the account that made them.
    await PrivateStore.wipe();
  }

  /// Called before an account opens. If the phone last held someone else's
  /// data (a sign-out that never finished, a request that wrote after it),
  /// it is wiped first, then the phone is marked as this account's.
  static Future<void> claimFor(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final owner = prefs.getString(_ownerKey);
    if (owner != userId) {
      await wipe();
      await prefs.setString(_ownerKey, userId);
    }
  }
}
