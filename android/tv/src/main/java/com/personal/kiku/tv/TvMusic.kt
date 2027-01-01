package com.personal.kiku.tv

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.input.key.*
import com.personal.kiku.*

/** The music section of a TV app. Make one per app, show [Section] as its music tab and [Page] for each [Place], and draw [Windows] on top of everything. */
class TvMusic(val kit: Kit) : Shell {
    override val scope get() = kit.scope
    override fun say(text: String) = kit.say(text)
    override fun open(i: Item) { if (i.type in listOf("MusicAlbum", "MusicArtist", "Playlist", "Liked")) Store.seen(i); kit.go(Place("Detail", i)) }

    /** What is asked on top of the page: a list to choose from, a name or a yes. */
    private var window by mutableStateOf<(@Composable (close: () -> Unit) -> Unit)?>(null)
    fun close() { window = null }
    private fun show(w: @Composable (close: () -> Unit) -> Unit) { window = w }
    /** Only closes what it was given, so a window opened from another one stays. */
    @Composable fun Windows() { window?.let { w -> w { if (window === w) window = null } } }

    fun choose(title: String, options: List<Pair<String, () -> Unit>>, at: Int = -1) = show { close -> kit.Choose(title, options, at, close) }
    override fun choosePlaylist(songs: List<Item>) {
        if (songs.isEmpty()) return say("Nothing to add")
        tryTo {
            val all = Api.items("Playlist", "DateCreated", true, 300)
            choose("Add to playlist", listOf("New playlist…" to { newPlaylist(songs) }) + all.map { p -> p.name to { tryTo { say(putIn(p, songs)) } } })
        }
    }
    fun newPlaylist(songs: List<Item> = emptyList()) = show { close -> kit.Type("New playlist", "Name", "", "Create", close) { t ->
        val n = t.trim(); if (n.isNotEmpty()) { close(); tryTo { val id = Api.createPlaylist(n, songs.map { it.id }); Likes.changed(); if (songs.isEmpty()) open(Item(id, n, "Playlist")) else say("Added to $n") } } } }
    override fun chooseSleep() {
        val on = Connect.remote != null || Playback.sleepAt != null || Playback.sleepAfterSong
        choose("Stop the music in", SLEEPS.map { (t, m) -> t to { Deck.sleep(m); say(if (m == 0) "The music stops after this song" else "The music stops in $t") } } + if (on) listOf("Turn off timer" to { Deck.sleep(null) }) else emptyList())
    }
    /** Where the music plays. Another device's volume is changed from here too. */
    fun devices(): Unit = show { close ->
        androidx.compose.runtime.DisposableEffect(Unit) { Connect.choosing = true; onDispose { Connect.choosing = false } }
        val away = Connect.remote; val v = away?.volume
        val list = listOf("This TV" to { Connect.moveTo(null) }) + Connect.others.map { d -> d.name + (d.item?.let { (if (d.playing) ", playing " else ", paused on ") + it.name } ?: "") to { Connect.moveTo(d) } } +
            if (v != null) listOf("Turn ${away.name} up (now $v%)" to { Connect.volume(v + 10); devices() }, "Turn ${away.name} down" to { Connect.volume(v - 10); devices() }) else emptyList()
        kit.Choose(if (Connect.others.isEmpty()) "Open Kiku on another device to see it here" else "Where the music plays", list, Connect.others.indexOfFirst { it.id == away?.id } + 1, close)
    }

    /** The song in the queue or a playlist that ▲ and ▼ are moving, by its key there. */
    internal var moving by mutableStateOf<Any?>(null)

    /** [move] starts moving this song, where its list can be put in another order. */
    fun menu(i: Item, list: Item? = null, uid: Long? = null, move: (() -> Unit)? = null) {
        val first = if (i.type == "Audio") (if (uid == null) listOf(Act("play", "Play") { play(listOf(i), from = i.album) }) else emptyList()) else listOf(Act("play", "Play") { all(i) }, Act("shuffle", "Shuffle") { all(i, true) })
        val page = if (i.type == "Audio") emptyList() else listOf(Act("open", "Open its page") { open(i) })
        val edit = if (i.type != "Playlist") emptyList() else listOf(Act("rename", "Rename") { rename(i) }, Act("delete", "Delete playlist", danger = true) { delete(i) })
        val order = listOfNotNull(move?.let { Act("move", "Move") { it(); say("▲ ▼ moves it, OK puts it down") } })
        kit.menu(i.name, tagged(i), picture(i, 240), first + page + order + acts(i, list, uid) + edit + kit.extra(i))
    }
    private fun rename(i: Item) = show { close -> kit.Type("Rename playlist", "Name", i.name, "Save", close) { t -> val n = t.trim(); if (n.isNotEmpty()) { close(); if (n != i.name) tryTo("Renamed to $n") { Api.renamePlaylist(i.id, n); Likes.changed() } } } }
    private fun delete(i: Item) = show { close -> kit.Sure("Delete “${i.name}”?", "This removes the playlist from your server for good. The songs stay.", "Delete playlist", close) {
        close(); tryTo("Playlist deleted") { Api.deletePlaylist(i.id); Store.forget(i.id); gone = i.id; Likes.changed() } } }
    /** The playlist that was just deleted: its page closes. */
    internal var gone by mutableStateOf<String?>(null)

    /** Plays a list and opens the player. Playlists can hold videos too, which are left out. */
    fun play(items: List<Item>, at: Int = 0, from: String = "", shuffled: Boolean = false) {
        val songs = items.filter { it.type == "Audio" }; if (songs.isEmpty()) return say("Nothing to play here")
        Deck.play(songs, songs.indexOf(items.getOrNull(at)).coerceAtLeast(0), from, shuffled); kit.go(PLAYER)
    }
    fun all(i: Item, shuffled: Boolean = false) = tryTo { play(Api.tracksOf(i), from = i.name, shuffled = shuffled) }

    /** Keeps lists, hearts and filters up to date. Goes around everything, once. */
    @Composable fun Watch() {
        LaunchedEffect(Store.token, Store.moves) { if (Store.token != null) { Api.connect(); Asian.run(); runCatching { Likes.check(Playback.queue.drop((Playback.index - 5).coerceAtLeast(0)).take(100)) } } }
        LaunchedEffect(Asian.changes) { if (Asian.changes > 0) Likes.changed() }
        LaunchedEffect(Connect.remote != null, Deck.current?.id) { if (Connect.remote != null) Deck.current?.let { runCatching { Likes.check(listOf(it)) } } }
        LaunchedEffect(Playback.error) { Playback.error?.let { say(it); Playback.error = null } }
        LaunchedEffect(Connect.error) { Connect.error?.let { say(it); Connect.error = null } }
    }
}

internal fun picture(i: Item, px: Int) = Api.image(i.imageId, px, i.tag)

/** A row that can be moved. While [on], ▲ and ▼ move it and OK, Back, ◀ or ▶ put it down. */
@Composable internal fun Movable(on: Boolean, by: (Int) -> Unit, drop: () -> Unit, row: @Composable (FocusRequester) -> Unit) {
    val focus = remember { FocusRequester() }
    BackHandler(on, drop)
    // The menu it was chosen from had the focus.
    LaunchedEffect(on) { if (on) runCatching { focus.requestFocus() } }
    Box(Modifier.onPreviewKeyEvent { e ->
        if (!on) return@onPreviewKeyEvent false
        val down = e.type == KeyEventType.KeyDown
        when (e.key) {
            Key.DirectionUp -> if (down) by(-1)
            Key.DirectionDown -> if (down) by(1)
            Key.DirectionLeft, Key.DirectionRight -> if (down) drop()
            // On the way up, so that the row doesn't take the same press as a click.
            Key.DirectionCenter, Key.Enter, Key.NumPadEnter -> if (!down) drop()
            else -> return@onPreviewKeyEvent false
        }
        true
    }) { row(focus) }
}

/** What a page has so far. [failed] is true when the newest try didn't reach the server. */
internal class Got<T>(val value: T?, val failed: Boolean, val fresh: Boolean, val retry: () -> Unit)
/** Shows what was kept from last time, then the server's own answer. The first key says what it is about; another one only loads it again. */
@Composable internal fun <T> fetched(vararg keys: Any?, block: suspend (part: (T) -> Unit) -> T): Got<T> {
    var tries by androidx.compose.runtime.remember { androidx.compose.runtime.mutableIntStateOf(0) }
    var got by androidx.compose.runtime.remember(keys.firstOrNull()) { mutableStateOf(Triple<T?, Boolean, Boolean>(null, false, false)) }
    LaunchedEffect(tries, *keys) {
        if (tries > 0) Api.connect()
        if (got.first == null) try { got = Triple(kotlinx.coroutines.withContext(Pages.Only()) { block {} }, false, false) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) {}
        val empty = got.first == null
        got = try { Triple(block { if (empty) got = Triple(it, false, false) }, false, true) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { Triple(got.first, true, false) }
    }
    return Got(got.first, got.second, got.third) { tries++ }
}
/** Who an artist is, or null while it isn't known. */
@Composable internal fun about(id: String?) = produceState<About?>(null, id) { value = null; if (id != null) { value = About.kept(id); runCatching { About.of(id) }.onSuccess { value = it } } }.value
