package com.personal.kiku

/** The app this engine runs in: Kiku on a phone, for example. Set before anything else starts. */
object Host {
    /** The engine's own version, for the app to show. */
    const val ENGINE = com.personal.kiku.engine.BuildConfig.VERSION
    var version = ""; var icon = 0; lateinit var screen: Class<*>
    /** Addresses to try before any have been saved, home first. */
    var servers = listOf<String>()
    /** How many dB songs are raised after evening out, for a player that is listened to from across the room. */
    var lift = 0f
    /** The name the server lists this app under. Kiku's devices recognise each other by theirs. */
    var client = "Kiku"
    /** Whether the whole library is fetched once a day, for searching and opening pages without a connection. */
    var library = true
    /** Whether songs can be kept on this device. */
    var saves = true
    /** Whether this device joins the music of your other devices until someone sets it otherwise. */
    var joins = true
}
