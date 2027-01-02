package com.personal.kiku

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * The mixes on Home. Each is one artist you play a lot plus the artists you play that fit best, and holds songs by those artists only.
 * Who fits comes from the genres of what you play and from who shares your playlists. It is worked out once a day; the songs change daily too.
 */
object Mixes {
    data class Friend(val id: String, val name: String)
    private data class Saved(val key: String = "", val list: List<Item> = emptyList(), val with: Map<String, List<Friend>> = emptyMap())
    private var saved by mutableStateOf(load())
    private fun load() = runCatching { read(JSONObject(Store.get("mixes")!!)) }.getOrDefault(Saved())
    /** Someone else's storage is in place. */
    internal fun reset() { made.clear(); saved = load() }
    private val one = Mutex(); private val made = java.util.concurrent.ConcurrentHashMap<String, List<Item>>()

    private val owner get() = "2|${Store.userId}|"
    private val day get() = java.time.LocalDate.now().let { "${it.year}-${it.monthValue}-${it.dayOfMonth}" }
    val today get() = java.time.LocalDate.now().toEpochDay().toInt()
    val list: List<Item> get() = saved.let { if (it.key.startsWith(owner)) Asian.keep(it.list) else emptyList() }
    /** The mix as it is today, for one you opened on an earlier day. */
    fun fresh(i: Item): Item { val s = saved; if (i.type != "Mix" || !i.id.startsWith("mix:") || !s.key.startsWith(owner)) return i; return s.list.find { it.id == i.id } ?: i.copy(artist = names(s.with[i.id.drop(4)].orEmpty())) }

    private fun read(o: JSONObject) = Saved(o.getString("key"), o.getJSONArray("list").objs().map(Item::saved), o.getJSONObject("with").let { w -> w.keys().asSequence().associateWith { k -> w.getJSONArray(k).objs().map { Friend(it.getString("id"), it.getString("name")) } } })
    private fun write(s: Saved) = JSONObject().put("key", s.key).put("list", JSONArray(s.list.map { it.json() })).put("with", JSONObject().apply { s.with.forEach { (k, f) -> put(k, JSONArray(f.map { JSONObject().put("id", it.id).put("name", it.name) })) } }).toString()
    private fun names(f: List<Friend>) = f.map { it.name }.let { n -> if (n.isEmpty()) "" else "With " + if (n.size == 1) n[0] else n.dropLast(1).joinToString(", ") + " and " + n.last() }

    suspend fun refresh() = one.withLock {
        val key = owner + day + Asian.stamp; if (saved.key == key) return@withLock
        val songs = Api.played()
        val lists = Api.items("Playlist", limit = 100).filter { it.count in 2..200 }.chunked(6).flatMap { six -> coroutineScope { six.map { async { Api.playlistSongs(it.id) } }.awaitAll() } }
        val (with, best) = withContext(Dispatchers.Default) { match(songs, lists, today) }
        // One at a time, because the server leaves some artists out when asked for several.
        val list = best.map { Api.item(it) }.map { a -> val s = songs.first { it.artistId == a.id }; Item("mix:${a.id}", "${a.name} mix", "Mix", names(with.getValue(a.id)), imageId = a.imageId ?: s.imageId, tag = if (a.imageId != null) a.tag else s.tag) }
        if (!key.startsWith(owner)) return@withLock
        Saved(key, list, with).let { made.clear(); saved = it; Store.put("mixes", write(it)) }
    }

    /** The artists that go with each artist, and the four to make mixes for on that day, taken in turn from the ones you play most. */
    fun match(songs: List<Item>, lists: List<List<Item>>, day: Int): Pair<Map<String, List<Friend>>, List<String>> {
        val by = songs.filter { it.artistId != null && !it.artist.startsWith("various", true) }.groupBy { it.artistId!! }
        val plays = by.mapValues { e -> e.value.sumOf { it.plays } }; val name = by.mapValues { it.value[0].main }
        val words = by.mapValues { e -> e.value.map { words(it.genres) }.filter { it.isNotEmpty() } }.filterValues { it.isNotEmpty() }
        // A genre that few artists share says more than one that many do.
        val common = words.values.flatMap { it.flatten().toSet() }.groupingBy { it }.eachCount()
        val look = words.mapValues { (_, w) -> w.flatten().groupingBy { it }.eachCount().mapValues { (t, n) -> n.toDouble() / w.size * ln(1 + by.size.toDouble() / common.getValue(t)) } }
        val size = look.mapValues { e -> sqrt(e.value.values.sumOf { it * it }) }
        // Being together in a short playlist says more than in a long one.
        val near = HashMap<String, HashMap<String, Double>>()
        for (l in lists) { val all = l.mapNotNullTo(HashSet()) { it.artistId }; val on = all.filter { it in by }; for (a in on) for (b in on) near.getOrPut(a) { HashMap() }.merge(b, 1.0 / all.size, Double::plus) }
        val out = look.mapNotNull { (a, x) ->
            val top = look.mapNotNull { (b, y) -> if (b == a || plays.getValue(b) < 3 || by.getValue(b).size < 2) return@mapNotNull null
                val same = x.entries.sumOf { it.value * (y[it.key] ?: 0.0) } / (size.getValue(a) * size.getValue(b)); if (same < 0.1) return@mapNotNull null
                val together = (near[a]?.get(b) ?: 0.0) / maxOf(1e-9, sqrt((near[a]?.get(a) ?: 0.0) * (near[b]?.get(b) ?: 0.0))); val n = words.getValue(b).size.toDouble()
                (same * n / (n + 2) + together) * (1 + 0.1 * ln(1.0 + plays.getValue(b))) to b
            }.sortedWith(compareByDescending<Pair<Double, String>> { it.first }.thenBy { it.second }).take(3)
            if (top.isEmpty()) null else a to top.map { Friend(it.second, name.getValue(it.second)) }
        }.toMap()
        return out to daily(by.keys.filter { it in out && by.getValue(it).size >= 5 }.sortedWith(compareByDescending<String> { plays.getValue(it) }.thenBy { it }).take(24), day, 4)
    }
    /** `n` of a ranked list for one day: spread from top to bottom, and moved one place on the next day. */
    fun <T> daily(l: List<T>, day: Int, n: Int): List<T> = if (l.size <= n) l else List(n) { l[(day + it * l.size / n) % l.size] }
    /** Genre tags come written in many ways, so "Hip-Hop", "Rap" and "Hip Hop" count as one. */
    fun words(g: List<String>): Set<String> = buildSet { for (r in g) { val t = r.lowercase().replace('-', ' ').replace('/', ' ').trim()
        when { t in listOf("", "b", "other", "unknown", "music", "asian music", "misc") -> {}
            // Jellyfin splits "R&B" into "R" and "B".
            t == "r" -> add("r&b"); t.endsWith(" r") -> { add("r&b"); add("$t&b") }
            else -> { if (t.startsWith("rap") || "hip hop" in t) add("hip hop"); add(t) } } } }

    /** Fifty songs or fewer: twenty by the artist and ten by each of the others, spread evenly. null when nothing is known about the artist. */
    suspend fun songs(artist: String): List<Item>? {
        try { refresh() } catch (e: java.io.IOException) { if (!saved.key.startsWith(owner)) throw e }
        val f = saved.with[artist] ?: return null; val d = day; val k = d + Asian.stamp + artist; made[k]?.let { return it }
        val had = HashSet<String>()
        return (listOf(artist) + f.map { it.id }).flatMapIndexed { n, id ->
            val l = pick(Api.items("Audio", "PlayCount,SortName", true, 500, artist = id).filter { it.id !in had }, d + artist, if (n == 0) 20 else 10); had += l.map { it.id }
            l.mapIndexed { i, s -> (i + 0.5) / l.size + n * 1e-6 to s }
        }.sortedBy { it.first }.map { it.second }.also { made[k] = it }
    }
    /** A different choice each day that leans to songs you play. Live and other versions of the same song count as one. */
    fun pick(l: List<Item>, seed: String, n: Int): List<Item> = l.filter { it.durationMs == 0L || it.durationMs >= 60_000 }.distinctBy { s -> s.name.lowercase().let { full -> full.split('(', '[')[0].trim().ifEmpty { full } } }
        .map { chance(seed + it.id).pow(1.0 / (1 + minOf(4, 32 - it.plays.countLeadingZeroBits()))) to it }.sortedWith(compareByDescending<Pair<Double, Item>> { it.first }.thenByDescending { it.second.id }).take(n).map { it.second }
    private fun chance(s: String): Double { var h = 2_166_136_261u; for (b in s.toByteArray()) h = (h xor b.toUByte().toUInt()) * 16_777_619u; h = h xor (h shr 16); h *= 0x85EBCA6Bu; h = h xor (h shr 13); h *= 0xC2B2AE35u; h = h xor (h shr 16); return (h.toDouble() + 0.5) / 4_294_967_296.0 }
}
