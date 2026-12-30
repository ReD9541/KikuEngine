package com.personal.kiku

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Run with: ./gradlew testDebugUnitTest */
class FadeTest {
    @Test fun notBeforeItsTime() = assertFalse(Fade.starts(6050, 6000))
    @Test fun onTime() = assertTrue(Fade.starts(6000, 6000))
    @Test fun lateStillFades() = assertTrue(Fade.starts(2500, 6000))
    @Test fun atTheVeryEndTheNextSongJustFollows() = assertFalse(Fade.starts(900, 6000))
    @Test fun loadsAheadButNotTooEarly() { assertTrue(Fade.prepares(25_000, 6000)); assertFalse(Fade.prepares(26_000, 6000)); assertFalse(Fade.prepares(900, 6000)) }
    @Test fun neverDipsOrJumps() {
        assertEquals(0f, Fade.rise(0f), 0.001f); assertEquals(1f, Fade.fall(0f), 0.001f); assertEquals(1f, Fade.rise(1f), 0.001f); assertEquals(0f, Fade.fall(1f), 0.001f)
        for (i in 0..100) { val t = i / 100f; assertEquals(1f, Fade.rise(t) * Fade.rise(t) + Fade.fall(t) * Fade.fall(t), 0.001f) }
    }
}
