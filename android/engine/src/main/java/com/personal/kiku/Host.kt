package com.personal.kiku

/** The app this engine runs in: Kiku on a phone, for example. Set before anything else starts. */
object Host {
    var version = ""; var icon = 0; lateinit var screen: Class<*>
    /** Addresses to try before any have been saved, home first. */
    var servers = listOf<String>()
    /** How many dB songs are raised after evening out, for a player that is listened to from across the room. */
    var lift = 0f
}
