package com.personal.kiku

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.IOException

/** Every song, album and artist in the library, kept on the phone. Search results and song, album and artist pages come from here at once, before the server has answered. */
object Kept {
    private val busy = Mutex()
    /** Once a day on Wi-Fi, whenever the app is opened or reaches the server. The note of the day lies next to the pages, so when the phone clears them it goes too. Pages the server already answered are kept by [Pages] as well. */
    suspend fun refresh() {
        val day = Store.userId + java.time.LocalDate.now(); if (!Host.library || Store.token == null || Store.online == null || Net.metered || Pages.note("kept") == day || !busy.tryLock()) return
        try { Api.everything("Audio"); Api.everything("MusicAlbum"); Api.artists(null, ARTISTS, every = true); Pages.note("kept", day) } finally { busy.unlock() }
    }
    private val marks = Regex("\\p{Mn}+")
    private fun plain(s: String) = java.text.Normalizer.normalize(s, java.text.Normalizer.Form.NFD).replace(marks, "").lowercase()
    /** Names that start with the words come first, then names that have them anywhere, then matches on the artist. */
    suspend fun search(l: List<Item>, find: String, limit: Int): List<Item> = withContext(Dispatchers.Default) { val f = plain(find)
        l.mapNotNull { i -> val n = plain(i.name); (if (n.startsWith(f)) 0 else if (f in n) 1 else if (i.type == "Audio" && f in plain(i.artist)) 2 else null)?.let { it to i } }.sortedWith(compareBy({ it.first }, { -it.second.plays })).take(limit).map { it.second } }
    /** What the library kept here says to a question, or null when it can't tell. */
    suspend fun answer(type: String, search: String?, parent: String?, artist: String?, albumArtist: String?, limit: Int): List<Item>? {
        if (type != "Audio" && type != "MusicAlbum") return if (search == null) null else emptyList()
        val all = Api.everything(type); if (search != null) return search(all, search, limit)
        return when { parent != null -> all.filter { it.albumId == parent }.sortedWith(compareBy({ it.disc }, { it.track }))
            artist != null -> all.filter { it.artistId == artist }.sortedByDescending { it.plays }
            albumArtist != null -> all.filter { it.artistId == albumArtist }.sortedByDescending { it.year ?: 0 }
            else -> null }?.take(limit)?.ifEmpty { null }
    }
    /** An artist's full name. Songs saved by versions before 2.8.1 only have all names in one line, and "Tyler, The Creator" can't be told from two artists. */
    suspend fun name(id: String) = runCatching { withContext(Pages.Only()) { Api.artists(null, ARTISTS, every = true) } }.getOrNull()?.firstOrNull { it.id == id }?.name
    suspend fun one(id: String) = Api.everything("MusicAlbum").firstOrNull { it.id == id } ?: Api.artists(null, ARTISTS, every = true).firstOrNull { it.id == id }
}

/** Who an artist is. The text comes from your server; when it has none, from the artist's own Wikipedia article, which is then saved on the server for every device. */
class About(val text: String) {
    /** Without what is left where the article had a pronunciation: "(; born 1998)" or "The song () turned". */
    val words get() = text.removeSuffix(MARK).replace(Regex("\\(\\s*[;,]\\s*"), "(").replace(Regex("\\s\\(\\s*\\)"), "")
    val source get() = if (text.endsWith(MARK)) "From Wikipedia, CC BY-SA" else null
    companion object { const val MARK = "\n\nSource: Wikipedia"
        suspend fun of(id: String): About? {
            val key = "about:$id"
            val old = saved(id); val text = old?.optString("text")?.ifEmpty { null }?.let(::About)
            // A text may have been changed on the server since. "Nothing known" is asked again only once a month, to go easy on Wikipedia.
            if (old != null && System.currentTimeMillis() - old.optLong("when") < (if (text == null) 30 else 1) * 86_400_000L) return text
            return try { fresh(id, key) } catch (e: CancellationException) { throw e } catch (e: Exception) { text ?: throw e }
        }
        private suspend fun saved(id: String) = Pages.note("about:$id")?.let { runCatching { JSONObject(it) }.getOrNull() }
        suspend fun kept(id: String) = saved(id)?.optString("text")?.ifEmpty { null }?.let(::About)
        private suspend fun fresh(id: String, key: String): About? {
            suspend fun keep(t: String): About? { Pages.note(key, JSONObject().put("text", t).put("when", System.currentTimeMillis()).toString()); return if (t.isEmpty()) null else About(t) }
            fun said(o: JSONObject) = o.str("Overview")?.trim()?.ifEmpty { null }
            val o = Api.whole(id); said(o)?.let { return keep(it) }
            val brainz = o.optJSONObject("ProviderIds")?.str("MusicBrainzArtist") ?: return keep("")
            val t = wikipedia(brainz) ?: return keep("")
            // Only the server's owner may change it. For anyone else the text stays on this phone.
            // Read again right before: Wikipedia takes a while, and saving the older copy would undo what was changed meanwhile.
            val now = Api.whole(id); said(now)?.let { return keep(it) }
            try { Api.save(id, now.put("Overview", t + MARK)) } catch (e: CancellationException) { throw e } catch (_: Exception) {}
            return keep(t + MARK)
        }
        /** The opening of the English article about exactly this artist. MusicBrainz's number for the artist leads to it, so it is never someone else with the same name. */
        private suspend fun wikipedia(brainz: String): String? {
            suspend fun get(host: String, vararg q: Pair<String, String>) = JSONObject(Api.outside("https://$host/w/api.php?format=json&" + q.joinToString("&") { "${it.first}=${android.net.Uri.encode(it.second)}" })).also { if (it.has("error")) throw IOException("busy") }
            fun first(o: JSONObject?, k: String) = o?.optJSONObject(k)?.let { m -> m.keys().asSequence().firstOrNull()?.let(m::optJSONObject) }
            if (!Regex("[0-9a-fA-F-]{36}").matches(brainz)) return null
            val q = first(get("www.wikidata.org", "action" to "query", "generator" to "search", "gsrsearch" to "haswbstatement:P434=$brainz", "gsrlimit" to "1").optJSONObject("query"), "pages")?.str("title") ?: return null
            val title = first(get("www.wikidata.org", "action" to "wbgetentities", "ids" to q, "props" to "sitelinks", "sitefilter" to "enwiki"), "entities")?.optJSONObject("sitelinks")?.optJSONObject("enwiki")?.str("title") ?: return null
            return first(get("en.wikipedia.org", "action" to "query", "prop" to "extracts", "exintro" to "1", "explaintext" to "1", "titles" to title).optJSONObject("query"), "pages")?.str("extract")?.trim()?.replace(Regex("\n+"), "\n\n")?.let { About(it).words }?.ifEmpty { null }
        } } }
