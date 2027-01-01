package com.personal.kiku

import kotlin.math.roundToInt

/** Volume and stream settings as devices send them to each other. On its own so it can be tested. */
object Shared {
    /** A setting and when it was last changed, in milliseconds. 0 means never. */
    data class Mark(val value: Any, val at: Long)
    /** 192 and 128 were choices in older versions, and may still be set. */
    private val RATES = listOf(0, 320, 256, 192, 160, 128, 96)
    /** 0 to 100, or null for anything that isn't a number. */
    fun volume(v: Any?) = (v as? Number)?.toDouble()?.takeIf { it.isFinite() }?.coerceIn(0.0, 100.0)?.roundToInt()
    private fun clean(name: String, v: Any?): Any? = when (name) {
        "home" -> (v as? Number)?.toInt()?.takeIf { it in RATES }
        "crossfade" -> (v as? Number)?.toInt()?.coerceIn(0, 12)
        else -> v as? Boolean
    }
    /** What to take over from another device: whatever was changed later there. With [ties], also what differs without one being later.
     *  [theirs] holds a value and its time per setting. Times over a day ahead are junk. */
    fun newer(mine: Map<String, Mark>, theirs: Map<String, List<Any?>>, now: Long, ties: Boolean): Map<String, Mark> = buildMap {
        for ((name, m) in mine) {
            val t = theirs[name] ?: continue; val v = clean(name, t.getOrNull(0)) ?: continue; val at = (t.getOrNull(1) as? Number)?.toLong() ?: continue
            if (at in 0..now + 86_400_000 && (at > m.at || ties && at == m.at && v != m.value)) put(name, Mark(v, at))
        }
    }
}
