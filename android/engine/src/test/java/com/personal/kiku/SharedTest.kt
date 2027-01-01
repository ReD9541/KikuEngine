package com.personal.kiku

import com.personal.kiku.Shared.Mark
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SharedTest {
    private val mine = mapOf("home" to Mark(0, 100), "crossfade" to Mark(6, 0), "level" to Mark(true, 100))
    private fun newer(vararg theirs: Pair<String, List<Any?>>, ties: Boolean = false) = Shared.newer(mine, mapOf(*theirs), 1000, ties)

    @Test fun volumeStaysWithinRange() { assertEquals(0, Shared.volume(-5)); assertEquals(100, Shared.volume(1e300)); assertEquals(47, Shared.volume(46.6)) }
    @Test fun volumeIgnoresJunk() { assertNull(Shared.volume(null)); assertNull(Shared.volume("50")); assertNull(Shared.volume(true)); assertNull(Shared.volume(Double.NaN)) }
    @Test fun lastChangeWins() {
        assertEquals(mapOf("home" to Mark(160, 200)), newer("home" to listOf(160, 200L), "level" to listOf(false, 50)))
        assertEquals(emptyMap<String, Mark>(), newer("home" to listOf(160, 100)))
    }
    @Test fun qualitiesOfOlderVersionsCountToo() = listOf(192, 128).forEach { assertEquals(mapOf("home" to Mark(it, 200)), newer("home" to listOf(it, 200))) }
    @Test fun theDeviceYouControlWinsATie() {
        assertEquals(emptyMap<String, Mark>(), newer("crossfade" to listOf(2, 0)))
        assertEquals(mapOf("crossfade" to Mark(2, 0)), newer("crossfade" to listOf(2, 0), "level" to listOf(true, 100), ties = true))
    }
    @Test fun settingsIgnoreJunk() {
        assertEquals(emptyMap<String, Mark>(), newer("home" to listOf(123, 200), "level" to listOf(1, 200), "crossfade" to listOf("6", 200), "away" to listOf(96, 200)))
        assertEquals(emptyMap<String, Mark>(), newer("home" to listOf(160), "level" to emptyList(), "crossfade" to listOf(4, Long.MAX_VALUE)))
        assertEquals(emptyMap<String, Mark>(), newer("home" to listOf(160, -1), "level" to listOf(false, "200")))
        assertEquals(mapOf("crossfade" to Mark(12, 200)), newer("crossfade" to listOf(99, 200)))
    }
}
