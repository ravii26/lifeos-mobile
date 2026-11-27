package com.example.lifeos_mobile.reels

/**
 * The pause before Reels and Shorts: when to show it, what it says, and the
 * minutes counted. Pure, so it is tested without a phone.
 */
object PauseRules {
    /**
     * The view ids that mean short videos are on screen, per app. These come
     * from the apps themselves and can change when they update; if one does,
     * the pause stops appearing (it never blocks the rest of the app).
     */
    val shortViews: Map<String, List<String>> = mapOf(
        "com.instagram.android" to listOf("clips_viewer_view_pager", "clips_viewer_video_layout", "clips_video_container"),
        "com.google.android.youtube" to listOf("reel_recycler", "reel_watch_fragment_root", "reel_player_page_container"),
    )

    /** "Open" lets them stay this long before the pause may come back. */
    const val OPEN_MILLIS = 30 * 60_000L
    const val TEN_MILLIS = 10 * 60_000L

    fun shouldShow(enabled: Boolean, inShorts: Boolean, now: Long, allowedUntil: Long, showing: Boolean): Boolean =
        enabled && inShorts && !showing && now >= allowedUntil

    data class Watched(val day: String, val millis: Long, val lastSeen: Long)

    /** Adds the time since the last look, when it was short; a new day starts at nothing. */
    fun watched(before: Watched, day: String, now: Long): Watched {
        val kept = if (before.day == day) before else Watched(day, 0, 0)
        val gap = now - kept.lastSeen
        val add = if (kept.lastSeen > 0 && gap in 1..5_000) gap else 0
        return Watched(day, kept.millis + add, now)
    }

    fun title(minutes: Long): String = if (minutes > 0) "Reels today: $minutes min" else "Before you scroll"

    /** [lightsOut] is "23:00", or empty when not known. */
    fun body(lightsOut: String): String = if (lightsOut.isBlank()) "Open is always one tap." else "Lights out at $lightsOut. Open is always one tap."
}
