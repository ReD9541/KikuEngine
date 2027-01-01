package com.personal.kiku

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** How one song fades into the next. On its own so it can be tested.
 *  Everything is in milliseconds. [left] is what remains of the song and [over] is how long the fade is. */
object Fade {
    /** Time to load the next song. Well ahead, since a big file over the network can take a while to start. */
    fun prepares(left: Long, over: Long) = left > SHORTEST && left < over + 20_000
    /** Whether the next song may start now. With less than a second left a fade is pointless, so it simply follows. */
    fun starts(left: Long, over: Long) = left in SHORTEST..over
    internal const val SHORTEST = 1000L
    /** How loud the new and the old song are, [t] from 0 to 1 through the fade. Curved, so the music doesn't dip in the middle. */
    fun rise(t: Float) = sin(t * PI / 2).toFloat()
    fun fall(t: Float) = cos(t * PI / 2).toFloat()
}
