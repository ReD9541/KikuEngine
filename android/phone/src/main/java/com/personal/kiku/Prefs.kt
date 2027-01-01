package com.personal.kiku

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/** The phone app's own settings: its look, the page it opens on and how lyrics show. Saved under the names they had when the engine kept them, so installed apps find theirs. Used after [Store.init]. */
object Prefs {
    private val p = Store.saved
    var lookId by mutableStateOf(p.getString("look", "kiku")!!); private set
    /** "auto", "day" or "night", for the themes that have both. */
    var tone by mutableStateOf(p.getString("tone", "auto")!!); private set
    var startTab by mutableStateOf(p.getString("startTab", "Home")!!); private set
    /** Show lyrics on the player, and stay awake for them. */
    var lyrics by mutableStateOf(p.getBoolean("lyrics", true)); private set
    var awake by mutableStateOf(p.getBoolean("awake", true)); private set
    init { if ("tone" !in p) { if (lookId == "kiku") { useLook("neutral"); useTone("night") } else if (lookId == "haruki") useTone("day") } } // The old black look became Neutral at night, and Haruki used to have only its day colours.

    fun useLook(id: String) { lookId = id; p.edit().putString("look", id).apply() }
    fun useTone(id: String) { tone = id; p.edit().putString("tone", id).apply() }
    fun useStartTab(t: String) { startTab = t; p.edit().putString("startTab", t).apply() }
    fun useLyrics(on: Boolean) { lyrics = on; p.edit().putBoolean("lyrics", on).apply() }
    fun useAwake(on: Boolean) { awake = on; p.edit().putBoolean("awake", on).apply() }
}
