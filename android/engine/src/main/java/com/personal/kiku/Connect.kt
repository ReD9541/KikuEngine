package com.personal.kiku

import androidx.compose.runtime.*
import androidx.media3.common.Player
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject

/** Another device signed in to the same server that can play music, and what it is playing. [entry] is that song's place in its queue. */
data class Device(val session: String, val id: String, val name: String, val kiku: Boolean, val item: Item?, val playing: Boolean, val ms: Long,
    val entry: String?, val loop: Int, val shuffle: Boolean, /** Whether it lets other devices play music on it. */ val open: Boolean = true,
    /** Whether it plays its own music, so other devices don't join in by themselves. */ val alone: Boolean = false,
    /** Whose device it is. */ val user: String = "", /** 0 to 100, or null when it doesn't say. */ val volume: Int? = null, /** Whether it shares its stream settings. Older versions don't. */ val tunes: Boolean = false) {
    companion object {
        /** A command Kiku never uses. Jellyfin only passes on names it knows, so listing this one tells other Kikus that "Share stream" is off here. */
        const val ALONE = "GoToSettings"
        val LOOPS = listOf("RepeatNone", "RepeatOne", "RepeatAll")
        fun from(o: JSONObject): Device {
            val s = o.optJSONObject("PlayState") ?: JSONObject(); val i = o.optJSONObject("NowPlayingItem")
            return Device(o.getString("Id"), o.optString("DeviceId"), o.str("DeviceName") ?: "Another device", o.optString("Client") == "Kiku", i?.let(Item::from),
                i != null && !s.optBoolean("IsPaused"), s.optLong("PositionTicks") / 10_000, o.str("PlaylistItemId"), LOOPS.indexOf(s.optString("RepeatMode")).coerceAtLeast(0), s.optString("PlaybackOrder") == "Shuffle",
                o.optString("Client") != "Kiku" || "SendString" in o.optJSONArray("SupportedCommands").strings(), ALONE in o.optJSONArray("SupportedCommands").strings(),
                o.optString("UserId"), if ("SetVolume" in o.optJSONArray("SupportedCommands").strings()) Shared.volume(s.opt("VolumeLevel")) else null)
        }
    }
}

/** Playing across devices: lets other devices control this phone, and lets this phone control them. Everything goes through your own Jellyfin server. */
object Connect {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private const val SETTLE = 1500L
    var others by mutableStateOf(listOf<Device>()); private set
    /** The device whose music this phone is showing and controlling, or null when it is this phone's own. */
    var remote by mutableStateOf<Device?>(null); private set
    var queue by mutableStateOf(listOf<Item>()); private set
    var index by mutableIntStateOf(0); private set
    var position by mutableLongStateOf(0L); private set
    var source by mutableStateOf(""); private set
    var error by mutableStateOf<String?>(null)
    /** How many copies of Kiku's screen are open, since a new one can open before the old one closes, and whether the list of devices is showing. */
    var screens = 0; var choosing = false; private val visible get() = screens > 0
    private var socket: WebSocket? = null; private var open = false; private var retryAt = 0L; private var lastBeat = 0L; private var busyAt = 0L
    private var polledAt = 0L; private var hold = 0L; private var polling = false; private var moving = false
    private val order = Mutex()
    /** Commands are carried out one at a time, so a pause sent right after a new list can't be overtaken by it. */
    private val inbox = Mutex()
    /** This phone's own session, the devices watching what plays here and until when, and the queue they were last told about. */
    private var me: String? = null; private val watchers = mutableMapOf<String, Long>(); private var told: List<String>? = null; private var watchedAt = 0L; private var empty = 0
    /** The volume the watching devices were last told. */
    private var toldVolume: Int? = null
    /** When you last moved another device's volume, and what it said (with its id) while you did: that may still be about an earlier step. */
    private var volumeAt = 0L; private var late: Pair<String, Int>? = null; private var turning: Job? = null
    /** When to send the shared settings again, because the server couldn't be reached. 0 when they were sent. */
    private var unsent = 0L
    private fun now() = android.os.SystemClock.elapsedRealtime()

    /** Only an app that calls [init] is one of the devices that share their settings. */
    var joined = false; private set
    fun init() { joined = true; scope.launch { var last = now(); while (true) { val t = now(); tick(t, t - last); last = t; delay(500) } } }
    private fun tick(t: Long, passed: Long) {
        remote?.let { if (it.playing) position = (position + passed).coerceAtMost(it.item?.durationMs?.takeIf { d -> d > 0 } ?: Long.MAX_VALUE) }
        if (Playback.playing) busyAt = t
        late?.let { (id, v) -> if (t - volumeAt > SETTLE) { late = null; remote?.let { if (it.id == id) remote = it.copy(volume = v) } } }
        if (watchers.isNotEmpty() && Playback.volume != toldVolume) tellAll()
        // Reachable while Kiku is open or playing, and for a minute after, since Android won't let a sleeping app start music.
        val want = Store.token != null && (visible || t - busyAt < 60_000)
        if (!want) { if (socket != null) hang(); if (Store.token == null) { remote = null; others = emptyList() } }
        else if (socket == null && t >= retryAt) dial()
        else if (open && t - lastBeat > 25_000) { lastBeat = t; socket?.send("""{"MessageType":"KeepAlive"}""") }
        if (want && open && unsent in 1..t) tellSettings(true)
        if (want && visible && t - polledAt >= (if (remote != null || choosing) 2000 else 8000)) look()
    }

    // This phone, controlled by others
    private fun dial() {
        retryAt = now() + 10_000; val r = try { Api.request("${Store.base}/socket?deviceId=${Store.deviceId}").build() } catch (_: java.io.IOException) { return }
        socket = Api.live.newWebSocket(r, object : WebSocketListener() {
            override fun onOpen(s: WebSocket, r: Response) { scope.launch { if (s === socket) { open = true; lastBeat = now(); runCatching { Api.controllable() }; Playback.announce(); tellSettings(true) } } }
            override fun onMessage(s: WebSocket, text: String) { scope.launch { if (s === socket) runCatching { val m = JSONObject(text); if (m.optString("MessageType") == "ForceKeepAlive") heard(m) else inbox.withLock { heard(m) } } } }
            override fun onClosing(s: WebSocket, code: Int, reason: String) { s.close(1000, null); lost(s) }
            override fun onClosed(s: WebSocket, code: Int, reason: String) = lost(s)
            override fun onFailure(s: WebSocket, e: Throwable, r: Response?) = lost(s)
        })
    }
    private fun lost(s: WebSocket) { scope.launch { if (s === socket) { socket = null; open = false; retryAt = now() + 3000 } } }
    private fun hang() { socket?.close(1000, null); socket = null; open = false }
    /** Reconnects through the address in use now. */
    fun redial() { hang(); retryAt = 0 }
    /** Forgets the devices of whoever used the app until now. */
    internal fun reset() { redial(); leave(); others = emptyList(); watchers.clear(); told = null; me = null; unsent = 0 }

    private suspend fun heard(m: JSONObject) {
        val d = m.optJSONObject("Data")
        // With control by other devices switched off, only news about the device this phone follows gets through.
        if (!Store.shared && m.optString("MessageType") in listOf("Playstate", "Play", "GeneralCommand") && "\"do\":\"state\"" !in d?.optJSONObject("Arguments")?.optString("String").orEmpty()) return
        when (m.optString("MessageType")) {
            "ForceKeepAlive" -> { lastBeat = now(); socket?.send("""{"MessageType":"KeepAlive"}""") }
            "Playstate" -> when (d?.optString("Command")) {
                "PlayPause" -> Playback.toggle(); "Pause", "Stop" -> Playback.pause(); "Unpause" -> Playback.resume()
                "NextTrack" -> Playback.next(); "PreviousTrack" -> Playback.prev(); "Seek" -> Playback.seek(d.optLong("SeekPositionTicks") / 10_000)
            }
            "Play" -> { val list = Api.byIds(d?.optJSONArray("ItemIds").strings()).filter { it.type == "Audio" }; when (d?.optString("PlayCommand")) {
                "PlayNext" -> Playback.enqueue(list, true); "PlayLast" -> Playback.enqueue(list, false)
                else -> Playback.take(list, d!!.optInt("StartIndex"), d.optLong("StartPositionTicks") / 10_000) } }
            "GeneralCommand" -> { val a = d?.optJSONObject("Arguments") ?: JSONObject(); when (d?.optString("Name")) {
                "SetRepeatMode" -> Playback.loop(Device.LOOPS.indexOf(a.optString("RepeatMode")).coerceAtLeast(0))
                "SetShuffleQueue" -> if ((a.optString("ShuffleMode") == "Shuffle") != Playback.shuffle) Playback.toggleShuffle()
                "SendString" -> a.optString("String").takeIf { it.startsWith("kiku:") }?.let { obey(JSONObject(it.drop(5))) }
            } }
        }
    }
    /** What one Kiku asks of another, for the things Jellyfin has no command for. */
    private suspend fun obey(o: JSONObject) {
        // A phone that was asleep gets its messages late. Music shouldn't start long after you asked for it.
        if (o.has("sent") && System.currentTimeMillis() - o.optLong("sent") > 15_000) return
        fun at(k: String) = Playback.queue.indexOfFirst { it.uid == o.optLong(k) }
        when (o.optString("do")) {
            "play" -> { val mine = o.optJSONArray("mine").let { a -> if (a == null) emptySet() else (0 until a.length()).map(a::getInt).toSet() }; val ids = o.optJSONArray("ids").strings(); val got = Api.byIds(ids.distinct()).associateBy { it.id }
                val list = ids.mapIndexedNotNull { n, id -> got[id]?.let { n to it.copy(manual = n in mine) } }; val from = o.optInt("at")
                Playback.take(list.map { it.second }, list.indexOfFirst { it.first >= from }.coerceAtLeast(0), o.optLong("ms"), o.optString("from"), o.optBoolean("shuffle"), o.optBoolean("go", true), o.optInt("loop")) }
            "add" -> Playback.enqueue(Api.byIds(o.optJSONArray("ids").strings()), o.optBoolean("next"))
            "pause" -> Playback.pause(); "resume" -> Playback.resume(); "next" -> Playback.next(); "prev" -> Playback.prev(); "seek" -> Playback.seek(o.optLong("ms"))
            "jump" -> at("uid").let { if (it >= 0) Playback.jump(it) }
            "remove" -> at("uid").let { if (it > Playback.index) Playback.removeAt(it) }
            "move" -> { val a = at("uid"); val b = at("to"); if (a > Playback.index && b > Playback.index) Playback.move(a, b) }
            "clear" -> Playback.clearPicked(); "shuffle" -> Playback.toggleShuffle(); "loop" -> Playback.loop(o.optInt("to"))
            "watch" -> { watchers[o.getString("me")] = now() + 50_000; told = null; tellAll() }
            "state" -> if (o.optString("from") == remote?.id) heardFrom(o)
            "volume" -> Playback.volume = Shared.volume(o.opt("to"))
            "settings" -> { adopt(o.optJSONObject("settings"), false); val w = o.str("me"); if (o.optBoolean("ask") && w != null) scope.launch { order.withLock { runCatching { Api.tell(w, settings(null)) } } } }
            "sleep" -> Playback.sleep(if (o.has("min")) o.optInt("min") else null)
        }
    }

    private fun marks() = JSONObject().apply { Store.marks.forEach { (k, m) -> put(k, JSONArray().put(m.value).put(m.at)) } }
    private fun settings(me: String?) = "kiku:" + JSONObject().put("do", "settings").put("settings", marks()).apply { if (me != null) put("ask", true).put("me", me) }
    /** Sends the shared settings to your other devices. With [ask] they answer with theirs, to catch up on what changed while this one was away. */
    fun tellSettings(ask: Boolean = false) {
        if (!joined || Store.token == null) return; unsent = 0; tellAll(); val who = Store.userId
        scope.launch { order.withLock { if (who == Store.userId) try {
            val all = Api.sessions(); val text = settings(if (ask) all.find { it.kiku && it.id == Store.deviceId }?.session else null)
            all.filter { it.kiku && it.open && it.id != Store.deviceId && it.user == Store.userId }.forEach {
                // A device that has just left asks for the settings when it is back.
                try { Api.tell(it.session, text) } catch (e: ApiError) { if (e.code >= 500) throw e } }
        } catch (e: CancellationException) { throw e } catch (_: Exception) { if (who == Store.userId) unsent = now() + 10_000 } } }
    }
    private fun adopt(theirs: JSONObject?, ties: Boolean) {
        theirs ?: return; val new = Shared.newer(Store.marks, theirs.keys().asSequence().associateWith { k -> theirs.optJSONArray(k).let { a -> if (a == null) emptyList() else List(a.length(), a::opt) } }, System.currentTimeMillis(), ties)
        if (new.isEmpty()) return
        new.forEach(Store::adopt); Playback.recheck(); Playback.applyLevel(); if ("endless" in new) Playback.grow()
    }

    /** Tells the devices watching this one what plays here, and the queue whenever it has changed. */
    fun tellAll() {
        if (Store.quiet) return // Private listening: other devices can't see what plays.
        val t = now(); watchers.values.removeAll { it < t }; val i = Playback.current; if (watchers.isEmpty() || i == null) return
        val list = Playback.queue.drop((Playback.index - 50).coerceAtLeast(0)).take(500).map { it.id + " " + tag(it) }
        val o = JSONObject().put("do", "state").put("from", Store.deviceId).put("entry", tag(i)).put("ms", Playback.player.currentPosition).put("playing", Playback.going).put("loop", Playback.player.repeatMode).put("shuffle", Playback.shuffle).put("source", Playback.source).put("settings", marks())
        toldVolume = Playback.volume; if (Store.shared) o.put("volume", toldVolume)
        if (list != told) { told = list; o.put("queue", JSONArray(list)) }
        val s = "kiku:$o"; watchers.keys.toList().forEach { w -> scope.launch { order.withLock { try { Api.tell(w, s) } catch (e: CancellationException) { throw e } catch (_: Exception) { told = null } } } }
    }

    // Other devices, controlled from this phone
    private suspend fun heardFrom(o: JSONObject) {
        val id = o.getString("from"); val entry = o.optString("entry"); adopt(o.optJSONObject("settings"), true)
        o.optJSONArray("queue")?.strings()?.map { it.split(" ") }?.let { q ->
            val have = queue.associateBy { it.id }; val got = have + Api.byIds(q.map { it[0] }.distinct().filter { it !in have }).associateBy { it.id }
            if (remote?.id != id) return
            queue = q.mapNotNull { (i, t) -> got[i]?.copy(uid = t.trimEnd('m').toLongOrNull() ?: 0, manual = t.endsWith('m')) }
        }
        val n = queue.indexOfFirst { tag(it) == entry }; if (n < 0) { watchedAt = 0; return }
        index = n; position = o.optLong("ms"); source = o.optString("source")
        val v = Shared.volume(o.opt("volume")); val busy = now() - volumeAt <= SETTLE; if (busy) late = v?.let { id to it }
        remote = remote?.copy(volume = if (busy) remote?.volume else v, tunes = o.has("settings"), item = queue[n], entry = entry, playing = o.optBoolean("playing"), loop = o.optInt("loop"), shuffle = o.optBoolean("shuffle"))
    }
    private fun look() { if (polling) return; polling = true; polledAt = now(); scope.launch { try {
        val asked = now(); val all = Api.sessions(); me = all.find { it.kiku && it.id == Store.deviceId }?.session; val list = all.filter { it.id != Store.deviceId }; others = list.filter { it.open }; if (moving || asked < hold) return@launch
        val r = remote
        if (r != null) { val n = list.find { it.id == r.id }; // Between two songs the server says nothing plays for a moment, so look twice.
            if (n?.item != null) { empty = 0; follow(n) } else if (n == null || ++empty > 1) { empty = 0; leave() } }
        else if (Store.together && !Playback.active) list.find { it.kiku && it.open && !it.alone && it.playing && it.item?.type == "Audio" }?.let { follow(it) }
    } catch (e: CancellationException) { throw e } catch (_: Exception) {} finally { polling = false } } }
    private fun leave() { remote = null; queue = emptyList(); index = 0; source = ""; watchedAt = 0 }
    /** Share stream: off means this device always plays its own music. What another device plays carries on there. Choosing a device yourself still works. */
    fun together(on: Boolean) { Store.useTogether(on); if (!on && remote != null && !moving) leave(); redial(); polledAt = 0 }
    /** Music started on this phone itself, for example from the lock screen. */
    fun playingHere() { if (remote != null && !moving) leave() }
    private fun follow(d: Device) {
        val old = remote; val same = old?.id == d.id && old.entry == d.entry && old.item?.id == d.item?.id
        // Another Kiku says itself where it is; the server only knows roughly.
        if (!same || !d.kiku && (!d.playing || kotlin.math.abs(position - d.ms) > 2500)) position = d.ms
        if (old?.id != d.id) watchedAt = 0
        remote = if (d.kiku && old?.id == d.id) d.copy(volume = old.volume, tunes = old.tunes) else d; val n = queue.indexOfFirst { tag(it) == d.entry }.takeIf { it >= 0 } ?: queue.indexOfFirst { it.id == d.item?.id }
        if (n >= 0) index = n else { queue = listOfNotNull(d.item); index = 0; watchedAt = 0 }
        val m = me; if (d.kiku && m != null && now() - watchedAt > 20_000) { watchedAt = now(); scope.launch { order.withLock { runCatching { Api.tell(d.session, "kiku:" + JSONObject().put("do", "watch").put("me", m)) } } } }
    }
    /** A song's place in the queue as other devices see it, with an m when it was added by hand. */
    fun tag(i: Item) = "${i.uid}" + if (i.manual) "m" else ""

    private fun act(d: Device, f: suspend () -> Unit) { hold = now() + 900; scope.launch { order.withLock {
        try { f() } catch (e: CancellationException) { throw e } catch (e: Exception) { error = "Couldn't reach ${d.name}." }
    }; hold = now() + 500; polledAt = now() - 1300 } }
    private fun ask(d: Device, what: String, f: JSONObject.() -> Unit = {}) = act(d) { Api.tell(d.session, "kiku:" + JSONObject().put("do", what).put("sent", System.currentTimeMillis()).apply(f)) }
    private fun only(d: Device): Boolean { if (!d.kiku) error = "${d.name} can't do that from Kiku."; return d.kiku }
    fun toggle() { val d = remote ?: return; remote = d.copy(playing = !d.playing); if (d.kiku) ask(d, if (d.playing) "pause" else "resume") else act(d) { Api.press(d.session, if (d.playing) "Pause" else "Unpause") } }
    fun next() { val d = remote ?: return; if (d.kiku) ask(d, "next") else act(d) { Api.press(d.session, "NextTrack") } }
    fun prev() { val d = remote ?: return; if (d.kiku) ask(d, "prev") else act(d) { Api.press(d.session, "PreviousTrack") } }
    /** Turns the other device up or down. While you drag, it hears four times a second at most, and always where you ended. */
    fun volume(to: Int) { val d = remote ?: return; if (d.volume == null) return
        remote = d.copy(volume = to.coerceIn(0, 100)); volumeAt = now(); if (turning?.isActive == true) return
        turning = scope.launch { var sent: Int? = null
            while (true) { val r = remote ?: break; val v = r.volume; if (r.id != d.id || v == null || v == sent) break
                sent = v; if (r.kiku) ask(r, "volume") { put("to", v) } else act(r) { Api.volume(r.session, v) }; delay(250) } } }
    fun seek(ms: Long) { val d = remote ?: return; position = ms; if (d.kiku) ask(d, "seek") { put("ms", ms) } else act(d) { Api.press(d.session, "Seek", ms) } }
    fun jump(n: Int) { val d = remote ?: return; val i = queue.getOrNull(n) ?: return; if (only(d)) { index = n; position = 0; ask(d, "jump") { put("uid", i.uid) } } }
    fun shuffle() { val d = remote ?: return; if (only(d)) { remote = d.copy(shuffle = !d.shuffle); ask(d, "shuffle") } }
    fun loop(to: Int) { val d = remote ?: return; if (only(d)) { remote = d.copy(loop = to); ask(d, "loop") { put("to", to) } } }
    fun remove(n: Int) { val d = remote ?: return; val i = queue.getOrNull(n) ?: return; if (n > index && only(d)) { queue = queue - i; ask(d, "remove") { put("uid", i.uid) } } }
    fun move(a: Int, b: Int) { val d = remote ?: return; if (a <= index || b <= index || a >= queue.size || b >= queue.size || !only(d)) return
        val x = queue[a].uid; val y = queue[b].uid; queue = queue.toMutableList().apply { add(b, removeAt(a)) }; ask(d, "move") { put("uid", x).put("to", y) } }
    fun clearPicked() { val d = remote ?: return; if (only(d)) ask(d, "clear") }
    fun sleep(min: Int?) { val d = remote ?: return; if (only(d)) ask(d, "sleep") { if (min != null) put("min", min) } }
    fun enqueue(items: List<Item>, next: Boolean) { val d = remote ?: return; val ids = items.take(500).map { it.id }
        if (d.kiku) ask(d, "add") { put("ids", JSONArray(ids)).put("next", next) } else act(d) { Api.start(d.session, ids.take(200), if (next) "PlayNext" else "PlayLast") } }
    /** Puts a list on the device. Very long ones are cut to the 500 songs around the one that plays. */
    fun play(d: Device, all: List<Item>, at: Int, ms: Long = 0, from: String = "", shuffle: Boolean = false, go: Boolean = true, loop: Int = 0) {
        val most = if (d.kiku) 500 else 200; val first = if (all.size <= most) 0 else (at - 50).coerceIn(0, all.size - most); val list = all.drop(first).take(most); val n = at - first
        val shown = list.mapIndexed { k, i -> i.copy(uid = -1L - k) }; queue = shown; index = n; position = ms
        remote = d.copy(item = list[n], playing = go, ms = ms, entry = tag(shown[n]), shuffle = shuffle, loop = loop); source = from; watchedAt = 0
        if (d.kiku) ask(d, "play") { put("ids", JSONArray(list.map { it.id })).put("mine", JSONArray(list.indices.filter { list[it].manual })).put("at", n).put("ms", ms).put("from", from).put("shuffle", shuffle).put("go", go).put("loop", loop) }
        else act(d) { Api.start(d.session, list.map { it.id }, "PlayNow", n, ms) }
    }

    /** Moves the music to [d], or to this phone when it is null. */
    fun moveTo(d: Device?) {
        if (moving) return
        val was = remote; val song = Deck.current
        if (d == null) { was ?: return; val list = queue.ifEmpty { listOfNotNull(song) }; val n = index; val ms = position
            val from = source; leave(); Playback.take(list, n, ms, from, was.shuffle, was.playing, was.loop); halt(was); return }
        if (d.id == was?.id) return
        // Nothing on here, but it is already playing: just take control of it.
        if (!Playback.active && was == null && d.item != null && d.playing) { follow(d); return }
        if (song == null) { error = "Play a song first, then choose ${d.name}."; return }
        val list = Deck.queue.ifEmpty { listOf(song) }; val n = Deck.index; val ms = Deck.position; val go = Deck.playing || Deck.buffering; val loop = Deck.repeat; val mixed = Deck.shuffle; val from = Deck.source
        moving = true
        if (was == null) Playback.pause() else halt(was)
        play(d, list, n, ms, from, mixed, go, loop)
        scope.launch {
            var ok = false; val end = now() + 9000
            while (!ok && now() < end) { delay(700); ok = runCatching { Api.sessions().any { it.id == d.id && it.item?.id == song.id && it.playing == go } }.getOrDefault(false) }
            moving = false
            // It may still start late, so tell it not to before carrying on here.
            if (!ok) { leave(); launch { order.withLock { runCatching { if (d.kiku) Api.tell(d.session, "kiku:" + JSONObject().put("do", "pause")) else Api.press(d.session, "Pause") } } }; if (was == null && go) Playback.resume(); error = "${d.name} didn't answer. Open Kiku on it and try again." } else polledAt = 0
        }
    }
    private fun halt(d: Device) { if (d.kiku) ask(d, "pause") else act(d) { Api.press(d.session, "Pause") } }
}

/** What the screens show and control: this phone's own music, or another device's when that is where it plays. */
object Deck {
    private val r get() = Connect.remote
    val queue get() = if (r != null) Connect.queue else Playback.queue
    val index get() = if (r != null) Connect.index else Playback.index
    val current get() = r.let { d -> if (d != null) Connect.queue.getOrNull(Connect.index) ?: d.item else Playback.current }
    val playing get() = r?.playing ?: Playback.playing
    val buffering get() = r == null && Playback.buffering
    val position get() = if (r != null) Connect.position else Playback.position
    val exact get() = if (r != null) Connect.position else Playback.exact
    val duration get() = if (r != null) current?.durationMs ?: 0 else Playback.duration
    val shuffle get() = r?.shuffle ?: Playback.shuffle
    val repeat get() = r?.loop ?: Playback.repeat
    val source get() = if (r != null) Connect.source else Playback.source
    val picked get() = queue.drop(index + 1).takeWhile { it.manual }
    /** Everything has been played: the last song stopped at its end (or was put back to its start). */
    fun over() = !playing && !buffering && index >= queue.lastIndex && (position < 100 || position > duration - 500)
    fun toggle() = if (r != null) Connect.toggle() else Playback.toggle()
    fun next() = if (r != null) Connect.next() else Playback.next()
    fun prev() = if (r != null) Connect.prev() else Playback.prev()
    fun seek(ms: Long) = if (r != null) Connect.seek(ms) else Playback.seek(ms)
    fun jump(n: Int) = if (r != null) Connect.jump(n) else Playback.jump(n)
    fun cycleRepeat() { val to = when (repeat) { Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL; Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE; else -> Player.REPEAT_MODE_OFF }; if (r != null) Connect.loop(to) else Playback.loop(to) }
    fun toggleShuffle() = if (r != null) Connect.shuffle() else Playback.toggleShuffle()
    fun clearPicked() = if (r != null) Connect.clearPicked() else Playback.clearPicked()
    fun removeAt(n: Int) = if (r != null) Connect.remove(n) else Playback.removeAt(n)
    fun move(a: Int, b: Int) = if (r != null) Connect.move(a, b) else Playback.move(a, b)
    fun sleep(min: Int?) = if (r != null) Connect.sleep(min) else Playback.sleep(min)
    fun enqueue(items: List<Item>, next: Boolean) = if (r != null) Connect.enqueue(items, next) else Playback.enqueue(items, next)
    fun play(items: List<Item>, at: Int = 0, from: String = "", shuffled: Boolean = false) { val d = r
        if (d == null) Playback.play(items, at, from, shuffled) else if (items.isNotEmpty()) Connect.play(d, items.map { it.copy(manual = false) }.let { if (shuffled) it.shuffled() else it }, if (shuffled) 0 else at.coerceIn(items.indices), 0, from, shuffled) }
}
