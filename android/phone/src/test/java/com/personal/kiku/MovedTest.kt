package com.personal.kiku

import org.junit.Assert.assertEquals
import org.junit.Test

class MovedTest {
    @Test fun saysWhatChanged() {
        assertEquals(null, moved(emptyList(), emptyList()))
        assertEquals("Added to Road trip", moved(listOf("Road trip"), emptyList()))
        assertEquals("Added to 2 playlists", moved(listOf("A", "B"), emptyList()))
        assertEquals("Removed from A", moved(emptyList(), listOf("A")))
        assertEquals("Added to A, removed from B", moved(listOf("A"), listOf("B")))
    }
}
