package com.personal.kiku

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch

/** What was liked, saved or followed since the lists were loaded, and when lists should load again. */
object Likes {
    private val now = mutableStateMapOf<String, Boolean>()
    /** Goes up whenever playlists or likes change. */
    var version by mutableIntStateOf(0); private set
    fun changed() { version++ }
    fun on(i: Item) = now[i.id] ?: i.liked
    internal fun reset() { now.clear() }
    suspend fun set(i: Item, on: Boolean) { Api.like(i.id, on); now[i.id] = on; Playback.liked(i.id, on); version++ }
    /** Turns it around, and gives what to tell you about it. */
    suspend fun flip(i: Item): String { val on = !on(i); set(i, on); return said(i, on) }
    fun said(i: Item, on: Boolean) = when (i.type) { "MusicArtist" -> if (on) "Following ${i.name}" else "Not following ${i.name} any more"; "Audio" -> if (on) "Added to Liked Songs" else "Removed from Liked Songs"; else -> if (on) "Saved" else "Removed from saved" }
    /** Likes every song of a playlist that isn't liked yet. If it stops halfway, doing it again carries on. */
    suspend fun all(p: Item, say: (String) -> Unit) {
        val l = Api.tracksOf(p, true).distinctBy { it.id }.filter { it.type == "Audio" && !on(it) }; if (l.isEmpty()) return say("All of these are in Liked Songs already.")
        say("Adding ${tally(l.size)} to Liked Songs…")
        try { for (some in l.chunked(8)) { coroutineScope { some.forEach { launch { Api.like(it.id, true) } } }; some.forEach { now[it.id] = true; Playback.liked(it.id, true) } } } finally { version++ }
        say("Added ${tally(l.size)} to Liked Songs"); runCatching { Downloads.syncLiked() }
    }
    /** The queue was kept with the hearts it had back then, and another device doesn't say, so the server is asked. */
    suspend fun check(l: List<Item>) { val ask = l.filter { it.id !in now }.map { it.id }.distinct(); Api.byIds(ask).forEach { if (it.id !in now) now[it.id] = it.liked } }
    /** The same for the queue and what was opened lately, once at the start. */
    suspend fun checkKept() { val kept = Deck.queue.drop((Deck.index - 5).coerceAtLeast(0)).take(100) + Store.recents.filter { it.type in listOf("Audio", "MusicAlbum", "MusicArtist", "Playlist") }; val l = Api.byIds(kept.map { it.id }.distinct()); l.forEach { if (it.type == "Audio" && it.id !in now) now[it.id] = it.liked }; Store.repaint(l) }
}

/** What menus need from the app around them. */
interface Shell {
    val scope: CoroutineScope
    fun say(text: String)
    /** Opens the page of an album, artist, playlist, mix or genre. */
    fun open(i: Item)
    /** Asks which playlist these songs should go in. */
    fun choosePlaylist(songs: List<Item>)
    fun chooseSleep()
}
/** Does something on the server and says how it went. It finishes even if you leave the page. */
fun Shell.tryTo(done: String? = null, block: suspend () -> Unit) { scope.launch {
    try { block(); done?.let(::say) } catch (e: CancellationException) { throw e } catch (e: ApiError) { say(e.message!!) } catch (e: java.io.IOException) { say("Can't reach your server.") } catch (e: Exception) { say(e.message ?: "Something went wrong") } } }

/** The message comes as soon as the server has it; the copy for offline can take a while, and is tried again at the next start. */
fun Shell.like(i: Item) = tryTo { say(Likes.flip(i)); if (i.type == "Audio" && Likes.on(i)) runCatching { Downloads.syncLiked() } }

/** Jellyfin takes out every copy of a song when one is removed, and moves the first. */
const val TWICE = "This song is in the playlist more than once, and Jellyfin would remove every copy."

/** Where the song now at [to] of [shown] goes in [all], the whole playlist, which can hold songs a setting hides. All are song ids. */
fun placeIn(all: List<String>, shown: List<String>, to: Int): Int {
    val rest = all - shown[to]
    return if (to > 0) rest.lastIndexOf(shown[to - 1]) + 1 else rest.indexOf(shown.getOrNull(1)).coerceAtLeast(0)
}

/** One line of a menu. [id] lets an app choose a picture for it. */
class Act(val id: String, val name: String, val on: Boolean = false, val danger: Boolean = false, val run: () -> Unit)

/** The album or artist a song or album belongs to, with what is known already; the page fills in the rest. */
fun Item.itsAlbum() = albumId?.let { Item(it, album, "MusicAlbum", artist, artistId, imageId = it.takeIf { a -> a == imageId }, tag = tag.takeIf { _ -> it == imageId }) }
fun Item.itsArtist() = artistId?.takeIf { type != "MusicArtist" }?.let { Item(it, main, "MusicArtist", imageId = it) }

/** Everything that can be done with a song, album, artist, playlist, mix or genre. [list] is the playlist a song was opened from, [uid] its place in the queue. A line added here shows up in every app that uses it. */
fun Shell.acts(i: Item, list: Item? = null, uid: Long? = null): List<Act> = buildList {
    val song = i.type == "Audio"; val real = i.type !in listOf("Liked", "Saved", "Mix"); val liked = Likes.on(i); val genre = i.type == "MusicGenre" || i.type == "Genre"
    if (real && !genre && i.type != "Playlist") add(Act("like", if (liked) (if (song) "Remove from Liked Songs" else if (i.type == "MusicArtist") "Stop following" else "Remove from saved") else if (song) "Add to Liked Songs" else if (i.type == "MusicArtist") "Follow" else "Save", liked) { like(i) })
    if (i.type == "Playlist") add(Act("like", "Add all to Liked Songs") { tryTo { Likes.all(i, ::say) } })
    add(Act("playlist", "Add to playlist") { tryTo { choosePlaylist(Api.tracksOf(i).filter { it.type == "Audio" }) } })
    // Jellyfin takes out every copy of a song when one is removed, so repeats are left alone.
    if (list != null && i.entryId != null) add(Act("remove", "Remove from this playlist") { tryTo { if (Api.playlistTracks(list.id).count { it.id == i.id } > 1) say(TWICE) else { Api.removeFromPlaylist(list.id, i.entryId); Likes.changed(); say("Removed from ${list.name}") } } })
    if (uid != null) { if (Deck.queue.indexOfFirst { it.uid == uid } > Deck.index) add(Act("remove", "Remove from queue") { Deck.queue.indexOfFirst { it.uid == uid }.takeIf { it > Deck.index }?.let(Deck::removeAt) }) }
    else { add(Act("next", "Play next") { tryTo("Playing next") { Deck.enqueue(Api.tracksOf(i).filter { it.type == "Audio" }, true) } }); add(Act("queue", "Add to queue") { tryTo("Added to queue") { Deck.enqueue(Api.tracksOf(i).filter { it.type == "Audio" }, false) } }) }
    if (Host.saves && !genre) { val saved = if (song) i.id in Downloads.songs else i.id in Downloads.lists || Downloads.of(i).isNotEmpty()
        add(Act("download", if (saved) "Remove download" else "Download", saved) { if (saved) { Downloads.drop(i); say("Download removed") } else tryTo("Downloading") { Downloads.add(Api.tracksOf(i), i) } }) }
    if (real) add(Act("mix", if (song) "Start a mix from this song" else "Start a mix from this") { mix(i) })
    if (song) i.itsAlbum()?.let { a -> add(Act("album", "Go to album") { open(a) }) }
    i.itsArtist()?.let { a -> add(Act("artist", "Go to artist") { open(a) }) }
    if (song && Deck.current?.id == i.id) add(Act("sleep", "Sleep timer") { chooseSleep() })
}
fun Shell.mix(i: Item) = tryTo { val l = (if (i.type == "MusicArtist") Api.artistMix(i.id) else Api.mix(i.id)).filter { it.type == "Audio" }; if (l.isEmpty()) say("Nothing found that goes with this.") else Deck.play(l, from = "${i.name} mix") }

/** Puts songs in a playlist, except those already in it, and gives what to tell you about it. */
suspend fun putIn(p: Item, songs: List<Item>): String {
    val had = Api.playlistTracks(p.id, true).mapTo(HashSet()) { it.id }; val new = songs.map { it.id }.distinct().filter { it !in had }; if (new.isEmpty()) return "Already in ${p.name}"
    Api.addToPlaylist(p.id, new); Likes.changed(); return "Added ${if (songs.size == 1) songs[0].name else tally(new.size)} to ${p.name}"
}

/** The sleep timer's choices: minutes, 0 for the end of the song, null for off. */
val SLEEPS = listOf<Pair<String, Int?>>("5 minutes" to 5, "15 minutes" to 15, "30 minutes" to 30, "45 minutes" to 45, "1 hour" to 60, "End of this song" to 0)

/** One music setting. A switch has two choices, on first. An app draws them its own way, and one added here shows up in every app that does. */
class Option(val id: String, val name: String, val about: String, val at: Int, val choices: List<Pair<String, () -> Unit>>)
/** The streaming qualities devices tell each other about. 0 is the original. */
val RATES = listOf(0, 320, 256, 160, 96)
private fun switch(id: String, name: String, about: String, on: Boolean, set: (Boolean) -> Unit) = Option(id, name, about, if (on) 0 else 1, listOf("On" to { set(true) }, "Off" to { set(false) }))
private fun <T> pick(id: String, name: String, about: String, now: T, of: List<T>, label: (T) -> String, set: (T) -> Unit) = (if (now in of) of else of + now).let { all -> Option(id, name, about, all.indexOf(now), all.map { label(it) to { set(it) } }) } // One set in an older version, or on another device, is offered too.
fun options(): List<Option> = buildList {
    add(pick("quality", "Streaming quality", "Starts with the next song", Store.homeKbps, RATES, { if (it == 0) "Original" else "$it kbps" }) { Store.useHome(it); Playback.refresh() })
    add(pick("crossfade", "Crossfade", "Songs overlap as one ends and the next begins", Store.crossfade, listOf(0, 2, 4, 6, 8, 12), { if (it == 0) "Off" else "$it s" }, Store::useCrossfade))
    add(switch("gapless", "Gapless playback", "Songs from the same album run straight on, without crossfade", Store.gapless, Store::useGapless))
    add(switch("level", "Normalise volume", "Loud songs play a little quieter, so all songs sound alike", Store.level) { Store.useLevel(it); Playback.applyLevel() })
    add(switch("endless", "Autoplay", "When your music runs out, similar songs follow", Store.endless) { Store.useEndless(it); if (it) Playback.grow() })
    add(switch("quiet", "Private session", "What you play isn't added to your history, and other devices can't see it", Store.quiet, Playback::quiet))
    if (Connect.joined) {
        add(switch("together", "Share stream", if (Store.together) "Joins what your other devices play" else "Plays its own music", Store.together, Connect::together))
        add(switch("shared", "Let other devices play here", "Your other devices can control the music on this one", Store.shared) { Store.useShared(it); Connect.redial() })
    }
    // Only an app that brings a list of explicit songs can hide them.
    if (Asian.marked.isNotEmpty()) add(switch("explicit", "Explicit songs", "Turn off to hide songs marked explicit", Asian.explicit, Asian::allow))
    add(switch("asian", "Exclude Asian songs", Asian.progress?.let { "Checking lyrics, $it%" } ?: "Hides songs sung in Japanese, Korean, Chinese and other Asian languages", Asian.on, Asian::set))
}

/** Which line is being sung, or -1. */
fun sung(lines: List<LyricLine>, ms: Long) = lines.indexOfLast { it.ms != null && it.ms!! <= ms + 150 }
