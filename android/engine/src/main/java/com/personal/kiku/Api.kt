package com.personal.kiku

import android.net.Uri
import kotlinx.coroutines.delay
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Dispatcher
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

fun JSONArray?.objs(): List<JSONObject> = if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }
fun JSONArray?.strings(): List<String> = if (this == null) emptyList() else (0 until length()).map { getString(it) }
fun JSONObject.str(k: String): String? = if (isNull(k)) null else optString(k).takeIf { it.isNotBlank() }

/** A song, album, artist, playlist or genre. [entryId] is a song's place in a playlist. */
data class Item(
    val id: String, val name: String, val type: String, val artist: String = "", val artistId: String? = null,
    val album: String = "", val albumId: String? = null, val year: Int? = null, val durationMs: Long = 0,
    val track: Int = 0, val disc: Int = 1, val count: Int = 0, val liked: Boolean = false, val gain: Float? = null,
    val container: String = "", val imageId: String? = null, val entryId: String? = null, val genres: List<String> = emptyList(), val plays: Int = 0,
    /** Set only in the queue: a number of its own, and whether you added it by hand. */
    val uid: Long = 0, val manual: Boolean = false,
    /** Which version of its picture the server has, so a changed cover is fetched again and an unchanged one never is. */
    val tag: String? = null,
    /** The day it came out, as 2017-04-14. Only on the album's own page. */
    val date: String? = null,
    /** The first artist's own name. [artist] lists them all with commas, and some names have a comma of their own. */
    val lead: String? = null,
) {
    val main: String get() = lead ?: artist.substringBefore(", ")
    /** "14 Apr 2017", or only the year when the server doesn't know the day: it says 1 January then. */
    val released: String? get() = date?.takeIf { !it.endsWith("-01-01") }?.let { runCatching { java.time.LocalDate.parse(it).format(java.time.format.DateTimeFormatter.ofPattern("d MMM yyyy")) }.getOrNull() } ?: year?.toString()
    fun json(): JSONObject = JSONObject().put("id", id).put("name", name).put("type", type).put("artist", artist)
        .put("artistId", artistId).put("album", album).put("albumId", albumId).put("year", year).put("ms", durationMs)
        .put("track", track).put("disc", disc).put("count", count).put("liked", liked).put("gain", gain?.toDouble())
        .put("container", container).put("imageId", imageId).put("manual", manual).put("tag", tag).put("lead", lead)

    companion object {
        fun saved(o: JSONObject) = Item(o.getString("id"), o.getString("name"), o.getString("type"), o.optString("artist"),
            o.str("artistId"), o.optString("album"), o.str("albumId"), o.optInt("year").takeIf { it > 0 }, o.optLong("ms"),
            o.optInt("track"), o.optInt("disc", 1), o.optInt("count"), o.optBoolean("liked"),
            if (o.has("gain")) o.optDouble("gain").toFloat() else null, o.optString("container"), o.str("imageId"),
            manual = o.optBoolean("manual"), tag = o.str("tag"), lead = o.str("lead"))

        fun from(o: JSONObject): Item {
            val artists = o.optJSONArray("ArtistItems").objs().ifEmpty { o.optJSONArray("AlbumArtists").objs() }
            val own = o.optJSONObject("ImageTags")?.has("Primary") == true
            val albumId = o.str("AlbumId")
            val id = o.getString("Id")
            return Item(id, o.optString("Name"), o.optString("Type"),
                artists.joinToString(", ") { it.optString("Name") }.ifEmpty { o.str("AlbumArtist").orEmpty() },
                artists.firstOrNull()?.str("Id"), o.str("Album").orEmpty(), albumId,
                o.optInt("ProductionYear").takeIf { it > 0 }, o.optLong("RunTimeTicks") / 10_000, o.optInt("IndexNumber"),
                o.optInt("ParentIndexNumber", 1), o.optInt("ChildCount"),
                o.optJSONObject("UserData")?.optBoolean("IsFavorite") ?: false,
                if (o.isNull("NormalizationGain")) null else o.optDouble("NormalizationGain").toFloat(),
                o.str("Container").orEmpty(),
                if (o.has("AlbumPrimaryImageTag") && albumId != null) albumId else if (own) id else null, o.str("PlaylistItemId"), o.optJSONArray("Genres").strings(),
                o.optJSONObject("UserData")?.optInt("PlayCount") ?: 0,
                date = o.str("PremiereDate")?.take(10), lead = artists.firstOrNull()?.str("Name"),
                tag = (if (albumId != null) o.str("AlbumPrimaryImageTag") else null) ?: o.optJSONObject("ImageTags")?.str("Primary"))
        }
    }
}

data class LyricLine(val ms: Long?, val text: String)
class ApiError(val code: Int, msg: String) : Exception(msg)

/** The parts of Jellyfin's API that Kiku uses. The token travels in a header, never in a URL. */
object Api {
    /** A picture is whole when its last bytes are there. The server can send half of one it's still making. */
    fun whole(b: ByteArray): Boolean {
        fun at(i: Int) = b[i].toInt() and 255
        fun ends(vararg w: Int) = (b.size - w.size downTo maxOf(0, b.size - 2048)).any { i -> w.indices.all { at(i + it) == w[it] } }
        return when {
            b.size <= 100 -> false
            at(0) == 0xFF && at(1) == 0xD8 -> ends(0xFF, 0xD9)
            at(0) == 0x89 && at(1) == 0x50 -> ends(0x49, 0x45, 0x4E, 0x44)
            at(0) == 0x52 && at(1) == 0x49 -> b.size >= 8 + (0..3).sumOf { at(4 + it) shl (8 * it) }
            else -> true
        }
    }
    /** Asks for a picture again while only part of it comes. If the last two tries give the same bytes, they are taken as they are. */
    private val pictures = okhttp3.Interceptor { chain ->
        if (!chain.request().url.encodedPath.endsWith("/Images/Primary") || chain.request().method != "GET") return@Interceptor chain.proceed(chain.request())
        var last: ByteArray? = null
        for (n in 0..3) {
            if (n > 0) Thread.sleep(400L * n)
            val r = chain.proceed(chain.request()); if (r.code != 200) return@Interceptor r
            val type = r.body!!.contentType(); val b = try { r.body!!.bytes() } catch (e: IOException) { if (chain.call().isCanceled()) throw e; null }
            if (b != null && (whole(b) || n == 3 && b.isNotEmpty() && last?.contentEquals(b) == true)) return@Interceptor r.newBuilder().body(b.toResponseBody(type)).build()
            last = b
        }
        throw IOException("Only part of the picture came")
    }
    val http: OkHttpClient = OkHttpClient.Builder().addInterceptor(pictures).dispatcher(Dispatcher().apply { maxRequestsPerHost = 12 }).connectTimeout(5, TimeUnit.SECONDS).readTimeout(40, TimeUnit.SECONDS).build()
    private val probe = http.newBuilder().connectTimeout(2500, TimeUnit.MILLISECONDS).readTimeout(3, TimeUnit.SECONDS).build()
    /** For the connection other devices reach this phone through, which stays open. */
    val live: OkHttpClient = http.newBuilder().readTimeout(0, TimeUnit.SECONDS).build()
    private val JSON = "application/json".toMediaType()

    fun authHeader(): String {
        val token = Store.token?.let { ", Token=\"$it\"" }.orEmpty()
        val device = Store.deviceName.filter { it.code in 32..126 && it != '"' }
        return "MediaBrowser Client=\"${Host.client}\", Device=\"$device\", DeviceId=\"${Store.deviceId}\", Version=\"${Host.version}\"$token"
    }

    /** Sends a request and reads the answer. Leaving the page stops it. */
    private suspend fun OkHttpClient.ask(r: Request): Pair<Int, String> = suspendCancellableCoroutine { c ->
        val call = newCall(r); c.invokeOnCancellation { call.cancel() }
        call.enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) { if (c.isActive) c.resumeWithException(e) }
            override fun onResponse(call: Call, response: Response) { val got = runCatching { response.use { it.code to it.body?.string().orEmpty() } }; if (c.isActive) got.fold({ c.resume(it) }, { c.resumeWithException(it) }) }
        })
    }

    /** Uses the first saved address that answers: home first, then the away one. */
    suspend fun connect(): Boolean { val old = Store.base; looking = true; val ok = try { find() } finally { looking = false }; Store.settle(); if (old != Store.base) withContext(Dispatchers.Main) { Playback.refresh(); Connect.redial() }; return ok }
    @Volatile private var looking = false
    /** An answer came although the server was thought to be gone, so say it's back. */
    private fun back() { if (Store.online == null && Store.token != null && !looking) { looking = true; CoroutineScope(Dispatchers.Main).launch { connect() } } }
    private suspend fun find(): Boolean {
        val urls = Store.servers; val ok = arrayOfNulls<String>(urls.size); val any = CompletableDeferred<Unit>()
        coroutineScope {
            val jobs = urls.mapIndexed { n, u -> launch {
                ok[n] = runCatching { val (code, text) = probe.ask(Request.Builder().url("$u/System/Info/Public").build()); if (code == 200) JSONObject(text).optString("ServerName", "your server") else null }.getOrNull()
                if (ok[n] != null) any.complete(Unit)
            } }
            val all = launch { jobs.joinAll() }
            select { any.onAwait {}; all.onJoin {} }
            // Once one address answers, the ones listed before it get a moment more, not the full wait.
            withTimeoutOrNull(700) { for (n in urls.indices) { jobs[n].join(); if (ok[n] != null) break } }
            all.cancel(); jobs.forEach { it.cancel() }
        }
        val n = ok.indexOfFirst { it != null }
        if (n >= 0) Store.reach(urls[n])
        Store.online = if (n < 0) null else "Connected to ${ok[n]} " + if (n == 0) "at home" else "away from home"
        return n >= 0
    }

    /** The full address of [path], or an error like any other failed connection when no usable address is saved. */
    private fun url(path: String) = (Store.base + path).toHttpUrlOrNull() ?: throw IOException("no server address")
    fun request(url: String) = Request.Builder().url(url.toHttpUrlOrNull() ?: throw IOException("no server address")).header("Authorization", authHeader())

    private val moving = Mutex()
    private suspend fun call(method: String, path: String, body: Any? = null, auth: String? = null): String {
        if (currentCoroutineContext()[Pages.Only] != null) throw Pages.Missing()
        suspend fun once(): String {
            val rb = if (method == "GET") null else (body?.toString() ?: "").toRequestBody(JSON)
            val (code, text) = http.ask(Request.Builder().url(url(path)).header("Authorization", auth ?: authHeader()).method(method, rb).build())
            if (code !in 200..299) throw ApiError(code, if (code == 401) "Not signed in" else "The server answered $code")
            back(); return text
        }
        val was = Store.base
        return try { once() } catch (e: IOException) {
            // The phone may have just left home or come back, so look for the server again before giving up.
            if (method != "GET" || !moving.withLock { Store.base != was || (connect() && Store.base != was) }) throw e; once()
        }
    }

    private fun q(vararg p: Pair<String, Any?>) = p.filter { it.second != null }.joinToString("&") { "${it.first}=${Uri.encode(it.second.toString())}" }
    fun parse(text: String): List<Item> { val o = JSONObject(text); return if (o.has("Items")) o.optJSONArray("Items").objs().map(Item::from) else listOf(Item.from(o)) }
    /** Leaves out what is excluded in the settings, unless [every] says otherwise. */
    private suspend fun list(path: String, keep: Boolean = true, every: Boolean = false) = all(path, keep).let { if (every) it else Asian.keep(it) }
    private suspend fun all(path: String, keep: Boolean): List<Item> {
        if (currentCoroutineContext()[Pages.Only] != null) return Pages.read(path)
        val text = call("GET", path); val items = withContext(Dispatchers.Default) { parse(text) }
        if (keep) Pages.keep(path, text, items); return items
    }

    suspend fun login(name: String, password: String) =
        signedIn(JSONObject(call("POST", "/Users/AuthenticateByName", JSONObject().put("Username", name).put("Pw", password))))
    suspend fun quickStart(): Pair<String, String> = JSONObject(call("POST", "/QuickConnect/Initiate")).let { it.getString("Code") to it.getString("Secret") }
    suspend fun quickReady(secret: String) = JSONObject(call("GET", "/QuickConnect/Connect?" + q("secret" to secret))).optBoolean("Authenticated")
    suspend fun quickFinish(secret: String) = signedIn(JSONObject(call("POST", "/Users/AuthenticateWithQuickConnect", JSONObject().put("Secret", secret))))
    private fun signedIn(o: JSONObject) {
        val u = o.getJSONObject("User")
        Store.signIn(o.getString("AccessToken"), u.getString("Id"), u.getString("Name"))
    }
    suspend fun logout() { runCatching { call("POST", "/Sessions/Logout") } }

    suspend fun items(type: String, sort: String = "SortName", desc: Boolean = false, limit: Int = 50, start: Int = 0,
                      search: String? = null, filters: String? = null, parent: String? = null, artist: String? = null,
                      albumArtist: String? = null, genre: String? = null, every: Boolean = false): List<Item> = try { list("/Items?" + q(
        "userId" to Store.userId, "recursive" to true, "includeItemTypes" to type, "sortBy" to sort,
        "sortOrder" to if (desc) "Descending" else "Ascending", "limit" to limit, "startIndex" to start, "searchTerm" to search,
        "filters" to filters, "parentId" to parent, "artistIds" to artist, "albumArtistIds" to albumArtist, "genreIds" to genre,
        "fields" to listOfNotNull("ChildCount".takeIf { "Playlist" in type }, "Genres".takeIf { filters == "IsFavorite" }).joinToString(",").ifEmpty { null },
        "enableTotalRecordCount" to false, "enableImageTypes" to "Primary", "imageTypeLimit" to 1), keep = search == null && "Random" !in sort, every = every) } catch (e: Pages.Missing) {
        val l = (if (filters == null && genre == null && start == 0) Kept.answer(type, search, parent, artist, albumArtist, limit) else null) ?: throw e; if (every) l else Asian.keep(l) }

    suspend fun artists(search: String? = null, limit: Int = 100, start: Int = 0, liked: Boolean? = null, every: Boolean = false): List<Item> = if (search != null && currentCoroutineContext()[Pages.Only] != null) Kept.search(artists(null, ARTISTS, every = every), search, limit) else list("/Artists/AlbumArtists?" +
        q("userId" to Store.userId, "searchTerm" to search, "limit" to limit, "startIndex" to start, "sortBy" to "SortName", "isFavorite" to liked, "enableImageTypes" to "Primary", "imageTypeLimit" to 1), keep = search == null, every = every)
    /** Only the genres your songs carry: the server also lists ones with nothing to play. */
    suspend fun genres(): List<Item> {
        val l = list("/MusicGenres?" + q("userId" to Store.userId, "sortBy" to "SortName"))
        fun carried(songs: List<Item>): List<Item> { val used = Asian.keep(songs).flatMapTo(HashSet()) { s -> s.genres.map { it.lowercase() } }; return l.filter { it.name.lowercase() in used } }
        return try {
            // The kept copy first; if it is too old to know any of them, a new one.
            carried(Pages.keptOr { everything("Audio") }).ifEmpty { carried(everything("Audio")) }
        } catch (e: java.io.IOException) { l }
    }
    /** Everything of one kind, for the library kept on the phone. */
    suspend fun everything(type: String) = list("/Items?" + q("userId" to Store.userId, "recursive" to true, "includeItemTypes" to type, "sortBy" to "SortName", "limit" to 100_000, "fields" to "Genres", "enableTotalRecordCount" to false, "enableImageTypes" to "Primary", "imageTypeLimit" to 1), every = true)
    suspend fun item(id: String): Item = try { list("/Items/$id?" + q("userId" to Store.userId), every = true).first() } catch (e: Pages.Missing) { Kept.one(id) ?: throw e }
    /** All the server knows about something, in its own words, and a way to change it. */
    suspend fun whole(id: String) = JSONObject(call("GET", "/Items/$id?" + q("userId" to Store.userId)))
    suspend fun save(id: String, o: JSONObject) { call("POST", "/Items/$id", o) }
    /** A page from the internet. Nothing about you or your server goes along. */
    suspend fun outside(url: String): String { val (code, text) = http.ask(Request.Builder().url(url).header("User-Agent", "Kiku (personal music player)").build()); if (code != 200) throw IOException("answered $code"); return text }
    suspend fun albumTracks(id: String) = items("Audio", "ParentIndexNumber,IndexNumber,SortName", parent = id, limit = 500)
    suspend fun playlistTracks(id: String, every: Boolean = false) = list("/Playlists/$id/Items?" + q("userId" to Store.userId), every = every)
    suspend fun genreAlbums(id: String) = items("MusicAlbum", "DateCreated", true, genre = id, limit = 16)
    suspend fun byIds(ids: List<String>): List<Item> { if (ids.isEmpty()) return emptyList(); val got = ids.chunked(100).flatMap { list("/Items?" + q("userId" to Store.userId, "ids" to it.joinToString(",")), every = true) }.associateBy { it.id }; return ids.mapNotNull { got[it] } }
    suspend fun mix(id: String) = list("/Items/$id/InstantMix?" + q("userId" to Store.userId, "limit" to 60), keep = false)
    /** Songs by this artist and the ones that go with it. Jellyfin's own mix is only a shuffle of a genre, so it is kept for artists you never played. */
    suspend fun artistMix(id: String) = Mixes.songs(id) ?: mix(id)
    /** What you play most, with genres. */
    suspend fun played() = list("/Items?" + q("userId" to Store.userId, "recursive" to true, "includeItemTypes" to "Audio", "sortBy" to "PlayCount", "sortOrder" to "Descending", "limit" to 1000, "filters" to "IsPlayed", "fields" to "Genres", "enableTotalRecordCount" to false, "enableImageTypes" to "Primary", "imageTypeLimit" to 1), keep = false)
    suspend fun playlistSongs(id: String, every: Boolean = false) = list("/Playlists/$id/Items?" + q("userId" to Store.userId), keep = false, every = every)
    /** The whole library with what is needed to tell its language. */
    suspend fun everySong(): List<Asian.Song> = call("GET", "/Items?" + q("userId" to Store.userId, "recursive" to true, "includeItemTypes" to "Audio", "limit" to 100_000, "fields" to "Genres", "enableTotalRecordCount" to false, "enableImages" to false, "enableUserData" to false)).let { t -> withContext(Dispatchers.Default) {
        JSONObject(t).optJSONArray("Items").objs().map { o -> val i = Item.from(o); Asian.Song(i.id, i.name, i.album, i.albumId, i.main, listOf("ArtistItems", "AlbumArtists").flatMap { k -> o.optJSONArray(k).objs().map { it.getString("Id") } }, o.optJSONArray("Genres").strings(), o.optBoolean("HasLyrics")) } } }
    /** A song's words as plain text, or nothing when the server has none. */
    suspend fun words(id: String) = try { JSONObject(call("GET", "/Audio/$id/Lyrics")).optJSONArray("Lyrics").objs().joinToString("\n") { it.optString("Text") } } catch (e: ApiError) { "" }
    suspend fun similarArtists(id: String) = list("/Artists/$id/Similar?" + q("userId" to Store.userId, "limit" to 12))

    suspend fun tracksOf(i: Item, every: Boolean = false): List<Item> = when (i.type) {
        "Audio" -> listOf(i)
        "Playlist" -> playlistTracks(i.id, every)
        "Liked" -> items("Audio", "SortName", limit = 3000, filters = "IsFavorite", every = every)
        "Saved" -> Downloads.sorted()
        "Mix" -> when (i.id) { "surprise" -> items("Audio", "Random", limit = 100); "forgotten" -> Mixes.pick(items("Audio", "DatePlayed", filters = "IsPlayed", limit = 300), "${Mixes.today}forgotten", 60); else -> artistMix(i.id.removePrefix("mix:")) }
        "MusicArtist" -> items("Audio", "Album,ParentIndexNumber,IndexNumber", artist = i.id, limit = 500)
        "MusicGenre", "Genre" -> items("Audio", "Random", genre = i.id, limit = 200)
        else -> albumTracks(i.id)
    }

    suspend fun like(id: String, on: Boolean) { call(if (on) "POST" else "DELETE", "/UserFavoriteItems/$id?" + q("userId" to Store.userId)) }
    /** A song that is in the list twice goes in once: Jellyfin can't take out or move one copy. */
    suspend fun createPlaylist(name: String, ids: List<String>) = JSONObject(call("POST", "/Playlists", JSONObject().put("Name", name)
        .put("Ids", JSONArray(ids.distinct())).put("UserId", Store.userId).put("MediaType", "Audio").put("IsPublic", false))).getString("Id")
    suspend fun addToPlaylist(id: String, ids: List<String>) = ids.chunked(80).forEach { call("POST", "/Playlists/$id/Items?" + q("ids" to it.joinToString(","), "userId" to Store.userId)) }
    suspend fun renamePlaylist(id: String, name: String) { call("POST", "/Playlists/$id", JSONObject().put("Name", name)) }
    suspend fun removeFromPlaylist(id: String, entry: String) { call("DELETE", "/Playlists/$id/Items?" + q("entryIds" to entry)) }
    suspend fun movePlaylistItem(id: String, entry: String, to: Int) { call("POST", "/Playlists/$id/Items/$entry/Move/$to") }
    suspend fun deletePlaylist(id: String) { call("DELETE", "/Items/$id") }

    private val words = object : LinkedHashMap<String, List<LyricLine>>() { override fun removeEldestEntry(e: MutableMap.MutableEntry<String, List<LyricLine>>) = size > 40 }
    private fun lines(o: JSONObject?) = o?.optJSONArray("Lyrics").objs().map { LyricLine(if (it.isNull("Start")) null else it.optLong("Start") / 10_000, it.optString("Text")) }
    /** The words of a song. When the server's own copy has no timings, [first] gets that copy while a timed one is looked for. */
    suspend fun lyrics(i: Item, first: (List<LyricLine>) -> Unit = {}): List<LyricLine> {
        words[i.id]?.let { return it }
        // What the phone kept shows at once. The server is still asked, since its copy may have been corrected.
        suspend fun kept(k: String) = Pages.note(k + i.id)?.let { t -> runCatching { JSONArray(t).objs().map { LyricLine(if (it.has("ms")) it.getLong("ms") else null, it.optString("text")) } }.getOrNull() }
        suspend fun keep(k: String, l: List<LyricLine>) { if (l.isNotEmpty()) Pages.note(k + i.id, JSONArray(l.map { JSONObject().put("ms", it.ms).put("text", it.text) }).toString()) }
        val before = kept("words:"); val any = before ?: kept("plain:"); if (currentCoroutineContext()[Pages.Only] != null) return any ?: throw Pages.Missing(); if (before != null) first(before)
        val own = try { lines(JSONObject(call("GET", "/Audio/${i.id}/Lyrics"))) } catch (e: ApiError) { if (e.code == 404) emptyList() else return any ?: throw e } catch (e: IOException) { return any ?: throw e }
        // The server had words for this song before and has none now: they were deleted there, so they go here too, and no others are looked for.
        if (own.isNotEmpty()) Pages.note("own:" + i.id, "1") else if (Pages.note("own:" + i.id) != null) { Pages.note("words:" + i.id, ""); Pages.note("plain:" + i.id, ""); words[i.id] = own; return own }
        if (own.any { it.ms != null }) { words[i.id] = own; if (own != before) keep("words:", own); return own }
        if (before != null) { words[i.id] = before; return before }
        if (own.isNotEmpty()) { keep("plain:", own); first(own) }
        val timed = try { timed(i) ?: if (own.isEmpty()) null else { delay(3000); timed(i) } } catch (_: ApiError) { null } catch (_: IOException) { return own }
        if (timed != null) keep("words:", timed)
        return (timed ?: own).also { words[i.id] = it }
    }
    /** A timed copy from the server's lyrics search, which answers "none" when it is only busy. Only one for a recording of the same length, or the lines would drift. */
    private suspend fun timed(i: Item): List<LyricLine>? = JSONArray(call("GET", "/Audio/${i.id}/RemoteSearch/Lyrics")).objs().mapNotNull { r ->
        val o = r.optJSONObject("Lyrics"); val off = (o?.optJSONObject("Metadata")?.optLong("Length") ?: 0).let { if (it > 0 && i.durationMs > 0) kotlin.math.abs(it / 10_000 - i.durationMs) else 2_999 }
        lines(o).takeIf { l -> off < 3_000 && l.count { it.ms != null } > 1 }?.let { off to it }
    }.minByOrNull { it.first }?.second

    /** [auth] is who played it: they may have left by the time this is sent. */
    suspend fun report(what: String, id: String, ms: Long, more: JSONObject = JSONObject(), auth: String = authHeader()) = runCatching {
        call("POST", "/Sessions/Playing$what", more.put("ItemId", id).put("PositionTicks", ms * 10_000).put("CanSeek", true), auth) }.isSuccess

    // Playing across devices
    suspend fun sessions() = JSONArray(call("GET", "/Sessions?" + q("controllableByUserId" to Store.userId))).objs().filter { it.optBoolean("SupportsRemoteControl") && "Audio" in it.optJSONArray("PlayableMediaTypes").strings() }.map(Device::from).distinctBy { it.id }
    suspend fun controllable() { call("POST", "/Sessions/Capabilities/Full", JSONObject().put("PlayableMediaTypes", JSONArray(listOf("Audio"))).put("SupportedCommands", JSONArray((if (Store.shared) listOf("SendString", "SetRepeatMode", "SetShuffleQueue") else emptyList()) + if (Store.together) emptyList() else listOf(Device.ALONE))).put("SupportsMediaControl", true)) }
    suspend fun tell(session: String, text: String) { call("POST", "/Sessions/$session/Command", JSONObject().put("Name", "SendString").put("Arguments", JSONObject().put("String", text))) }
    suspend fun volume(session: String, to: Int) { call("POST", "/Sessions/$session/Command", JSONObject().put("Name", "SetVolume").put("Arguments", JSONObject().put("Volume", "$to"))) }
    suspend fun press(session: String, command: String, ms: Long? = null) { call("POST", "/Sessions/$session/Playing/$command?" + q("seekPositionTicks" to ms?.times(10_000))) }
    suspend fun start(session: String, ids: List<String>, how: String, at: Int = 0, ms: Long = 0) { call("POST", "/Sessions/$session/Playing?" + q("playCommand" to how, "itemIds" to ids.joinToString(","), "startIndex" to at, "startPositionTicks" to ms * 10_000)) }

    /** Covers come in three sizes, so the same one isn't fetched again for every place it's shown. */
    fun size(px: Int): Int { val s = if (px <= 240) 240 else if (px <= 480) 480 else 1000; return if (Net.metered && Store.saver) (if (s == 1000) 480 else 240) else s }
    fun image(id: String?, px: Int = 480, tag: String? = null) = id?.let { "${Store.base}/Items/$it/Images/Primary?maxWidth=$px&quality=90" + if (tag != null) "&tag=$tag" else "" }

    // Your library
    class Counts(val songs: Int, val albums: Int, val artists: Int)
    suspend fun counts() = JSONObject(call("GET", "/Items/Counts?" + q("userId" to Store.userId))).let { Counts(it.optInt("SongCount"), it.optInt("AlbumCount"), it.optInt("ArtistCount")) }
    /** Only the server's owner may ask it to look for new files. */
    suspend fun owner() = JSONObject(call("GET", "/Users/Me")).optJSONObject("Policy")?.optBoolean("IsAdministrator") == true
    suspend fun rescan() { call("POST", "/Library/Refresh") }
    fun original(id: String) = "${Store.base}/Audio/$id/stream?static=true"
    fun converted(id: String, kbps: Int) = "${Store.base}/Audio/$id/main.m3u8?" + q("mediaSourceId" to id, "deviceId" to Store.deviceId, "playSessionId" to java.util.UUID.randomUUID().toString(),
        "audioCodec" to "aac", "audioBitRate" to kbps * 1000, "maxAudioChannels" to 2, "segmentContainer" to "ts")
}
