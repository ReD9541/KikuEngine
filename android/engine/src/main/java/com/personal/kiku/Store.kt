package com.personal.kiku

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.runInterruptible
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/** Sign-in and settings, kept in the app's private storage. */
object Store {
    private lateinit var p: SharedPreferences
    private lateinit var app: Context
    /** Where downloads and the like are kept: the app's own folder, or one per person (see [enter]). */
    internal lateinit var folder: File; private set
    lateinit var deviceId: String
    /** What this phone is called in the list of devices: your own name for it, or the one from its settings. */
    var deviceName by mutableStateOf("Android"); private set
    @Volatile var base = ""
    /** Which server Kiku is talking to, or null when none answers. */
    var online by mutableStateOf<String?>(null)
    var token by mutableStateOf<String?>(null); private set
    var userId = ""; private set
    var userName = ""; private set
    var servers = listOf<String>(); private set
    /** Settings that are plain on/off or a number, saved as they change. Quality is in kbps; 0 means the original file. */
    var level by mutableStateOf(true); private set
    var gapless by mutableStateOf(true); private set
    var wifiOnly by mutableStateOf(true); private set
    var crossfade by mutableIntStateOf(0); private set
    var homeKbps by mutableIntStateOf(0); private set
    var awayKbps by mutableIntStateOf(0); private set
    var lookId by mutableStateOf("contract"); private set
    /** "auto", "day" or "night", for the themes that have both. */
    var tone by mutableStateOf("auto"); private set
    /** Simple on/off settings: keep going with similar songs, use less mobile data, download what you like, show lyrics on the player, stay awake for them, let other devices play here, and leave no trace of what you play. */
    var endless by mutableStateOf(true); private set
    var saver by mutableStateOf(false); private set
    var likedOffline by mutableStateOf(false); private set
    var lyrics by mutableStateOf(true); private set
    var awake by mutableStateOf(true); private set
    var shared by mutableStateOf(true); private set
    /** Whether this device joins the music of your other devices, or always plays its own. */
    var together by mutableStateOf(true); private set
    var quiet by mutableStateOf(false); private set
    var startTab by mutableStateOf("Home"); private set
    /** Goes up when Kiku moves to another of the server's addresses. */
    var moves by mutableIntStateOf(0); private set
    /** What you opened or played last, newest first. */
    var recents by mutableStateOf(listOf<Item>()); private set

    fun init(c: Context) {
        app = c; alone()
        deviceId = p.getString("device", null) ?: UUID.randomUUID().toString().also { p.edit().putString("device", it).apply() }
        deviceName = p.getString("name", null) ?: android.provider.Settings.Global.getString(c.contentResolver, "device_name")?.takeIf { n -> n.any { it.code in 33..126 } } ?: android.os.Build.MODEL
        servers = (p.getString("servers", null)?.lines() ?: Host.servers).filter { it.toHttpUrlOrNull() != null }
        base = p.getString("base", null)?.takeIf { it in servers } ?: servers.firstOrNull().orEmpty()
        userId = p.getString("userId", "")!!; userName = p.getString("userName", "")!!
        token = p.getString("token", null)
        load()
    }
    private fun alone() { p = app.getSharedPreferences("kiku", Context.MODE_PRIVATE); folder = app.filesDir }
    /**
     * For an app that signs people in itself: puts one person's sign-in, settings, queue and downloads in place. The sign-in isn't saved here, so call this each time.
     * Called again for the same person, it only takes over the new sign-in and the music plays on. Call it after `init` of everything that is used.
     */
    fun enter(user: String, name: String, token: String?, base: String, servers: List<String>, device: String, deviceName: String) {
        val same = this.token != null && userId == user
        if (!same) leave()
        userId = user; userName = name; deviceId = device; this.deviceName = deviceName; this.servers = servers; this.base = base; this.token = token
        if (same) return Playback.refresh()
        val own = user.filter { it.isLetterOrDigit() } // The server chose it, and it becomes a file name.
        p = app.getSharedPreferences("kiku@$own", Context.MODE_PRIVATE); folder = File(app.filesDir, "people/$own").apply { mkdirs() }
        load(); Asian.load(); Downloads.load(); Mixes.reset(); Likes.reset(); Playback.restore(); Downloads.resume()
    }
    /** Someone is done: their music stops, and nothing of theirs goes on by itself. */
    fun leave() {
        if (token == null) return
        Downloads.stop(); Asian.stop(); Playback.leave(::alone); Connect.reset()
        token = null; userId = ""; userName = ""; online = null
        load(); Asian.load(); Downloads.load(); Mixes.reset(); Likes.reset()
    }
    private fun load() {
        level = p.getBoolean("level", true); gapless = p.getBoolean("gapless", true); wifiOnly = p.getBoolean("wifiOnly", true)
        crossfade = p.getInt("crossfade", 6); homeKbps = p.getInt("home", 0); awayKbps = p.getInt("away", 0)
        tone = p.getString("tone", "auto")!!; lookId = p.getString("look", "kiku")!!; if ("tone" !in p) { if (lookId == "kiku") { useLook("neutral"); useTone("night") } else if (lookId == "haruki") useTone("day") } // The old black look became Neutral at night, and Haruki used to have only its day colours.
        startTab = p.getString("startTab", "Home")!!
        endless = p.getBoolean("endless", true); saver = p.getBoolean("saver", false); likedOffline = p.getBoolean("likedOffline", false); lyrics = p.getBoolean("lyrics", true)
        awake = p.getBoolean("awake", true); shared = p.getBoolean("shared", true); together = p.getBoolean("together", Host.joins); quiet = p.getBoolean("quiet", false)
        recents = runCatching { JSONArray(p.getString("recents", "[]")).objs().map(Item::saved) }.getOrDefault(emptyList())
    }
    /** Saves the addresses, or says which one can't be right and leaves everything as it was. The one in use changes once a new one answers. */
    fun setServers(text: String): String? {
        val new = text.lines().map { it.trim().trimEnd('/') }.filter { it.isNotEmpty() }.map { if ("://" in it) it else "http://$it" }
        new.find { it.toHttpUrlOrNull() == null }?.let { return "“$it” isn't a web address. Check it for spaces or typing mistakes." }
        if (new.isEmpty()) return "Type at least one address."
        servers = new; p.edit().putString("servers", servers.joinToString("\n")).apply(); return null
    }
    /** Stops using an address that is no longer saved, even when none of the new ones answers. */
    fun settle() { if (base !in servers) base = servers.firstOrNull().orEmpty() }
    /** The address that answered last, tried first the next time Kiku opens. */
    fun reach(url: String) { if (base != url) { base = url; moves++; p.edit().putString("base", url).apply() } }
    fun signIn(t: String, id: String, name: String) {
        userId = id; userName = name; token = t
        p.edit().apply { marks.keys.forEach { remove("at.$it") } }.apply() // What was changed for another account isn't sent to this one's devices.
        p.edit().putString("token", t).putString("userId", id).putString("userName", name).apply()
    }
    fun signOut() { Likes.reset(); token = null; quiet = false; likedOffline = false; p.edit().remove("quiet").remove("likedOffline").apply(); recents = emptyList(); p.edit().remove("token").remove("queue").remove("recents").apply() }
    fun useGapless(on: Boolean) { gapless = on; p.edit().putBoolean("gapless", on).apply(); changed("gapless") }
    fun useWifiOnly(on: Boolean) { wifiOnly = on; p.edit().putBoolean("wifiOnly", on).apply() }
    fun useCrossfade(s: Int) { crossfade = s; p.edit().putInt("crossfade", s).apply(); changed("crossfade") }
    fun useHome(k: Int) { homeKbps = k; p.edit().putInt("home", k).apply(); changed("home") }
    fun useAway(k: Int) { awayKbps = k; p.edit().putInt("away", k).apply() }
    fun useTone(id: String) { tone = id; p.edit().putString("tone", id).apply() }
    fun useLook(id: String) { lookId = id; p.edit().putString("look", id).apply() }
    private fun flag(k: String, on: Boolean) = p.edit().putBoolean(k, on).apply()
    fun useEndless(on: Boolean) { endless = on; flag("endless", on); changed("endless") }
    fun useSaver(on: Boolean) { saver = on; flag("saver", on) }
    fun useLikedOffline(on: Boolean) { likedOffline = on; flag("likedOffline", on) }
    fun useLyrics(on: Boolean) { lyrics = on; flag("lyrics", on) }
    fun useAwake(on: Boolean) { awake = on; flag("awake", on) }
    fun useShared(on: Boolean) { shared = on; flag("shared", on) }
    fun useTogether(on: Boolean) { together = on; flag("together", on) }
    fun useQuiet(on: Boolean) { quiet = on; flag("quiet", on) }
    fun useStartTab(t: String) { startTab = t; put("startTab", t) }
    fun useName(n: String) { deviceName = n; put("name", n) }
    /** What to stream at, in kbps; 0 means the original file. */
    val rate get() = if (!Net.metered) homeKbps else if (saver) (if (awayKbps == 0) 96 else minOf(awayKbps, 96)) else awayKbps
    /** Gives recently opened things the picture the server has now: it can be added or changed after you opened them. */
    fun repaint(now: List<Item>) {
        val by = now.associateBy { it.id }
        val new = recents.map { r -> by[r.id]?.takeIf { it.imageId != null && (it.imageId != r.imageId || it.tag != r.tag) }?.let { r.copy(imageId = it.imageId, tag = it.tag) } ?: r }
        if (new != recents) { recents = new; p.edit().putString("recents", JSONArray(new.map { it.json() }).toString()).apply() }
    }
    fun forgetAll() { recents = emptyList(); p.edit().remove("recents").apply() }
    fun seen(i: Item) { if (quiet) return; recents = (listOf(i) + recents.filter { it.id != i.id }).take(60); p.edit().putString("recents", JSONArray(recents.map { it.json() }).toString()).apply() }
    fun forget(id: String) { recents = recents.filter { it.id != id }; p.edit().putString("recents", JSONArray(recents.map { it.json() }).toString()).apply() }
    fun useLevel(on: Boolean) { level = on; p.edit().putBoolean("level", on).apply(); changed("level") }
    private fun at(k: String) = p.getLong("at.$k", 0)
    /** Later than the change before it, even when that came from a device whose clock runs ahead. */
    private fun changed(k: String) { p.edit().putLong("at.$k", maxOf(System.currentTimeMillis(), at(k) + 1)).apply(); Connect.tellSettings() }
    /** The settings that are the same on all your devices. Mobile data quality and data saver aren't: what suits one device could cost money on another. */
    val marks get() = mapOf("home" to homeKbps, "crossfade" to crossfade, "gapless" to gapless, "level" to level, "endless" to endless).mapValues { (k, v) -> Shared.Mark(v, at(k)) }
    /** Takes over a setting that was changed on another device. */
    fun adopt(k: String, m: Shared.Mark) {
        val v = m.value; when (k) { "home" -> homeKbps = v as Int; "crossfade" -> crossfade = v as Int; "gapless" -> gapless = v as Boolean; "level" -> level = v as Boolean; "endless" -> endless = v as Boolean }
        p.edit().putLong("at.$k", m.at).apply { if (v is Int) putInt(k, v) else putBoolean(k, v as Boolean) }.apply()
    }
    fun get(k: String): String? = p.getString(k, null)
    fun put(k: String, v: String) = p.edit().putString(k, v).apply()
}

/** Whether the phone is on Wi-Fi or paid data. Watching it also moves Kiku between the home and away addresses. */
object Net {
    private lateinit var cm: android.net.ConnectivityManager
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var job: Job? = null
    val metered get() = cm.isActiveNetworkMetered
    fun init(c: Context) {
        cm = c.getSystemService(android.net.ConnectivityManager::class.java)
        cm.registerDefaultNetworkCallback(object : android.net.ConnectivityManager.NetworkCallback() {
            override fun onAvailable(n: android.net.Network) { job?.cancel(); job = scope.launch { delay(1500); if (Store.token != null) { val ok = Api.connect(); Playback.recheck(); if (ok) { Downloads.resume(); runCatching { Kept.refresh() } } } } }
        })
    }
}

/** Songs saved on the phone in original quality. Unfinished ones carry on the next time the app opens. */
object Downloads {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private lateinit var dir: File
    private lateinit var index: File
    val songs = mutableStateMapOf<String, Item>()
    val waiting = mutableStateMapOf<String, Item>()
    /** Playlists saved whole, with their song order, so they open without a connection. */
    val lists = mutableStateMapOf<String, Pair<Item, List<String>>>()
    var error by mutableStateOf<String?>(null)
    private var job: Job? = null; private var again: Job? = null

    fun init(c: Context) {
        load()
        // Covers that were saved half-finished by an older version: without them the server's copy is shown.
        val dir = dir
        Thread { dir.listFiles { f -> f.name.endsWith(".img") }?.forEach { runCatching { if (!Api.whole(it.readBytes())) it.delete() } } }.start()
    }
    /** Reads what is saved in the storage in use now. */
    internal fun load() {
        stop(); songs.clear(); waiting.clear(); lists.clear(); error = null; said = ""
        dir = File(Store.folder, "music").apply { mkdirs() }
        index = File(Store.folder, "downloads.json")
        runCatching {
            val o = JSONObject(index.readText())
            o.optJSONArray("done").objs().map(Item::saved).filter { file(it.id).exists() }.forEach { songs[it.id] = it }
            o.optJSONArray("waiting").objs().map(Item::saved).forEach { waiting[it.id] = it }
            o.optJSONArray("lists").objs().forEach { l -> Item.saved(l.getJSONObject("item")).let { lists[it.id] = it to l.optJSONArray("ids").strings() } }
        }
    }
    /** What is still on its way waits for the next time. */
    internal fun stop() { job?.cancel(); job = null; again?.cancel() }
    private fun file(id: String) = File(dir, id)
    fun local(id: String): File? = file(id).takeIf { songs.containsKey(id) && it.exists() }
    fun cover(imageId: String?): File? = imageId?.let { File(dir, "$it.img") }?.takeIf { it.exists() }
    fun size(items: List<Item>) = items.sumOf { file(it.id).length() }
    fun bytes() = dir.listFiles()?.sumOf { it.length() } ?: 0L

    private fun save() {
        val o = JSONObject().put("done", JSONArray(songs.values.map { it.json() })).put("waiting", JSONArray(waiting.values.map { it.json() }))
            .put("lists", JSONArray(lists.values.map { (i, ids) -> JSONObject().put("item", i.json()).put("ids", JSONArray(ids)) }))
        val tmp = File(index.path + ".tmp"); tmp.writeText(o.toString()); tmp.renameTo(index)
    }
    fun sorted() = Asian.keep(songs.values.toList()).sortedWith(compareBy({ it.artist }, { it.album }, { it.disc }, { it.track }))
    /** The saved songs of an album, artist or playlist, for when the server can't be reached. */
    fun of(i: Item): List<Item> = when (i.type) {
        "MusicAlbum" -> sorted().filter { it.albumId == i.id }; "MusicArtist" -> sorted().filter { it.artistId == i.id }; "Saved" -> sorted()
        else -> Asian.keep(lists[i.id]?.second?.mapNotNull { songs[it] }.orEmpty())
    }
    fun albums() = sorted().filter { it.albumId != null }.groupBy { it.albumId!! }.map { (id, s) -> s[0].copy(id = id, name = s[0].album, type = "MusicAlbum", count = s.size, liked = false) }
    /** Fetches any liked songs that aren't on the phone yet, when that is switched on. */
    suspend fun syncLiked() { if (!Store.likedOffline) return; val l = Api.tracksOf(LIKED, true); if (l.any { it.id !in songs && it.id !in waiting }) add(l, LIKED) }
    fun add(items: List<Item>, whole: Item? = null) {
        if (whole != null && (whole.type == "Playlist" || whole.type == "Liked")) lists[whole.id] = whole.copy(count = items.size) to items.map { it.id }
        items.filter { it.id !in songs }.forEach { waiting[it.id] = it }
        save(); resume()
    }
    /** Takes an album, artist or list off the phone, with any of its songs still on their way. */
    fun drop(i: Item) {
        val all = songs.values + waiting.values
        if (i.type == "Liked") Store.useLikedOffline(false)
        remove(when (i.type) { "Audio" -> listOf(i); "MusicAlbum" -> all.filter { it.albumId == i.id }; "MusicArtist" -> all.filter { it.artistId == i.id }; "Saved" -> all
            else -> lists[i.id]?.second.orEmpty().toSet().let { ids -> all.filter { it.id in ids } } })
    }
    /** A playlist deleted from the server. Its songs stay under Downloaded. */
    fun forget(id: String) { if (lists.remove(id) != null) save() }
    fun remove(items: List<Item>) {
        items.forEach { i ->
            waiting.remove(i.id); songs.remove(i.id); file(i.id).delete()
            if (songs.values.none { it.imageId == i.imageId }) cover(i.imageId)?.delete()
        }
        lists.filter { (_, v) -> v.second.none { it in songs || it in waiting } }.keys.forEach { lists.remove(it) }
        save()
    }
    fun clear() {
        val old = job; again?.cancel(); waiting.clear(); songs.clear(); lists.clear(); save()
        // The running download has to stop first, or it would leave its file behind.
        job = scope.launch { old?.cancelAndJoin(); withContext(Dispatchers.IO) { dir.listFiles()?.forEach { it.delete() } }; job = null; resume() }
    }

    fun resume() {
        if (job?.isActive == true || waiting.isEmpty()) return
        again?.cancel()
        job = scope.launch {
            error = null; val later = HashSet<String>()
            while (true) {
                val i = waiting.values.find { it.id !in later } ?: break
                if (Store.wifiOnly && Net.metered) { error = "Downloads are waiting for Wi-Fi."; return@launch }
                try {
                    runInterruptible(Dispatchers.IO) {
                        fetch(Api.original(i.id), file(i.id))
                        if (i.imageId != null && cover(i.imageId) == null) runCatching { fetch(Api.image(i.imageId, 1000, i.tag)!!, File(dir, "${i.imageId}.img")) }
                    }
                    if (waiting.remove(i.id) != null) songs[i.id] = i else file(i.id).delete()
                    save(); said = ""
                } catch (e: ApiError) {
                    // Only a song the server doesn't have, or won't give out, leaves the list. Anything else is worth another try.
                    when (e.code) { 400, 403, 404, 410 -> { waiting.remove(i.id); save(); error = "Couldn't download ${i.name}" }
                        500 -> later += i.id
                        else -> { pause("the server answered ${e.code}"); return@launch } }
                } catch (e: java.io.IOException) { pause(e.message ?: "no connection"); return@launch }
            }
            if (later.isNotEmpty()) pause("the server couldn't send ${tally(later.size)}")
        }
    }
    private var said = ""
    /** Tries again by itself every minute, and says why only the first time. */
    private fun pause(why: String) { if (said != why) { said = why; error = "Downloads paused: $why" }; again = scope.launch { delay(60_000); job = null; resume() } }
    private fun fetch(url: String, to: File) {
        val part = File(to.path + ".part")
        Api.http.newCall(Api.request(url).build()).execute().use { r ->
            if (!r.isSuccessful) throw ApiError(r.code, "HTTP ${r.code}")
            part.outputStream().use { out -> r.body!!.byteStream().copyTo(out) }
        }
        if (!part.renameTo(to)) throw java.io.IOException("storage is full")
    }
}
