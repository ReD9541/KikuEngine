package com.personal.kiku

import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay

/** What pages are made of, without how they look. RedHUD on the tablet builds its Music page from this folder too, so nothing in here may use Kiku's own screens. */
val LIKED = Item("liked", "Liked Songs", "Liked")
val SAVED = Item("saved", "Downloaded songs", "Saved")
const val ARTISTS = 3000
fun tally(n: Int) = if (n == 1) "1 song" else "$n songs"
fun size(bytes: Long) = if (bytes >= 1_000_000_000) "%.1f GB".format(bytes / 1e9) else "${(bytes / 1_000_000).coerceAtLeast(if (bytes > 0) 1 else 0)} MB"
/** Waits for a pause in the typing, except when only looking up what the phone kept. */
suspend fun typed() { if (currentCoroutineContext()[Pages.Only] == null) delay(300) }

data class HomeData(val made: List<Item>, val recent: List<Item>, val added: List<Item>, val artists: List<Item>, val lists: List<Item>)
/** Everything on Home, with [added] of the newest albums. */
suspend fun homeData(added: Int = 16): HomeData = coroutineScope {
    val recent = async { Api.items("Audio", "DatePlayed", true, 60, filters = "IsPlayed") }; val top = async { Api.items("Audio", "PlayCount", true, 200, filters = "IsPlayed") }
    val fresh = async { Api.items("MusicAlbum", "DateCreated", true, added) }; val lists = async { Api.items("Playlist", limit = 20) }
    val played = recent.await().filter { it.albumId != null }.distinctBy { it.albumId }.map { it.copy(id = it.albumId!!, name = it.album, type = "MusicAlbum") }
    val best = top.await().filter { it.artistId != null }.groupBy { it.artistId!! }.entries.sortedByDescending { e -> e.value.sumOf { it.plays } }.map { it.key }.take(12)
    val artists = Asian.keep(runCatching { Api.byIds(best) }.getOrDefault(emptyList()))
    val made = listOfNotNull(played.lastOrNull()?.let { Item("forgotten", "Forgotten songs", "Mix", "Not played in a while", imageId = it.imageId, tag = it.tag) }, fresh.await().let { a -> a.getOrNull((System.currentTimeMillis() / 86_400_000 % a.size.coerceAtLeast(1)).toInt()) }?.let { Item("surprise", "Surprise mix", "Mix", "100 random songs", imageId = it.imageId, tag = it.tag) })
    HomeData(made, played, fresh.await(), artists, lists.await())
}

suspend fun find(s: String) = coroutineScope { listOf(async { Api.artists(s, 20) }, async { Api.items("MusicAlbum", limit = 30, search = s) }, async { Api.items("Playlist", limit = 20, search = s) }, async { Api.items("Audio", limit = 60, search = s) }).awaitAll() }

/** [ready] is false while the songs are still on their way, [whole] while the shelves below them are. */
data class Detail(val item: Item, val songs: List<Item>, val albums: List<Item> = emptyList(), val similar: List<Item> = emptyList(), val ready: Boolean = true, val whole: Boolean = true)
/** Everything on an album, artist, genre or playlist page. The songs are handed to [part] as soon as they're there, without waiting for the rest. */
suspend fun detail(start: Item, part: (Detail) -> Unit = {}): Detail = coroutineScope {
    val i = async { if (start.type in listOf("Liked", "Saved", "Mix")) start else try { Api.item(start.id) } catch (e: ApiError) { start } }
    when (start.type) {
        "MusicArtist" -> { val top = async { Api.items("Audio", "PlayCount,SortName", true, 500, artist = start.id) }; val al = async { Api.items("MusicAlbum", "ProductionYear,SortName", true, 60, albumArtist = start.id) }; val sim = async { runCatching { Api.similarArtists(start.id) }.getOrDefault(emptyList()) }
            val d = Detail(i.await(), top.await(), al.await(), whole = false); part(d); d.copy(similar = sim.await(), whole = true) }
        "MusicAlbum" -> { val songs = async { Api.tracksOf(start) }; val a = i.await(); val d = Detail(a, songs.await(), whole = false); part(d); d.copy(albums = a.artistId?.let { runCatching { Api.items("MusicAlbum", "ProductionYear,SortName", true, 20, albumArtist = it) }.getOrNull() }.orEmpty().filter { it.id != a.id }, whole = true) }
        "MusicGenre", "Genre" -> { val al = async { Api.genreAlbums(start.id) }; val d = Detail(i.await(), Api.items("Audio", "PlayCount,SortName", true, 300, genre = start.id), whole = false); part(d); d.copy(albums = al.await(), whole = true) }
        else -> { val songs = async { Api.tracksOf(start) }; val l = songs.await(); Detail(Mixes.fresh(i.await()), l) }
    }
}
