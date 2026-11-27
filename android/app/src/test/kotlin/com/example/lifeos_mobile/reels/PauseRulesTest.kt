package com.example.lifeos_mobile.reels

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PauseRulesTest {
    @Test
    fun showsOnlyWhenOnInShortsAndNotAllowed() {
        assertTrue(PauseRules.shouldShow(enabled = true, inShorts = true, now = 100, allowedUntil = 0, showing = false))
        assertFalse(PauseRules.shouldShow(false, true, 100, 0, false))
        assertFalse(PauseRules.shouldShow(true, false, 100, 0, false))
        assertFalse(PauseRules.shouldShow(true, true, 100, 101, false))
        assertFalse(PauseRules.shouldShow(true, true, 100, 0, true))
    }

    @Test
    fun countsOnlyShortGapsAndStartsEachDayAtNothing() {
        var w = PauseRules.watched(PauseRules.Watched("", 0, 0), "2026-11-27", 1_000)
        assertEquals(0, w.millis)
        w = PauseRules.watched(w, "2026-11-27", 2_000)
        assertEquals(1_000, w.millis)
        // Left and came back an hour later: the hour is not counted.
        w = PauseRules.watched(w, "2026-11-27", 3_602_000)
        assertEquals(1_000, w.millis)
        assertEquals(0, PauseRules.watched(w, "2026-11-28", 3_603_000).millis)
    }

    @Test
    fun saysItPlainly() {
        assertEquals("Before you scroll", PauseRules.title(0))
        assertEquals("Reels today: 22 min", PauseRules.title(22))
        assertEquals("Lights out at 23:00. Open is always one tap.", PauseRules.body("23:00"))
        assertEquals("Open is always one tap.", PauseRules.body(""))
    }

    @Test
    fun watchesOnlyTheTwoApps() {
        assertEquals(setOf("com.instagram.android", "com.google.android.youtube"), PauseRules.shortViews.keys)
    }
}
