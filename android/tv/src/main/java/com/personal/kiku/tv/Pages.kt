package com.personal.kiku.tv

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.background
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.personal.kiku.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val SORTS = listOf("Recents", "Recently added", "A to Z", "Artist", "Most played")
fun clock(ms: Long): String { val s = (ms / 1000).coerceAtLeast(0); return if (s >= 3600) "%d:%02d:%02d".format(s / 3600, s / 60 % 60, s % 60) else "%d:%02d".format(s / 60, s % 60) }
private fun long(ms: Long) = (ms / 60_000).let { if (it >= 60) "${it / 60} h ${it % 60} min" else "$it min" }

/** The music tab: what suits you now, then the whole library. A change of [toTop] scrolls back up. */
@Composable fun TvMusic.Section(modifier: Modifier = Modifier, toTop: Int = 0) {
    var kind by rememberSaveable { mutableStateOf("For you") }; var sort by rememberSaveable { mutableStateOf("Recently added") }
    Column(modifier.fillMaxSize().padding(horizontal = 28.dp)) {
        Row(Modifier.padding(vertical = 7.dp).then(kit.buttons()), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            kit.Heading("Music", null, Modifier.padding(top = 10.dp)); Spacer(Modifier.weight(1f))
            listOf("For you", "Albums", "Artists", "Playlists", "Songs", "Genres").forEach { k -> kit.Pill(k, null, false, k == kind, Modifier, null) { kind = k } }
            if (kind in listOf("Albums", "Songs")) kit.Pill(sort, Icons.AutoMirrored.Filled.Sort, false, false, Modifier, null) { choose("Sort by", SORTS.map { s -> s to { sort = s } }, SORTS.indexOf(sort)) }
            if (kind == "Playlists") kit.Pill("New", Icons.Default.Add, false, false, Modifier, null) { newPlaylist() }
        }
        key(kind) { when (kind) { "For you" -> ForYou(toTop); "Genres" -> Genres(toTop); else -> Library(kind, if (kind == "Albums" || kind == "Songs") sort else "A to Z", toTop) } }
    }
}

@Composable private fun TvMusic.Tile(i: Item, width: Int = 130) = kit.Card(i.name, when (i.type) { "MusicArtist" -> null; "MusicAlbum" -> i.artist; else -> tagged(i) }, picture(i, 480), width.dp, { menu(i) }) { open(i) }
@Composable private fun TvMusic.Shelf(title: String, items: List<Item>) { if (items.isEmpty()) return
    Column(Modifier.padding(bottom = 18.dp)) { kit.Heading(title, null, Modifier.padding(start = 4.dp))
        LazyRow(kit.wide(28.dp).then(kit.cards()), horizontalArrangement = Arrangement.spacedBy(14.dp), contentPadding = PaddingValues(horizontal = 34.dp, vertical = 8.dp)) { items(items, key = { it.type + it.id }) { Tile(it) } } } }

@Composable private fun TvMusic.ForYou(toTop: Int) {
    val got = fetched("home", Likes.version, Store.moves) { homeData() }; val d = got.value ?: return if (got.failed) kit.Failed("Can't reach your server.", got.retry) else kit.Wait()
    // Worked out once a day, and only after the page itself has arrived.
    LaunchedEffect(got.fresh, Likes.version) { if (got.fresh) try { Mixes.refresh() } catch (e: CancellationException) { throw e } catch (_: Exception) {} }
    val state = rememberLazyListState(); Up(toTop) { state.scrollToItem(0) }
    val recent = (Asian.keep(Store.recents).filter { it.type != "Liked" && it.type != "Audio" }.map { r -> d.lists.find { it.id == r.id } ?: r } + d.recent).distinctBy { it.id }
    LazyColumn(kit.appear(), state, PaddingValues(top = 6.dp, bottom = 40.dp)) {
        item { Shelf("Jump back in", listOf(LIKED) + recent.take(16)) }
        item { Shelf("Made for you", Mixes.list + d.made) }
        item { Shelf("Your playlists", d.lists) }
        item { Shelf("New on your server", d.added) }
        item { Shelf("Your top artists", d.artists) }
    }
}
@Composable private fun Up(toTop: Int, go: suspend () -> Unit) { val at = remember { toTop }; LaunchedEffect(toTop) { if (toTop != at) go() } }
@Composable private fun TvMusic.Grid(items: List<Item>, state: LazyGridState) = LazyVerticalGrid(GridCells.Adaptive(132.dp), kit.appear(), state, PaddingValues(8.dp, 12.dp, 8.dp, 40.dp), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) { items(items, key = { it.id }) { Tile(it, 132) } }

@Composable private fun TvMusic.Genres(toTop: Int) {
    val got = fetched("genres", Likes.version) { Api.genres() }; val l = got.value ?: return if (got.failed) kit.Failed("Can't reach your server.", got.retry) else kit.Wait()
    if (l.isEmpty()) return kit.Note("Your songs have no genres yet.")
    val state = rememberLazyGridState(); Up(toTop) { state.scrollToItem(0) }; Grid(l, state)
}
/** One kind of thing in one order. More loads as you get near the end. */
@Composable private fun TvMusic.Library(kind: String, sort: String, toTop: Int) {
    val list = remember(sort) { mutableStateListOf<Item>() }; var start by remember(sort) { mutableIntStateOf(0) }; var more by remember(sort) { mutableStateOf(true) }; var failed by remember(sort) { mutableStateOf(false) }; var tries by remember { mutableIntStateOf(0) }
    val step = if (kind == "Artists") ARTISTS else 100
    fun fill(l: List<Item>) { val new = Asian.keep(l).distinctBy { it.id }; if (list.toList() != new) { list.clear(); list.addAll(new) } }
    LaunchedEffect(sort, Likes.version, tries) {
        if (tries > 0) Api.connect(); failed = false
        if (list.isEmpty()) try { fill(withContext(Pages.Only()) { libraryPage(kind, sort, null, 0, step) }) } catch (e: CancellationException) { throw e } catch (_: Exception) {}
        val most = start.coerceAtLeast(step)
        try { val got = libraryPage(kind, sort, null, 0, most); fill(got); start = most; more = got.size >= most } catch (e: CancellationException) { throw e } catch (_: Exception) { failed = true; more = false }
    }
    val grid = rememberLazyGridState(); val rows = rememberLazyListState(); Up(toTop) { grid.scrollToItem(0); rows.scrollToItem(0) }
    val near by remember { derivedStateOf { maxOf(grid.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0, rows.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0) >= list.size - 40 } }
    LaunchedEffect(list, near, start) { if (near && more && start > 0) try { val got = libraryPage(kind, sort, null, start, step); val seen = list.mapTo(HashSet()) { it.id }; list.addAll(Asian.keep(got).filter { seen.add(it.id) }); more = got.size >= step; start += step } catch (e: CancellationException) { throw e } catch (_: Exception) { more = false } }
    val shown = (if (kind == "Playlists") listOf(LIKED) else emptyList()) + list
    when {
        shown.isEmpty() -> if (failed) kit.Failed("Can't reach your server.") { tries++ } else if (more) kit.Wait() else kit.Note("No music in the library yet.")
        kind == "Songs" -> LazyColumn(kit.appear(), rows, PaddingValues(start = 6.dp, end = 6.dp, top = 6.dp, bottom = 40.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { items(shown.size, key = { shown[it].id }) { n -> Song(shown[n], "${n + 1}", listOf(shown[n].artist, shown[n].album).filter { it.isNotEmpty() }.joinToString(" · ")) { play(shown, n, "All songs") } } }
        else -> Grid(shown, grid)
    }
}

@Composable internal fun TvMusic.Song(s: Item, number: String, detail: String?, list: Item? = null, focus: FocusRequester? = null, held: Boolean = false, move: (() -> Unit)? = null, click: () -> Unit) { val now = Deck.current?.id == s.id; val lit = now || held; val ink = if (lit) kit.onChosen else kit.ink; val sub = if (lit) kit.onChosen else kit.sub
    kit.Press(click, Modifier.fillMaxWidth(), RoundedCornerShape(12.dp), if (lit) kit.chosen else Color.Transparent, focus, { menu(s, list, move = move) }) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.width(38.dp)) { if (held) Icon(Icons.Default.SwapVert, "Moving", Modifier.size(18.dp), kit.onChosen) else if (now) kit.Bars(Deck.playing) else Text(number, style = kit.small) }
            Column(Modifier.weight(1f)) { Text(s.name, style = kit.label, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis); if (!detail.isNullOrBlank()) Text(detail, style = kit.small, color = sub, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            if (Likes.on(s)) Icon(Icons.Default.Favorite, "Liked", Modifier.padding(end = 10.dp).size(14.dp), if (lit) kit.onChosen else kit.accent)
            if (s.durationMs > 0) Text(clock(s.durationMs), style = kit.small, color = sub) } } }

@Composable internal fun TvMusic.Art(i: Item?, px: Int, modifier: Modifier) = Box(modifier.background(kit.high), Alignment.Center) {
    Icon(when (i?.type) { "Liked" -> Icons.Default.Favorite; "Mix" -> Icons.Default.AutoAwesome; "MusicArtist" -> Icons.Default.Person; else -> Icons.Default.MusicNote }, null, Modifier.fillMaxSize(.34f), kit.sub)
    i?.let { picture(it, px) }?.let { AsyncImage(it, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop) } }

@Composable fun TvMusic.Page(p: Place) = when (p.kind) { "Player" -> Player(); "About" -> AboutPage(p.item!!); else -> Detail(p.item!!) }

/** An album, artist, playlist, mix, genre or Liked Songs. */
@Composable private fun TvMusic.Detail(start: Item) {
    val got = fetched(start.id, if (start.type == "Mix") 0 else Likes.version) { part -> detail(start, part) }
    // Until the songs arrive, the page already shows the cover and name you chose.
    val d = got.value ?: Detail(start, emptyList(), ready = false, whole = false); val i = d.item; val artist = i.type == "MusicArtist"; val album = i.type == "MusicAlbum"; val real = i.type !in listOf("Liked", "Mix", "MusicGenre", "Genre")
    val showing = kit.showing(); LaunchedEffect(gone, showing) { if (showing && gone == start.id) { gone = null; kit.back() } }
    val first = remember { FocusRequester() }; var all by rememberSaveable { mutableStateOf(false) }; val who = if (artist) about(i.id) else null
    if (got.value == null && got.failed) return Box(Modifier.fillMaxSize().then(kit.page(null))) { kit.Failed("Can't reach your server.", got.retry) }
    // A playlist's own order can be changed: what you see moves at once, the server hears when you put the song down.
    var order by remember { mutableStateOf<List<Item>?>(null) }
    val listed = order ?: d.songs
    LaunchedEffect(d.songs) { if (moving == null) order = null }
    val keys = remember(listed) { val seen = HashMap<String, Int>(); listed.map { s -> (s.entryId ?: s.id).let { k -> "$k/${seen.merge(k, 1, Int::plus)}" } } }
    val state = rememberLazyListState(); val scope = rememberCoroutineScope()
    fun move(key: String, by: Int) { val n = keys.indexOf(key); val to = n + by
        if (n >= 0 && to in listed.indices) { order = listed.toMutableList().apply { add(to, removeAt(n)) }; scope.launch { state.animateScrollToItem((to - 2).coerceAtLeast(0)) } } }
    fun drop(s: Item) { moving = null; val now = order?.map { it.id } ?: return
        if (now == d.songs.map { it.id }) { order = null; return }
        tryTo { try {
            val whole = Api.playlistTracks(i.id, true); val from = whole.indexOfFirst { it.id == s.id }
            if (whole.count { it.id == s.id } > 1) { order = null; say(TWICE) } else if (from >= 0) { Api.movePlaylistItem(i.id, whole[from].entryId ?: s.id, placeIn(whole.map { it.id }, now, now.indexOf(s.id))); Likes.changed() }
        } catch (e: Exception) { order = null; throw e } } }
    val songs = if (artist && !all) listed.take(5) else listed; val time = d.songs.sumOf { it.durationMs }
    Box(Modifier.fillMaxSize().then(kit.appear()).then(kit.page(first))) { LazyColumn(state = state, contentPadding = PaddingValues(start = 44.dp, end = 44.dp, top = 32.dp, bottom = 40.dp)) {
        item { Row(kit.top().padding(bottom = 22.dp)) {
            Art(if (i.imageId == null) d.songs.firstOrNull()?.takeIf { i.type == "Playlist" } ?: i else i, 480, Modifier.size(190.dp).clip(if (artist) CircleShape else RoundedCornerShape(14.dp))); Spacer(Modifier.width(26.dp))
            Column(Modifier.weight(1f)) {
                Text(when (i.type) { "MusicAlbum" -> "Album"; "MusicArtist" -> "Artist"; "MusicGenre", "Genre" -> "Genre"; "Mix" -> "Mix"; else -> "Playlist" }, style = kit.small)
                Text(i.name, style = kit.big.copy(fontSize = 34.sp, lineHeight = 38.sp), maxLines = 2, overflow = TextOverflow.Ellipsis)
                val plays = d.songs.sumOf { it.plays }
                Text(if (!d.ready) " " else (if (artist) listOf("${d.albums.size} ${if (d.albums.size == 1) "album" else "albums"}", tally(d.songs.size), if (plays > 0) "played $plays times" else "") else listOf(i.artist, if (album) i.released.orEmpty() else "", tally(d.songs.size), if (time > 0) long(time) else "")).filter { it.isNotEmpty() }.joinToString(" · "), Modifier.padding(top = 6.dp), style = kit.small)
                if (who != null) Text(who.words.replace("\n\n", " "), Modifier.padding(top = 10.dp).widthIn(max = 640.dp), style = kit.text, maxLines = 3, overflow = TextOverflow.Ellipsis)
                Row(Modifier.padding(top = 18.dp).then(kit.buttons()), Arrangement.spacedBy(12.dp)) {
                    kit.Pill("Play", Icons.Default.PlayArrow, true, false, Modifier, first) { if (d.ready) play(d.songs, from = i.name) else all(i) }
                    kit.Pill("Shuffle", Icons.Default.Shuffle, false, false, Modifier, null) { if (d.ready) play(d.songs, from = i.name, shuffled = true) else all(i, true) }
                    if (real && i.type != "Playlist") { val on = Likes.on(i); kit.Pill(if (artist) (if (on) "Following" else "Follow") else if (on) "Saved" else "Save", if (on) Icons.Default.Favorite else Icons.Default.FavoriteBorder, false, on, Modifier, null) { tryTo { say(Likes.flip(i)) } } }
                    if (artist) kit.Pill("Mix", Icons.Default.AutoAwesome, false, false, Modifier, null) { mix(i) }
                    if (who != null) kit.Pill("About", Icons.Default.Info, false, false, Modifier, null) { kit.go(Place("About", i)) }
                    kit.Pill("More", Icons.Default.MoreHoriz, false, false, Modifier, null) { menu(i) } } } } }
        if (!d.ready) item { Text("Loading…", style = kit.small) } else if (d.songs.isEmpty()) item { Text(if (i.type == "Playlist") "No songs yet. Hold OK on a song and choose Add to playlist." else if (i.type == "Liked") "No liked songs yet. Hold OK on a song to like it." else "No songs here.", style = kit.text) }
        items(songs.size, key = { keys[it] }) { n -> val s = songs[n]; val key = keys[n]; Column {
            if (album && (d.songs.lastOrNull()?.disc ?: 1) > 1 && (n == 0 || songs[n - 1].disc != s.disc)) Text("Disc ${s.disc}", Modifier.padding(14.dp, 8.dp), style = kit.small)
            val number = "${if (album && s.track > 0) s.track else n + 1}"; val detail = if (album) s.artist.takeIf { it != i.artist } else if (artist) s.album else listOf(s.artist, s.album).filter { it.isNotEmpty() }.joinToString(" · ")
            if (i.type != "Playlist") Song(s, number, detail) { play(listed, n, i.name) }
            else { val held = moving == key; Movable(held, { move(key, it) }, { drop(s) }) { focus -> Song(s, number, detail, i, focus, held, { moving = key }.takeIf { d.ready && s.entryId != null }) { play(listed, n, i.name) } } } } }
        if (artist && d.songs.size > 5) item { Box(Modifier.padding(14.dp, 8.dp)) { kit.Pill(if (all) "Show fewer" else "Show all ${d.songs.size} songs", null, false, false, Modifier, null) { all = !all } } }
        item { Spacer(Modifier.height(20.dp)); Shelf(if (album) "More by ${i.main}" else "Albums", d.albums.map { it.copy(artist = it.year?.toString() ?: "") }) }
        item { Shelf("Similar in your library", d.similar) }
    } }
}

/** The whole story of an artist. Each part can be reached with the remote, so it scrolls. */
@Composable private fun TvMusic.AboutPage(i: Item) { val who = about(i.id); val first = remember { FocusRequester() }
    Row(Modifier.fillMaxSize().then(kit.appear()).then(kit.page(first)).padding(horizontal = 44.dp), Arrangement.spacedBy(30.dp)) {
        Art(i, 1000, Modifier.padding(top = 32.dp).size(260.dp).clip(RoundedCornerShape(kit.radius)))
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(top = 32.dp, bottom = 40.dp, start = 6.dp, end = 6.dp)) {
            item { Text(i.name, Modifier.padding(bottom = 10.dp), style = kit.big) }
            val parts = who?.words?.split("\n\n").orEmpty() + listOfNotNull(who?.source)
            items(parts.size) { n -> kit.Press({}, Modifier.fillMaxWidth(), RoundedCornerShape(12.dp), Color.Transparent, first.takeIf { n == 0 }, null) { Text(parts[n], Modifier.padding(12.dp, 8.dp), style = if (n == parts.lastIndex && who?.source != null) kit.small else kit.text.copy(fontSize = 17.sp, lineHeight = 25.sp)) } }
        } } }
