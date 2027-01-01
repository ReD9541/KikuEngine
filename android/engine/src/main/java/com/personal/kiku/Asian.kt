package com.personal.kiku

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.*
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * "Exclude Asian songs": keeps songs sung in Japanese, Korean, Chinese, Hindi and other Asian languages out of every list.
 * The language comes from each song's lyrics on the server, read once and remembered. Songs without lyrics go by their artist, title and genre.
 * It goes by the language and not by who sings, so an English song by a Japanese band stays.
 */
object Asian {
    class Song(val id: String, val name: String, val album: String, val albumId: String?, val artist: String, val people: List<String>, val genres: List<String>, val words: Boolean)
    /** [heard] is 0 for a song in another language, 1 for an Asian one, 2 when the lyrics don't tell. [out] is hidden, [known] was looked at. */
    private class Saved(val user: String = "", val day: String = "", val ready: Boolean = false, val heard: Map<String, Int> = emptyMap(), val out: Set<String> = emptySet(), val known: Set<String> = emptySet())
    @Volatile private var saved = Saved()
    var on by mutableStateOf(false); private set
    @Volatile private var active = false
    /** The "Explicit songs" switch. The marked song ids come from `tools/explicit.py`. */
    var explicit by mutableStateOf(true); private set
    /** The artist line for the lock screen, which takes only text: a boxed E in front, as in the lists. */
    fun credit(i: Item) = if (i.id in marked) "\uD83C\uDD34 ${i.artist}" else i.artist
    var marked: Set<String> = emptySet(); private set
    @Volatile private var blocked: Set<String> = emptySet()
    /** How far the first look through the lyrics is, in percent. */
    var progress by mutableStateOf<Int?>(null); private set
    /** Goes up when lists should be loaded again. */
    var changes by mutableIntStateOf(0); private set
    private lateinit var file: File; private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main); private var job: Job? = null

    fun init(c: android.content.Context) { marked = runCatching { c.assets.open("explicit.txt").bufferedReader().readLines().toHashSet() }.getOrDefault(emptySet()); load() }
    /** Reads the switches and what was found before, from the storage in use now. */
    internal fun load() { stop(); file = File(Store.folder, "asian.json"); saved = Saved(); on = Store.get("noAsian") == "1"; if (on) read(); active = on
        explicit = Store.get("noExplicit") != "1"; blocked = if (explicit) emptySet() else marked }
    internal fun stop() { job?.cancel(); job = null; progress = null }
    private fun read() {
        val s = runCatching { val o = JSONObject(file.readText()); Saved(o.getString("user"), o.getString("day"), o.getBoolean("ready"), o.getJSONObject("heard").let { h -> h.keys().asSequence().associateWith(h::getInt) }, o.getJSONArray("out").strings().toHashSet(), o.getJSONArray("known").strings().toHashSet()) }.getOrDefault(Saved())
        saved = if (s.user == Store.userId) s else Saved(Store.userId)
    }
    private suspend fun write() { val s = saved; withContext(Dispatchers.IO) { val t = File(file.path + ".tmp"); t.writeText(JSONObject().put("user", s.user).put("day", s.day).put("ready", s.ready).put("heard", JSONObject(s.heard)).put("out", JSONArray(s.out)).put("known", JSONArray(s.known)).toString()); t.renameTo(file) } }
    /** Changes when mixes made before should be made again. */
    val stamp get() = (if (active) (if (saved.ready) "a" else "b") else "") + (if (explicit) "" else "e")
    fun allow(to: Boolean) { explicit = to; Store.put("noExplicit", if (to) "0" else "1"); blocked = if (to) emptySet() else marked; changed() }

    fun set(to: Boolean) { on = to; Store.put("noAsian", if (to) "1" else "0"); job?.cancel(); job = null; progress = null; if (to) read(); active = to; changed(); run() }
    private fun changed() { Playback.sweep(); changes++ }
    /** Looks through the library once a day. Only songs that weren't heard before have their lyrics read. */
    fun run() {
        if (on && saved.user != Store.userId) read()
        val day = java.time.LocalDate.now().toString(); if (!on || Store.token == null || job != null || saved.day == day) return
        job = scope.launch { try { look(day) } catch (e: CancellationException) { throw e } catch (_: Exception) {}; job = null; progress = null }
    }
    private suspend fun look(day: String) {
        val songs = Api.everySong(); val lists = Api.items("Playlist", limit = 300, every = true).map { it.id to Api.playlistSongs(it.id, true).map { s -> s.id } }
        val heard = HashMap(saved.heard); var ready = saved.ready
        suspend fun sort(day: String = "") { val h = HashMap(heard); val (out, known) = withContext(Dispatchers.Default) { sort(songs, lists, h) }; saved = Saved(Store.userId, day, ready, h, out, known); write() }
        sort(); changed()
        val todo = songs.filter { it.words && it.id !in heard }; if (todo.size > 30) progress = 0
        todo.chunked(8).forEachIndexed { n, some ->
            heard += coroutineScope { some.map { async(Dispatchers.Default) { it.id to judge(Api.words(it.id)) } }.awaitAll() }
            if (progress != null) progress = minOf(99, (n + 1) * 800 / todo.size); if (n % 50 == 49) sort()
        }
        ready = true; sort(day); changed()
    }

    /** Whether a list may show this. */
    fun shows(i: Item): Boolean { if (i.id in blocked) return false
        if (!active || i.type == "Liked" || i.type == "Saved") return true; val s = saved; val id = if (i.type == "Mix") i.id.drop(4) else i.id
        return when { id in s.out -> false; id in s.known -> true; i.type == "MusicGenre" || i.type == "Genre" -> !genre(listOf(i.name))
            else -> !script(i.name) && !script(i.album) && !((i.type == "Audio" || i.type == "MusicAlbum") && script(i.main)) } }
    fun keep(l: List<Item>) = if (active || blocked.isNotEmpty()) l.filter(::shows) else l

    private fun letter(c: Int) = c != 0x30FB && c != 0x30FC && (c in 0x0900..0x0DFF || c in 0x0E00..0x109F || c in 0x1100..0x11FF || c in 0x1780..0x17FF || c in 0x3040..0x30FF || c in 0x3130..0x318F || c in 0x3400..0x9FFF || c in 0xA000..0xA4CF || c in 0xAC00..0xD7AF || c in 0xF900..0xFAFF || c in 0xFF66..0xFF9F)
    fun script(s: String) = s.any { letter(it.code) }
    private val kinds = listOf("pop", "rock", "rap", "indie", "r&b", "metal", "punk", "hip hop"); private val named = listOf("japan", "anime", "city pop", "shibuya kei", "shimokita", "kayo", "enka", "vocaloid", "utaite", "visual kei", "korea", "mandopop", "cantopop", "chinese", "bollywood", "hindi", "indian classical", "nepali", "asian")
    fun genre(g: List<String>) = g.any { r -> val t = r.lowercase().replace('-', ' '); named.any(t::startsWith) || kinds.any { k -> listOf("j ", "k ", "c ", "j", "k").any { t == it + k } } }

    private val english = "the you and i to me my it in of is that on we your im all for be no with dont but what this so just when know like are its was not do can if they have get out up now she he her his at as from one will never got were there youre a oh yeah love".split(' ').toHashSet()
    private val syllables = Regex("(?:(?:ky|gy|sh|ch|ts|ny|hy|by|py|my|ry|[kstnhmyrwgzdbpjf])?k?[aiueoāīūēō]+n?)+")
    /** The language of a song's words. */
    fun judge(text: String): Int {
        var asian = 0; var latin = 0; val words = ArrayList<String>(); val w = StringBuilder()
        for (c in text.lowercase()) { val u = c.code; if (letter(u)) asian++ else if (u in 97..122 || u in 0xC0..0x24F) { latin++; w.append(c); continue } else if (c == '\'' || c == '’') continue
            if (w.isNotEmpty()) { words += w.toString(); w.clear() } }
        if (w.isNotEmpty()) words += w.toString()
        if (asian + latin < 40) return 2; if (asian > 0.04 * (asian + latin)) return 1
        val known = words.count { it in english }.toDouble() / maxOf(1, words.size); if (known >= 0.2) return 0
        // Japanese written with Latin letters is nearly all open syllables: "kimi no na wa".
        return if (known < 0.12 && words.count(syllables::matches) > 0.85 * words.size) 1 else 2
    }
    /** What to hide: songs, albums and artists with nothing else to show, and playlists that are nearly all Asian. */
    fun sort(songs: List<Song>, lists: List<Pair<String, List<String>>>, heard: Map<String, Int>): Pair<Set<String>, Set<String>> {
        // Too little to go on in the words themselves, so the artist's other songs decide, and without those the tags.
        val guess = songs.groupBy { it.artist }.mapValues { (a, l) -> val v = l.mapNotNull { heard[it.id] }.filter { it < 2 }
            if (v.isNotEmpty()) (v.sum() * 2 >= v.size) to true else (script(a) || l.count { script(it.name + it.album) } >= 0.3 * l.size || l.count { genre(it.genres) } >= 0.4 * l.size) to false }
        val out = HashSet<String>(); val known = HashSet<String>(); val shown = HashSet<String>(); val up = HashSet<String>()
        for (s in songs) { val h = heard[s.id] ?: 2; val (g, sure) = guess.getValue(s.artist); val over = listOfNotNull(s.albumId) + s.people
            val hide = script(s.name) || script(s.album) || h == 1 || (h == 2 && (g || (!sure && genre(s.genres))))
            known += s.id; up += over; if (hide) out += s.id else shown += over }
        val gone = HashSet(out); out += up - shown; known += up
        for ((id, l) in lists) { known += id; val c = l.count { it in gone }; if (c > 0 && c * 10 >= l.size * 8) out += id }
        return out to known
    }
}
