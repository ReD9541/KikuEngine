package com.personal.kiku

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.pow

/** Keeps music going in the background and drives the notification, lock screen and headset buttons. */
class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null
    override fun onCreate() {
        super.onCreate()
        setMediaNotificationProvider(DefaultMediaNotificationProvider(this).apply { setSmallIcon(Host.icon) })
        val open = PendingIntent.getActivity(this, 0, Intent(this, Host.screen), PendingIntent.FLAG_IMMUTABLE)
        session = MediaSession.Builder(this, Playback.player).setSessionActivity(open).build().also { addSession(it) }
        Playback.onSwap = { session?.player = it }
    }
    override fun onGetSession(info: MediaSession.ControllerInfo) = session
    override fun onTaskRemoved(rootIntent: Intent?) { if (!Playback.player.playWhenReady) stopSelf() }
    override fun onDestroy() { Playback.onSwap = null; session?.release(); session = null; super.onDestroy() }
}

const val SIMILAR = "Similar songs"
object Playback {
    lateinit var player: ExoPlayer; private set
    private lateinit var app: Context
    /** Where the song is right now. [position] only moves twice a second, which is too late for lyrics. */
    val exact get() = player.currentPosition
    /** The headphones or speaker this phone plays through, by the name its owner gave it. Null for the phone's own speaker. */
    data class Output(val name: String, val headphones: Boolean)
    var output by mutableStateOf<Output?>(null); private set
    fun findOutput() {
        val audio = app.getSystemService(android.media.AudioManager::class.java)
        // From Android 13 the phone says which one music goes to. Before that, it's the best one connected.
        val all = if (android.os.Build.VERSION.SDK_INT >= 33) audio.getAudioDevicesForAttributes(android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_MEDIA).build()) else audio.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS).toList()
        output = OUTPUTS.firstNotNullOfOrNull { (type, plain) -> all.firstOrNull { it.type == type }?.let { d ->
            Output(d.productName?.toString()?.takeIf { it.isNotBlank() && it != android.os.Build.MODEL } ?: plain, plain != "Speaker") } }
    }
    private val audio get() = app.getSystemService(android.media.AudioManager::class.java)
    private val loudest get() = audio.getStreamMaxVolume(android.media.AudioManager.STREAM_MUSIC)
    /** The phone's own media volume, 0 to 100, the one its buttons change. So what other devices are told is what you hear. Null where it can't be changed, as on some TVs. */
    var volume: Int?
        get() = if (audio.isVolumeFixed || loudest <= 0) null else Math.round(audio.getStreamVolume(android.media.AudioManager.STREAM_MUSIC) * 100f / loudest)
        set(v) { if (v != null) runCatching { audio.setStreamVolume(android.media.AudioManager.STREAM_MUSIC, Math.round(v.coerceIn(0, 100) * loudest / 100f), 0) } }
    private val OUTPUTS = listOf(android.media.AudioDeviceInfo.TYPE_BLUETOOTH_A2DP to "Bluetooth", 26 to "Bluetooth", 27 to "Speaker", 23 to "Hearing aids",
        android.media.AudioDeviceInfo.TYPE_USB_HEADSET to "Headphones", android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET to "Headphones", android.media.AudioDeviceInfo.TYPE_WIRED_HEADPHONES to "Headphones", android.media.AudioDeviceInfo.TYPE_USB_DEVICE to "Speaker", android.media.AudioDeviceInfo.TYPE_HDMI to "Speaker")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val http = DefaultHttpDataSource.Factory().setAllowCrossProtocolRedirects(true)

    var queue by mutableStateOf(listOf<Item>()); private set
    var index by mutableIntStateOf(0); private set
    var playing by mutableStateOf(false); private set
    var buffering by mutableStateOf(false); private set
    var position by mutableLongStateOf(0L); private set
    var duration by mutableLongStateOf(0L); private set
    var shuffle by mutableStateOf(false); private set
    var repeat by mutableIntStateOf(Player.REPEAT_MODE_OFF); private set
    var source by mutableStateOf(""); private set
    var sleepAt by mutableStateOf<Long?>(null); private set
    var sleepAfterSong by mutableStateOf(false); private set
    var error by mutableStateOf<String?>(null)
    private var sleepJob: Job? = null
    private var retried = 0L; private var retriedAt = 0L
    /** The order before shuffling, so turning shuffle off puts it back. */
    private var unshuffled = listOf<Item>()
    private var reported: String? = null
    /** The song the server has already counted as started, so nothing is counted twice when the connection comes back. */
    private var begun = 0L
    /** The quality the queue was last built with. */
    private var built = 0
    private var lastUid = 0L
    private fun List<Item>.fresh(manual: Boolean = false) = map { it.copy(uid = ++lastUid, manual = manual || it.manual) }
    /** Songs you picked, which play before the rest of the album or playlist carries on. */
    val picked get() = queue.drop(index + 1).takeWhile { it.manual }
    /** For crossfade, the next song starts on this second player while the old one plays on untouched, and then the two change places.
     *  Never move the old song to another player: it can't carry on at exactly the same spot, and that sounds like a record scratch. */
    private lateinit var other: ExoPlayer
    /** The song waiting on [other]. */
    private var lined = 0L; private var fade = 1f; private var fading: Job? = null
    /** The media session has to follow when the players change places. */
    var onSwap: ((ExoPlayer) -> Unit)? = null
    /** Called when music starts, but not when one song fades into the next. */
    var onStart: (() -> Unit)? = null
    /** Called twice a second or so while the app is alive, for the home-screen widget. */
    var onTick: (() -> Unit)? = null
    val current get() = queue.getOrNull(index)

    /** Keeps the full detail of 24-bit files instead of cutting them down to 16. Samsung's own decoders lose half the sound that way, so Android's are used instead. */
    private fun sound(c: Context) = DefaultRenderersFactory(c).setEnableAudioFloatOutput(true)
        .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_ON) // An app can bring decoders for what Android can't play, such as ALAC.
        .setMediaCodecSelector { type, secure, tunnel ->
        val all = MediaCodecSelector.DEFAULT.getDecoderInfos(type, secure, tunnel); all.filter { !it.name.contains(".sec.", true) }.ifEmpty { all }
    }

    private val music = AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build()
    /** Whether the next song will fade in on [other]. The player in front then leaves it alone, or it would be downloaded twice. Read on the players' own threads. */
    @Volatile private var fades = false
    private fun loads() = object : DefaultLoadControl() {
        // The position is below 0 for a song that hasn't begun. In the last second the fade isn't coming any more, and the song simply follows.
        override fun shouldContinueLoading(p: LoadControl.Parameters) = !(fades && p.playbackPositionUs < 0 && p.bufferedDurationUs > Fade.SHORTEST * 1000) && super.shouldContinueLoading(p)
    }
    /** Only the player in front asks Android for the sound ([focus]); if both did, one would pause the other. */
    private fun make(c: Context, focus: Boolean): ExoPlayer {
        val p = ExoPlayer.Builder(c, sound(c)).setMediaSourceFactory(DefaultMediaSourceFactory(DefaultDataSource.Factory(c, http))).setLoadControl(loads())
            .setAudioAttributes(music, focus).setHandleAudioBecomingNoisy(true).setWakeMode(C.WAKE_MODE_NETWORK).build()
        p.addListener(object : Player.Listener {
            // The other player only finishes the old song or waits with the next one.
            override fun onMediaItemTransition(item: MediaItem?, reason: Int) {
                if (p !== player) return
                index = player.currentMediaItemIndex
                if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_REPEAT) begun = 0
                if (sleepAfterSong && (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO || reason == Player.MEDIA_ITEM_TRANSITION_REASON_REPEAT)) { player.pause(); sleep(null) }
                started(); save()
            }
            override fun onIsPlayingChanged(on: Boolean) {
                if (p !== player) return
                playing = on; if (on) Connect.playingHere()
                // Said twice when paused: the server's own progress timer can overwrite the first one with "still playing".
                if (on) { if (reported != current?.id) started() else report() } else { save(); scope.launch { delay(1500); if (!playing) report() } }
            }
            // Pausing or a phone call silences the end of the last song too, not only the one that is starting.
            override fun onPlayWhenReadyChanged(on: Boolean, reason: Int) { if (p === player) { if (on) onStart?.invoke() else endFade() } }
            override fun onPlaybackSuppressionReasonChanged(reason: Int) { if (p === player && reason != Player.PLAYBACK_SUPPRESSION_REASON_NONE) endFade() }
            override fun onPlaybackStateChanged(state: Int) { if (p === player && state == Player.STATE_ENDED) {
                // Nothing follows, so this is where the server hears the last song is over, and scrobblers count it.
                reported?.let { reported = null; begun = 0; send("/Stopped", it, heard, JSONObject()) }
                if (sleepAfterSong) { player.pause(); sleep(null) }
            } }
            // One more try each time a song gets stuck, in case the phone has just moved between the home and away addresses.
            override fun onPlayerError(e: PlaybackException) { if (p !== player) return; val i = current; val go = player.playWhenReady; scope.launch {
                if (i != null && retried != i.uid) { retried = i.uid; retriedAt = player.currentPosition; if (Api.connect() && current?.uid == i.uid) { refresh(); player.prepare(); player.playWhenReady = go; return@launch } }
                error = "Couldn't play ${i?.name ?: "this song"}. Check the connection to your server."
            } }
            override fun onEvents(x: Player, e: Player.Events) { if (p === player) sync() }
        })
        return p
    }

    fun init(c: Context) {
        app = c
        player = make(c, true); other = make(c, false)
        restore(); findOutput()
        app.getSystemService(android.media.AudioManager::class.java).registerAudioDeviceCallback(object : android.media.AudioDeviceCallback() {
            // The music moves over a moment after the device connects.
            fun look() { findOutput(); scope.launch { delay(1000); findOutput() } }
            override fun onAudioDevicesAdded(d: Array<android.media.AudioDeviceInfo>) = look()
            override fun onAudioDevicesRemoved(d: Array<android.media.AudioDeviceInfo>) = look()
        }, null)
        scope.launch {
            var n = 0
            while (true) {
                sync(); crossfade(); onTick?.invoke()
                if (playing && ++n % 40 == 0) save()
                if (playing && retried == current?.uid && position > retriedAt + 10_000) retried = 0
                delay(if (Store.crossfade > 0 && playing && duration - position < Store.crossfade * 1000L + 1200) 60 else 500)
            }
        }
    }
    private fun sync() {
        position = player.currentPosition
        if (current?.id == reported) heard = position
        duration = player.duration.takeIf { it > 0 } ?: current?.durationMs ?: 0
        buffering = player.playWhenReady && player.playbackState == Player.STATE_BUFFERING
        repeat = player.repeatMode
    }
    /** How far the reported song got: a stop at 0 makes the server, and scrobblers, count it as skipped. */
    private var heard = 0L
    private fun started(announce: Boolean = false) {
        val now = current
        reported?.let { old -> if (old != now?.id) { reported = null; send("/Stopped", old, heard, JSONObject()) } }
        applyLevel()
        if (now != null && (player.playWhenReady || announce)) { if (reported != now.id) heard = 0; reported = now.id; report(if (begun == now.uid) "/Progress" else ""); if (!Store.quiet) begun = now.uid }
        if (now != null && now.uid in similar) source = SIMILAR
        grow()
    }
    /** Songs Kiku added itself once your own were running out. */
    private val similar = HashSet<Long>(); private var grown = 0L
    fun isSimilar(i: Item?) = i != null && i.uid in similar
    /** When the last song starts, lines up more that go with it. */
    fun grow() {
        val now = current ?: return
        if (!Store.endless || !player.playWhenReady || index < queue.lastIndex || repeat != Player.REPEAT_MODE_OFF || sleepAfterSong || grown == now.uid) return
        grown = now.uid
        scope.launch {
            val more = runCatching { Api.mix(now.id) }.getOrNull(); if (more == null) { grown = 0; return@launch }
            val have = queue.mapTo(HashSet()) { it.id }; val list = more.filter { it.type == "Audio" && it.id !in have }.take(30).fresh()
            if (list.isEmpty() || current?.uid != now.uid || index < queue.lastIndex) return@launch
            ready(); similar += list.map { it.uid }; queue = queue + list; unshuffled = unshuffled + list; player.addMediaItems(list.map(::media)); save()
            if (player.playbackState == Player.STATE_ENDED && player.playWhenReady) player.seekToNextMediaItem()
        }
    }
    private val order = Mutex()
    /** Reports go out one at a time, so the server never hears about the end of a song after the start of the next. */
    private fun send(what: String, id: String, ms: Long, more: JSONObject) { if (Store.quiet) return; val uid = current?.uid; val auth = Api.authHeader()
        scope.launch { val ok = order.withLock { Api.report(what, id, ms, more, auth) }; if (!ok && what.isEmpty() && begun == uid) begun = 0 } } // The server missed the start, so it hears it again once it's back.
    /** Tells the server and any device watching what plays here, so your other devices can show and control it. */
    private fun report(what: String = "/Progress") {
        val now = current ?: return
        if (reported != now.id) { if (reported == null) Connect.tellAll(); return } // The server already knows the queue is over, but a device watching still shows it.
        val o = JSONObject().put("IsPaused", !going).put("PlaylistItemId", Connect.tag(now)).put("RepeatMode", Device.LOOPS[player.repeatMode]).put("PlaybackOrder", if (shuffle) "Shuffle" else "Default")
            .put("PlayMethod", if (player.currentMediaItem?.localConfiguration?.mimeType == MimeTypes.APPLICATION_M3U8) "Transcode" else "DirectPlay")
        send(what, now.id, player.currentPosition, o); Connect.tellAll()
    }
    /** Says it all again after the connection to the server was lost. */
    fun announce() { if (playing) started() else report() }
    /** Private listening: the server isn't told what plays, so it adds nothing to your history. */
    fun quiet(on: Boolean) { val now = reported; if (on && now != null) { send("/Stopped", now, player.currentPosition, JSONObject()); begun = 0 }; Store.useQuiet(on); if (!on) announce() }
    val active get() = playing || buffering
    /** Whether music is meant to be playing, which stops being true once the queue runs out. */
    val going get() = player.playWhenReady && player.playbackState != Player.STATE_ENDED
    /** Jellyfin measures how loud each song is; quieter playback of loud songs evens them out. */
    fun applyLevel() { player.volume = loudness(current) * fade }
    private fun loudness(i: Item?) = if (Store.level) 10f.pow((i?.gain?.plus(Host.lift) ?: 0f) / 20f).coerceIn(0.05f, 1f) else 1f

    private fun crossfade() {
        val x = Store.crossfade * 1000L; val now = current; val at = player.nextMediaItemIndex; val next = queue.getOrNull(at)
        fades = x > 0 && !sleepAfterSong && repeat != Player.REPEAT_MODE_ONE && player.duration >= x * 3 && now != null && next != null && !(Store.gapless && now.albumId != null && now.albumId == next.albumId)
        if (!fades || next == null || !playing || fading?.isActive == true) return
        val left = player.duration - player.currentPosition
        if (Fade.prepares(left, x) && lined != next.uid) { lined = next.uid; other.volume = 0f; other.setMediaItem(player.getMediaItemAt(at)); other.playWhenReady = false; other.prepare() }
        // If the next song isn't ready in time it starts a little later, with a shorter fade, or simply follows the old one.
        if (lined == next.uid && other.playbackState == Player.STATE_READY && Fade.starts(left, x)) swap(at, minOf(left, x))
    }
    /** The song at [at], waiting on the other player, starts there and fades in over [over] milliseconds. */
    private fun swap(at: Int, over: Long) {
        val old = player; val new = other; val from = loudness(current); val all = (0 until old.mediaItemCount).map(old::getMediaItemAt)
        old.setAudioAttributes(music, false); new.setAudioAttributes(music, true); new.repeatMode = old.repeatMode; new.play()
        player = new; other = old; fade = 0f; lined = 0; index = at
        // The old one stops after its song; the new one gets the whole queue around the song it plays.
        old.repeatMode = Player.REPEAT_MODE_OFF; val n = old.currentMediaItemIndex
        old.removeMediaItems(n + 1, old.mediaItemCount); old.removeMediaItems(0, n)
        new.addMediaItems(0, all.take(at)); new.addMediaItems(all.drop(at + 1))
        onSwap?.invoke(new); sync(); started(); save()
        val began = android.os.SystemClock.elapsedRealtime()
        fading = scope.launch {
            while (fade < 1f) {
                delay(20); val t = ((android.os.SystemClock.elapsedRealtime() - began).toFloat() / over).coerceAtMost(1f)
                fade = if (t >= 1f) 1f else Fade.rise(t); old.volume = from * Fade.fall(t); applyLevel()
            }
            old.stop(); old.clearMediaItems()
        }
    }
    private fun endFade() { fading?.cancel(); fading = null; other.stop(); other.clearMediaItems(); lined = 0; fade = 1f; applyLevel() }

    /** Files the player can't open, so the server converts them. */
    private val FOREIGN = setOf("wma", "asf", "ape", "wv", "aiff", "aif", "dsf", "dff", "tta", "mpc")
    private fun media(i: Item): MediaItem {
        val file = Downloads.local(i.id); val rate = Store.rate.let { if (it == 0 && i.container.lowercase() in FOREIGN) 320 else it }
        val art = Downloads.cover(i.imageId)?.let(Uri::fromFile) ?: Api.image(i.imageId, 1000, i.tag)?.let(Uri::parse)
        val b = MediaItem.Builder().setMediaId(i.id).setMediaMetadata(MediaMetadata.Builder().setTitle(i.name).setArtist(Asian.credit(i))
            .setAlbumTitle(i.album).setArtworkUri(art).build())
        return when {
            file != null -> b.setUri(Uri.fromFile(file))
            rate > 0 -> b.setUri(Api.converted(i.id, rate)).setMimeType(MimeTypes.APPLICATION_M3U8)
            else -> b.setUri(Api.original(i.id))
        }.build()
    }
    private fun ready() { http.setDefaultRequestProperties(mapOf("Authorization" to Api.authHeader())) }
    private fun start() {
        error = null; runCatching { app.startService(Intent(app, PlaybackService::class.java)) }
        // After the last song ended, play goes on to anything added since, or plays that song again.
        if (player.playbackState == Player.STATE_ENDED) { begun = 0; if (player.hasNextMediaItem()) player.seekToNextMediaItem() else player.seekTo(0) }
        player.prepare(); player.play()
    }

    fun play(items: List<Item>, at: Int = 0, from: String = "", shuffled: Boolean = false) {
        if (items.isEmpty()) return
        ready(); endFade()
        val list = items.map { it.copy(manual = false) }.fresh()
        source = from; unshuffled = list; shuffle = shuffled
        queue = if (shuffled) list.shuffled() else list
        index = if (shuffled) 0 else at.coerceIn(items.indices)
        built = Store.rate
        player.setMediaItems(queue.map(::media), index, 0)
        start(); started(); save()
    }
    /** Carries on with music from another device: the same songs in the same order, from [ms] into the one at [at]. */
    fun take(items: List<Item>, at: Int, ms: Long, from: String = "", mixed: Boolean = false, go: Boolean = true, loop: Int = Player.REPEAT_MODE_OFF) {
        if (items.isEmpty()) return
        ready(); endFade(); val list = items.fresh()
        source = from; unshuffled = list; shuffle = mixed; index = at.coerceIn(list.indices); queue = list; built = Store.rate
        if (ms > 0) begun = list[index].uid // The other device has already counted this play.
        player.playWhenReady = false; player.setMediaItems(list.map(::media), index, ms); player.repeatMode = loop
        if (go) start() else player.prepare()
        started(true); save()
    }
    fun pause() = player.pause()
    fun resume() { if (queue.isNotEmpty()) { ready(); start(); started() } }
    fun toggle() { if (player.isPlaying || buffering) pause() else resume() }
    fun next() { endFade(); player.seekToNextMediaItem() }
    fun prev() { endFade(); if (player.currentPosition > 4000 || !player.hasPreviousMediaItem()) player.seekTo(0) else player.seekToPreviousMediaItem() }
    fun seek(ms: Long) { endFade(); player.seekTo(ms); position = ms; report() }
    fun jump(i: Int) { endFade(); player.seekTo(i, 0); start() }
    fun loop(mode: Int) { player.repeatMode = mode; repeat = mode; report(); grow() }

    /** Puts [order] in place around the playing song without interrupting it. */
    private fun arrange(order: List<Item>, at: Int) {
        if (index > 0) player.removeMediaItems(0, index)
        if (player.mediaItemCount > 1) player.removeMediaItems(1, player.mediaItemCount)
        player.addMediaItems(0, order.take(at).map(::media))
        player.addMediaItems(order.drop(at + 1).map(::media))
        queue = order; index = at; save()
    }
    private fun ahead(list: List<Item>) {
        if (list.map { it.uid } == queue.drop(index + 1).map { it.uid }) return
        ready(); if (index + 1 < player.mediaItemCount) player.removeMediaItems(index + 1, player.mediaItemCount)
        player.addMediaItems(list.map(::media)); queue = queue.take(index + 1) + list; save()
    }
    /** Moving between Wi-Fi and mobile data can change the quality to stream at, even when the address stays the same. */
    fun recheck() { if (built != Store.rate) refresh() }
    /** Points the queue at the server address in use now. The playing song is left alone. */
    fun refresh() { built = Store.rate; lined = 0; if (queue.isEmpty()) return; ready(); if (player.isPlaying) arrange(queue, index) else player.setMediaItems(queue.map(::media), index, player.currentPosition) }
    fun toggleShuffle() {
        val now = current ?: return
        val mine = picked; val rest = queue.drop(index + 1 + mine.size); ready(); shuffle = !shuffle
        if (shuffle) { unshuffled = queue - mine.toSet(); arrange(listOf(now) + mine + (queue.take(index) + rest).shuffled(), 0); return }
        val at = unshuffled.indexOfFirst { it.uid == now.uid }
        if (at >= 0) arrange(unshuffled.take(at) + now + mine + unshuffled.drop(at + 1), at)
        else { val left = rest.map { it.uid }.toSet(); ahead(mine + unshuffled.filter { it.uid in left }) }
    }
    fun enqueue(items: List<Item>, next: Boolean) {
        if (queue.isEmpty()) return play(items)
        ready()
        val at = index + 1 + if (next) 0 else picked.size; val list = items.fresh(manual = true)
        queue = queue.toMutableList().apply { addAll(at, list) }
        player.addMediaItems(at, list.map(::media)); save()
    }
    /** Takes out what the settings now exclude. If that is what's playing, the next song starts, or the music stops. */
    fun sweep() {
        if (current == null) return; for (n in queue.indices.reversed()) if (n != index && !Asian.shows(queue[n])) removeAt(n)
        if (current?.let(Asian::shows) == false) { if (queue.size == 1) clear() else { if (index == queue.lastIndex) player.seekTo(0, 0L); val bad = queue.indexOfFirst { !Asian.shows(it) }; if (bad >= 0) removeAt(bad) } }
    }
    /** Takes out everything after the song that plays. */
    fun clearNext() { unshuffled = queue.take(index + 1); ahead(emptyList()) }
    fun clearPicked() = ahead(queue.drop(index + 1).filter { !it.manual })
    fun removeAt(i: Int) {
        val gone = queue.getOrNull(i) ?: return
        queue = queue.toMutableList().apply { removeAt(i) }
        unshuffled = unshuffled.filter { it.uid != gone.uid }
        player.removeMediaItem(i); index = player.currentMediaItemIndex; save()
    }
    fun move(from: Int, to: Int) {
        if (from !in queue.indices || to !in queue.indices) return
        val list = queue.toMutableList().apply { add(to, removeAt(from)) }
        // A song dropped among your picks becomes one; a pick dropped further down stops being one.
        fun mine(n: Int) = list.getOrNull(n)?.manual == true
        if (to > index) list[to] = list[to].copy(manual = mine(to + 1) || (list[to].manual && (to == index + 1 || mine(to - 1))))
        queue = list
        player.moveMediaItem(from, to); index = player.currentMediaItemIndex; save()
    }
    fun liked(id: String, on: Boolean) { queue = queue.map { if (it.id == id) it.copy(liked = on) else it }; save() }

    /** Minutes until the music stops; 0 means at the end of this song, null turns it off. */
    fun sleep(minutes: Int?) {
        sleepJob?.cancel(); sleepAfterSong = minutes == 0
        sleepAt = minutes?.takeIf { it > 0 }?.let { System.currentTimeMillis() + it * 60_000L }
        if (sleepAt != null) sleepJob = scope.launch { delay(minutes!! * 60_000L); player.pause(); sleepAt = null }
        grow()
    }
    fun clear() { sleep(null); endFade(); queue = emptyList(); unshuffled = emptyList(); index = 0; player.stop(); player.clearMediaItems(); reported = null }

    /** The music stops, but the queue stays saved for when this person comes back. [swap] takes their storage away. */
    internal fun leave(swap: () -> Unit) { player.pause(); if (queue.isNotEmpty()) save(); swap(); clear(); source = ""; error = null; shuffle = false; player.repeatMode = Player.REPEAT_MODE_OFF }

    /** Keeps the 500 songs around the one that plays. */
    private fun save() {
        val from = (index - 100).coerceAtLeast(0)
        Store.put("queue", JSONObject().put("items", JSONArray(queue.drop(from).take(500).map { it.json() })).put("index", index - from)
            .put("ms", player.currentPosition).put("source", source).toString())
        report()
    }
    internal fun restore() {
        val o = Store.get("queue")?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return
        val items = o.optJSONArray("items").objs().map(Item::saved)
        if (items.isEmpty()) return
        val list = items.fresh(); ready(); queue = list; unshuffled = list; index = o.optInt("index").coerceIn(items.indices); built = Store.rate; source = o.optString("source")
        player.setMediaItems(list.map(::media), index, o.optLong("ms"))
    }
}
