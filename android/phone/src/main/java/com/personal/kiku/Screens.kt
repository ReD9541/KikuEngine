package com.personal.kiku

import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.*
import androidx.compose.ui.layout.*
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*

val DockSpace = PaddingValues(bottom = 180.dp)

/** What a page has so far. [failed] is true when the newest try didn't reach the server, even if there is something older to show. */
class Loaded<T>(val value: T?, val failed: Boolean, val fresh: Boolean, val retry: () -> Unit)
/** Shows what the phone kept from last time, then the server's own answer. [block] can hand over the first part of a page before the rest is there. When what is shown isn't [mine], such as results for other words, it looks at what was kept again. */
@Composable fun <T> load(vararg keys: Any?, mine: (T) -> Boolean = { true }, block: suspend (part: (T) -> Unit) -> T): Loaded<T> {
    val ui = LocalUi.current; var tries by remember { mutableIntStateOf(0) }; var value by remember(keys.firstOrNull()) { mutableStateOf<T?>(null) }; var failed by remember { mutableStateOf(false) }; var fresh by remember(keys.firstOrNull()) { mutableStateOf(false) }
    LaunchedEffect(tries, *keys) {
        failed = false
        if (value.let { it == null || !mine(it) }) try { value = withContext(Pages.Only()) { block {} } } catch (e: CancellationException) { throw e } catch (_: Exception) {}
        val empty = value == null
        try { value = block { if (empty) value = it }; fresh = true } catch (e: CancellationException) { throw e } catch (e: Exception) { failed = true; if (e is java.io.IOException) ui.missed = true }
    }
    return Loaded(value, failed, fresh) { tries++ }
}
/** [mine] says whether something older still belongs on the page when the newest try failed; results for other words don't. */
@Composable fun <T> Loaded<T>.Show(wait: @Composable () -> Unit = { Ghosts() }, mine: (T) -> Boolean = { true }, content: @Composable (T) -> Unit) = when {
    value != null && (!failed || mine(value)) -> content(value)
    failed -> { val ui = LocalUi.current; Notice("Can't reach your server.", "Try again") { ui.run { Api.connect(); retry() } } }
    else -> wait()
}

@Composable fun ProfileButton() { val ui = LocalUi.current; Box(Modifier.size(48.dp).clip(CircleShape).clickable(onClickLabel = "Settings and account") { ui.push("Settings") }.semantics { contentDescription = "Settings and account" }, Alignment.Center) { Avatar() } }
@Composable fun TabTop(title: String, end: @Composable () -> Unit = {}) = Row(Modifier.statusBarsPadding().fillMaxWidth().padding(start = 8.dp, end = 4.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) { ProfileButton(); Text(title, Modifier.weight(1f).padding(start = 4.dp).semantics { heading() }, style = Title); end() }
@Composable fun SearchBox(value: String, set: (String) -> Unit, hint: String, modifier: Modifier = Modifier, focus: Boolean = false) {
    val f = remember { androidx.compose.ui.focus.FocusRequester() }; if (focus) LaunchedEffect(Unit) { f.requestFocus() }
    Row(modifier.fillMaxWidth().height(42.dp).clip(CircleShape).background(L.high).padding(start = 12.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Icon(Ic.search, null, Modifier.size(22.dp), L.sub)
        Box(Modifier.weight(1f), Alignment.CenterStart) { if (value.isEmpty()) Text(hint, style = Body, color = L.sub, maxLines = 1)
            BasicTextField(value, set, Modifier.fillMaxWidth().focusRequester(f).semantics { contentDescription = hint }, textStyle = Body, singleLine = true, cursorBrush = SolidColor(L.accent)) }
        if (value.isNotEmpty()) IconBtn(Ic.close, "Clear", L.sub, 20.dp) { set("") } else Spacer(Modifier.width(12.dp))
    }
}

@Composable fun HomeScreen() {
    val ui = LocalUi.current
    val home = load("home", ui.version) { homeData() }
    val d = home.value
    if (home.failed) return OfflineHome(home.retry)
    LazyColumn(Modifier.fillMaxSize(), contentPadding = DockSpace) {
        item { Row(Modifier.statusBarsPadding().padding(start = 8.dp, top = 8.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) { ProfileButton()
            LazyRow(contentPadding = PaddingValues(start = 4.dp, end = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { item { Chip("All", true) {} }; items(listOf("Playlists", "Albums", "Downloaded")) { Chip(it) { ui.library(it) } } } } }
        if (d == null) { item { HomeGhost() }; return@LazyColumn }
        val recent = (Asian.keep(Store.recents).filter { it.type != "Liked" && it.type != "Audio" }.map { r -> d.lists.find { it.id == r.id } ?: Mixes.fresh(r) } + d.recent).distinctBy { it.id }
        val tiles = (listOf(LIKED) + (recent.take(5) + d.lists + recent.drop(5) + d.added).distinctBy { it.id }).take(8)
        item { LaunchedEffect(home.fresh, tiles.map { it.id }) { if (home.fresh) Pages.ahead(tiles) }
             Column(Modifier.padding(horizontal = 16.dp, vertical = 6.dp), Arrangement.spacedBy(8.dp)) { tiles.chunked(2).forEach { two -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            two.forEach { i -> Row(Modifier.weight(1f).height(48.dp).clip(RoundedCornerShape(4.dp)).background(L.high).clickable { ui.open(i) }, verticalAlignment = Alignment.CenterVertically) { Cover(i, Modifier.size(48.dp), 180, 0.dp); Text(i.name, Modifier.padding(horizontal = 9.dp), style = Strong.copy(fontSize = 13.sp, lineHeight = 16.sp), maxLines = 2, overflow = TextOverflow.Ellipsis) } }
            if (two.size == 1) Spacer(Modifier.weight(1f)) } } } }
        item { LaunchedEffect(home.fresh, ui.version) { if (home.fresh) try { Mixes.refresh() } catch (e: java.io.IOException) {} }; key(Mixes.list.firstOrNull()?.id) { Shelf("Made for you", Mixes.list + d.made) } }
        item { Shelf("Recently played", recent.take(16), 112.dp) { ui.libSort = "Recents"; ui.library("") } }
        item { Shelf("New on your server", d.added) { ui.libSort = "Recently added"; ui.library("Albums") } }
        item { Shelf("Your top artists", d.artists, 112.dp) }
    }
}
@Composable private fun HomeGhost() { var on by remember { mutableStateOf(false) }; LaunchedEffect(Unit) { delay(180); on = true }
    if (on) Column(Modifier.semantics(true) { contentDescription = "Loading" }) { Column(Modifier.padding(16.dp, 6.dp), Arrangement.spacedBy(8.dp)) { repeat(4) { Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { repeat(2) { Box(Modifier.weight(1f).height(48.dp).clip(RoundedCornerShape(4.dp)).background(L.high)) } } } }; GhostShelf(); GhostShelf(112.dp) } }
@Composable fun OfflineHome(retry: () -> Unit) { val ui = LocalUi.current; val songs = Downloads.sorted()
    LazyColumn(Modifier.fillMaxSize(), contentPadding = DockSpace) {
        item { Row(Modifier.statusBarsPadding().padding(start = 8.dp, top = 8.dp, bottom = 12.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) { ProfileButton(); Chip("Downloaded", true) { ui.library("Downloaded") } } }
        item { Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().panel().padding(18.dp), Arrangement.spacedBy(14.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { Icon(Ic.offline, null); Column { Text("Can't reach your server", style = Heading.copy(fontSize = 18.sp)); Text("Your downloads still play. If you're away from home, check that Tailscale is on.", Modifier.padding(top = 5.dp), style = Small.copy(fontSize = 14.sp, lineHeight = 20.sp)) } }
            Pill("Try again", "solid") { ui.run { if (Api.connect()) retry() else ui.say("Still can't reach your server.") } } } }
        if (songs.isEmpty()) item { Notice("Songs you download show up here.") } else {
            item { Shelf("Ready to play", listOf(SAVED.copy(count = songs.size)) + Asian.keep(Downloads.lists.values.map { it.first }) + Downloads.albums()) }
            item { Spacer(Modifier.height(18.dp)) }
            itemsIndexed(songs.take(30)) { n, i -> SongRow(i, { Deck.play(songs, n, "Downloaded songs") }) }
        }
    } }

val GENRE = listOf(0xFFA8321F, 0xFF4A3AA8, 0xFF1D5F78, 0xFF8A5A12, 0xFF2F6B3C, 0xFF8C2A63, 0xFF4F5B66, 0xFFA83B48).map { Color(it) }
private val genreOrder = HashMap<String, Int>()
fun genreColor(name: String) = GENRE[genreOrder.getOrPut(name) { genreOrder.size } % GENRE.size]

@Composable fun SearchScreen() {
    val ui = LocalUi.current; var typing by rememberSaveable { mutableStateOf(false) }; var text by rememberSaveable { mutableStateOf("") }; var only by rememberSaveable { mutableStateOf("Top") }
    if (!typing) Column {
        TabTop("Search")
        Row(Modifier.padding(16.dp, 8.dp).fillMaxWidth().height(48.dp).clip(RoundedCornerShape(6.dp)).background(Color.White).then(if (L.light) Modifier.border(1.dp, L.track, RoundedCornerShape(6.dp)) else Modifier).clickable(role = Role.Button) { typing = true }.padding(horizontal = 12.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            Icon(Ic.search, null, Modifier.size(26.dp), Color(0xFF4A4A4A)); Text("What do you want to listen to?", style = Body.copy(fontWeight = FontWeight.SemiBold), color = Color(0xFF4A4A4A)) }
        load("genres", ui.version) { Api.genres() }.Show { g -> LazyVerticalGrid(GridCells.Fixed(2), contentPadding = PaddingValues(16.dp, 0.dp, 16.dp, 180.dp), horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item(span = { GridItemSpan(2) }) { Box(Modifier.offset(x = (-16).dp)) { H2("Browse your genres", 16.dp) } }
            items(g, key = { it.id }) { i -> val art by produceState<Item?>(null, i.id) { value = runCatching { Pages.keptOr { Api.items("MusicAlbum", genre = i.id, limit = 1).firstOrNull() } }.getOrNull() }
                Box(Modifier.height(96.dp).clip(RoundedCornerShape(6.dp)).background(genreColor(i.name)).clickable { ui.open(i) }) {
                    if (art != null) Cover(art, Modifier.align(Alignment.BottomEnd).offset(14.dp, 8.dp).rotate(24f).size(66.dp), 180, 4.dp)
                    Text(i.name, Modifier.padding(12.dp).fillMaxWidth(.75f), style = Title.copy(fontSize = 16.sp, letterSpacing = 0.sp), color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis) } }
        } }
    } else Column {
        androidx.activity.compose.BackHandler { typing = false; text = "" }
        Row(Modifier.statusBarsPadding().padding(start = 16.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically) { SearchBox(text, { text = it }, "What do you want to listen to?", Modifier.weight(1f), text.isEmpty()); TextButton({ typing = false; text = "" }) { Text("Cancel", style = Strong.copy(fontSize = 14.sp)) } }
        Chips { items(listOf("Top", "Songs", "Artists", "Albums", "Playlists")) { Chip(it, only == it) { only = it } } }
        if (text.isBlank()) { if (Asian.keep(Store.recents).isEmpty()) Notice("Search songs, artists, albums and playlists.") else LazyColumn(contentPadding = DockSpace) { item { H2("Recent searches", 10.dp, 17.sp) }
            items(Asian.keep(Store.recents).take(20), key = { it.id }) { i -> if (i.type == "Audio") SongRow(i, { Deck.play(listOf(i), 0, "Search") }, sub = tagged(i), trailing = { Row(Modifier.padding(end = 12.dp)) { SaveBtn(i, L.sub, 24.dp); IconBtn(Ic.close, "Forget ${i.name}", L.sub, 20.dp) { Store.forget(i.id) } } }) else Line(i.name, tagged(i), { Cover(i, Modifier.size(48.dp), 160) }, onLong = { ui.show(i) }, end = { IconBtn(Ic.close, "Forget ${i.name}", L.sub, 20.dp) { Store.forget(i.id) } }) { ui.open(i) } } } }
        else load("results", text, mine = { it.first == text }) { typed(); text to find(text.trim()) }.Show(mine = { it.first == text }) { (_, found) -> val (artists, albums, lists, songs) = found
            LazyColumn(contentPadding = DockSpace) {
                val rows = when (only) { "Songs" -> songs; "Artists" -> artists; "Albums" -> albums; "Playlists" -> lists; else -> artists.take(2) + songs.take(4) + albums.take(3) + lists.take(2) + songs.drop(4) + artists.drop(2) + albums.drop(3) + lists.drop(2) }
                if (rows.isEmpty()) item { Notice("Nothing matches “${text.trim()}”.") }
                items(rows, key = { it.type + it.id }) { i -> if (i.type == "Audio") SongRow(i, { Store.seen(i); Deck.play(songs, songs.indexOf(i), "Search") }, sub = tagged(i), trailing = { Row { SaveBtn(i, L.sub, 24.dp); IconBtn(Ic.more, "More for ${i.name}", L.sub) { ui.show(i) } } }) else Line(i.name, tagged(i), { Cover(i, Modifier.size(48.dp), 160) }, onLong = { ui.show(i) }) { ui.open(i) } }
            }
        }
    }
}

@Composable fun LibraryScreen() {
    val ui = LocalUi.current; val kind = ui.libKind; val sort = ui.libSort; var grid by rememberSaveable { mutableStateOf(false) }; var finding by rememberSaveable { mutableStateOf(false) }; var text by rememberSaveable { mutableStateOf("") }; val find = text.trim().ifEmpty { null }
    // What was there stays until the new list is ready, and then one fades into the other.
    var drawn by remember { mutableStateOf(Shelved(kind, sort, emptyList())) }
    LaunchedEffect(kind, sort) { if (drawn.kind != kind || drawn.sort != sort) drawn = Shelved(kind, sort, if (kind == "Downloaded") emptyList() else try { withContext(Pages.Only()) { libraryPage(kind, sort, null, 0, if (kind == "Artists") ARTISTS else 100) }.let(Asian::keep).distinctBy { it.id } } catch (e: CancellationException) { throw e } catch (_: Exception) { emptyList() }) }
    val chips = rememberLazyListState(); fun pick(k: String) { ui.libKind = k; chips.requestScrollToItem(0) }
    Column {
        TabTop("Library") { IconBtn(Ic.search, "Search your library", size = 26.dp) { finding = !finding; text = "" }; IconBtn(Ic.plus, "Create playlist", size = 28.dp) { ui.cover("NewPlaylist") } }
        if (finding) SearchBox(text, { text = it }, "Find in Library", Modifier.padding(16.dp, 6.dp), true)
        Chips(chips) { if (kind != "") item("clear") { Box(Modifier.animateItem().size(34.dp).clip(CircleShape).background(L.high).clickable(onClickLabel = "Clear filter") { pick("") }, Alignment.Center) { Icon(Ic.close, "Clear filter", Modifier.size(18.dp)) } }
            items(listOf("Playlists", "Artists", "Albums", "Songs", "Downloaded").sortedByDescending { it == kind }, key = { it }) { Box(Modifier.zIndex(if (it == kind) 1f else 0f).animateItem()) { Chip(it, kind == it) { pick(if (kind == it) "" else it) } } } }
        AnimatedVisibility(drawn.kind != "Downloaded") { Row(Modifier.fillMaxWidth().padding(start = 8.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.heightIn(min = 44.dp).clip(CircleShape).clickable(role = Role.Button, onClickLabel = "Change order") { ui.sheet = Sheet("Pick", title = "Sort by", options = listOf("Recents", "Recently added", "A to Z", "Artist", "Most played").map { s -> Triple(s, s == sort) { ui.libSort = s } }) }.padding(horizontal = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Icon(Ic.sort, null, Modifier.size(19.dp)); Text(sort, style = Strong.copy(fontSize = 14.sp)) }
            Spacer(Modifier.weight(1f)); if (drawn.kind != "Songs") IconBtn(if (grid) Ic.list else Ic.grid, if (grid) "Show as list" else "Show as grid", size = 21.dp) { grid = !grid } } }
        Crossfade(drawn, Modifier.fillMaxSize(), tween(220), "library") { if (it.kind == "Downloaded") DownloadedList(find) else LibraryList(it, find, grid) }
    }
}
/** One filter and order of the library, with what the phone kept of it. */
private class Shelved(val kind: String, val sort: String, val kept: List<Item>)
@Composable private fun LibraryList(of: Shelved, find: String?, grid: Boolean) { val ui = LocalUi.current; val kind = of.kind; val sort = of.sort
    val list = remember(of, find) { mutableStateListOf<Item>().apply { if (find == null) addAll(of.kept) } }; var start by remember(list) { mutableIntStateOf(0) }; var more by remember(list) { mutableStateOf(true) }; var failed by remember(list) { mutableStateOf(false) }
    // The server takes just as long to list a hundred artists as all of them, so they come in one go.
    val step = if (kind == "Artists") ARTISTS else 100
    fun fill(got: List<Item>) { val new = Asian.keep(got).distinctBy { it.id }; if (list.toList() != new) { list.clear(); list.addAll(new) } }
    // The first songs or albums: what the phone kept, then the server's answer in its place.
    LaunchedEffect(list, ui.version) {
        if (find != null) delay(300) else if (list.isEmpty()) try { fill(withContext(Pages.Only()) { libraryPage(kind, sort, null, 0, step) }) } catch (e: CancellationException) { throw e } catch (_: Exception) {}
        val most = start.coerceAtLeast(step)
        try { val got = libraryPage(kind, sort, find, 0, most); fill(got); start = most; more = got.size >= most; failed = false } catch (e: CancellationException) { throw e } catch (e: Exception) { failed = true; more = false; ui.missed = true } }
    suspend fun page() { try { val next = libraryPage(kind, sort, find, start, step); val seen = list.mapTo(HashSet()) { it.id }; list.addAll(Asian.keep(next).filter { seen.add(it.id) }); start += step; more = next.size >= step } catch (e: CancellationException) { throw e } catch (e: Exception) { failed = true; more = false; ui.missed = true } }
    val state = remember(of) { LazyGridState() }
    val nearEnd by remember(state) { derivedStateOf { (state.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0) >= state.layoutInfo.totalItemsCount - 70 } }
    LaunchedEffect(list, nearEnd, start) { if (start > 0 && more && nearEnd) page() }
    val cells = grid && kind != "Songs"; val shown = (if (find == null && (kind == "" || kind == "Playlists")) listOf(LIKED) else emptyList()) + list
    LazyVerticalGrid(GridCells.Fixed(if (cells) 3 else 1), Modifier.fillMaxSize(), state, PaddingValues(start = if (cells) 16.dp else 0.dp, end = if (cells) 16.dp else 0.dp, top = 6.dp, bottom = 180.dp), horizontalArrangement = Arrangement.spacedBy(if (cells) 12.dp else 0.dp), verticalArrangement = Arrangement.spacedBy(if (cells) 18.dp else 0.dp)) {
        items(shown, key = { it.id }) { i -> when { cells -> Card(i, null); i.type == "Audio" -> SongRow(i, { Deck.play(list.toList(), list.indexOf(i), "All songs") }); else -> Line(i.name, tagged(i), { Cover(i, Modifier.size(64.dp), 180) }, saved = i.id in Downloads.lists, onLong = { ui.show(i) }) { ui.open(i) } } }
        item(span = { GridItemSpan(maxLineSpan) }) { if (failed) Notice("Can't reach your server. Your downloads still play.", "Try again") { ui.run { Api.connect(); failed = false; Likes.changed() } } else if (more) Ghosts(if (list.isEmpty()) 9 else 3, if (kind == "Songs") 48.dp else 64.dp) else if (list.isEmpty() && find != null) Notice("Nothing matches “$find”.") }
    }
}
@Composable fun DownloadedList(find: String?) { val ui = LocalUi.current; val songs = Downloads.songs.size; val wait = Downloads.waiting.values.toList()
    val rows = remember(songs, Downloads.lists.size, find, Asian.changes) { (listOf(SAVED.copy(count = Downloads.sorted().size)).filter { songs > 0 } + Asian.keep(Downloads.lists.values.map { it.first }) + Downloads.albums()).filter { find == null || it.name.contains(find, true) || it.artist.contains(find, true) }.map { it to Downloads.size(Downloads.of(it)) } }
    LazyColumn(Modifier.fillMaxSize(), contentPadding = DockSpace) {
        if (wait.isNotEmpty()) item { Column(Modifier.padding(16.dp, 8.dp).fillMaxWidth().panel().padding(14.dp), Arrangement.spacedBy(10.dp)) {
            Row { Text("Downloading ${wait[0].name}", Modifier.weight(1f), style = Strong.copy(fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis); Text("${wait.size} left", style = Small.copy(fontSize = 14.sp)) }
            LinearProgressIndicator({ songs.toFloat() / (songs + wait.size) }, Modifier.fillMaxWidth().height(4.dp).clip(CircleShape), trackColor = L.track, gapSize = 0.dp, drawStopIndicator = {}) } }
        items(rows, key = { it.first.id }) { (i, bytes) -> Line(i.name, "${tally(i.count)} · ${size(bytes)}", { Cover(i, Modifier.size(64.dp), 180) }, saved = true, onLong = { ui.show(i) }) { ui.open(i) } }
        item { if (songs == 0 && wait.isEmpty()) Notice("Songs you download play without a connection. Tap the arrow on any album or playlist.") else Text("${size(Downloads.bytes())} used on this phone", Modifier.padding(16.dp, 12.dp), style = Small) }
    } }

@Composable fun DetailScreen(start: Item) { val ui = LocalUi.current
    val got = load(start.id, if (start.type == "Mix") 0 else ui.version, if (start.type == "Saved") Downloads.songs.size else 0) { part -> try { detail(start, part) } catch (e: java.io.IOException) { ui.missed = true; Downloads.of(start).ifEmpty { throw e }.let { Detail(start, it) } } }
    if (got.value == null && got.failed) return Column(Modifier.statusBarsPadding()) { IconBtn(Ic.back, "Back", size = 27.dp) { ui.back() }; got.Show {} }
    // Until the songs arrive, the page already shows the cover and name you tapped.
    val d = got.value ?: Detail(start, emptyList(), ready = false, whole = false)
    when (start.type) { "MusicArtist" -> ArtistPage(d); "MusicGenre", "Genre" -> GenrePage(d); else -> SongsPage(d) }
}

private fun go(ui: Ui, d: Detail, songs: List<Item>, mixed: Boolean = false) { if (d.ready) Deck.play(songs, from = d.item.name, shuffled = mixed) else ui.run { Deck.play(Api.tracksOf(d.item), from = d.item.name, shuffled = mixed) } }
/** Where a page's play button is. It sits in item [row] of [list]. */
class Pin(val list: LazyListState, private val row: Int) { var mid by mutableFloatStateOf(1e6f)
    /** How far it still is under its place in the top bar, whose middle is at [bar]. */
    fun gap(bar: Float) = if (list.firstVisibleItemIndex > row) -1e6f else mid - bar }
@Composable fun rememberPin(row: Int): Pin { val list = rememberLazyListState(); return remember(list) { Pin(list, row) } }
private fun Modifier.pinned(pin: Pin) = onGloballyPositioned { pin.mid = it.positionInRoot().y + it.size.height / 2f }
/** The top of an album, playlist, artist or genre page. Back always stays. As the page's own heading scrolls away, the bar fills in, the play button stops in it and the name fades in. */
@Composable fun PinBar(d: Detail, pin: Pin, tint: Color, songs: List<Item> = d.songs, photo: Boolean = false) { val ui = LocalUi.current; val px = LocalDensity.current; val top = WindowInsets.statusBars.getTop(px); val bar = top + with(px) { 26.dp.toPx() }; val tall = with(px) { top.toDp() } + 70.dp
    val stuck by remember(pin, bar) { derivedStateOf { pin.gap(bar) <= with(px) { 60.dp.toPx() } } }
    Box(Modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().height(tall).graphicsLayer { alpha = ((130.dp.toPx() - pin.gap(bar)) / 35.dp.toPx()).coerceIn(0f, 1f) }.background(Brush.verticalGradient(0f to lerp(tint, L.bg, .3f), (tall - 18.dp) / tall to L.bg, 1f to L.bg.copy(alpha = 0f))))
        Box(Modifier.statusBarsPadding().fillMaxWidth().height(52.dp)) { BackBtn(photo) { ui.back() }
            Text(d.item.name, Modifier.align(Alignment.Center).padding(horizontal = 72.dp).graphicsLayer { alpha = (-pin.gap(bar) / 30.dp.toPx()).coerceIn(0f, 1f) }.clearAndSetSemantics {}, style = Strong, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (stuck) Box(Modifier.align(Alignment.CenterEnd).offset { IntOffset(0, pin.gap(bar).coerceAtLeast(0f).toInt()) }.padding(end = 16.dp)) { RoundPlay(d, songs) { go(ui, d, songs) } } }
    } }

@Composable fun Actions(d: Detail, pin: Pin, songs: List<Item> = d.songs, start: @Composable RowScope.() -> Unit = {}) { val ui = LocalUi.current
    Row(Modifier.padding(start = 6.dp, end = 16.dp, top = 6.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        start()
        if (d.ready && d.item.type != "MusicArtist" && d.item.type != "Saved") { val all = songs.isNotEmpty() && songs.all { it.id in Downloads.songs }
            if (songs.any { it.id in Downloads.waiting }) Box(Modifier.size(48.dp).clickable(onClickLabel = "Stop downloading") { Downloads.remove(songs.filter { it.id in Downloads.waiting }) }, Alignment.Center) { CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.5.dp) }
            else IconBtn(if (all) Ic.downloadOn else Ic.download, if (all) "Remove downloads" else "Download all", if (all) L.good else L.sub, 28.dp) { if (all) { if (d.item.type == "Liked") Store.useLikedOffline(false); Downloads.remove(songs) } else Downloads.add(songs, d.item) } }
        IconBtn(Ic.more, "More", L.sub, 28.dp) { ui.show(d.item) }
        Spacer(Modifier.weight(1f))
        ShuffleBtn(Deck.shuffle && Deck.source == d.item.name, "Shuffle", L.sub, 28.dp) { go(ui, d, songs, true) }
        Spacer(Modifier.width(8.dp)); Box(Modifier.pinned(pin)) { RoundPlay(d, songs) { go(ui, d, songs) } }
    } }

/** Four covers from the songs, for a playlist that has no picture of its own yet. */
@Composable fun Quad(songs: List<Item>) { val four = remember(songs) { songs.distinctBy { it.imageId }.let { d -> if (d.size < 4) List(4) { d[it % d.size] } else d.take(4) } }
    Column(Modifier.fillMaxSize().clip(RoundedCornerShape(4.dp))) { four.chunked(2).forEach { r -> Row(Modifier.weight(1f)) { r.forEach { Cover(it, Modifier.weight(1f).fillMaxHeight(), 240, 0.dp) } } } } }

/** Playlists, albums, Liked Songs, mixes and downloads: a tinted top and the songs. */
@Composable fun SongsPage(d: Detail) {
    val ui = LocalUi.current; val i = d.item; val album = i.type == "MusicAlbum"; val list = i.type == "Playlist"; val liked = i.type == "Liked"; val tint = if (liked) L.likedTop else coverTint(if (i.imageId == null) d.songs.firstOrNull() else i)
    var genre by rememberSaveable { mutableStateOf("") }; var sort by rememberSaveable { mutableStateOf("Playlist order") }
    val genres = remember(d.songs) { if (liked) d.songs.flatMap { it.genres }.groupingBy { it }.eachCount().entries.sortedByDescending { it.value }.take(8).map { it.key } else emptyList() }
    val songs = remember(d.songs, genre, sort) { d.songs.filter { genre == "" || genre in it.genres }.let { s -> when (sort) { "Title" -> s.sortedBy { it.name.lowercase() }; "Artist" -> s.sortedBy { it.artist.lowercase() }; "Album" -> s.sortedWith(compareBy({ it.album.lowercase() }, { it.disc }, { it.track })); else -> s } } }
    val pin = rememberPin(0)
    Box { LazyColumn(Modifier.fillMaxSize(), pin.list, contentPadding = DockSpace) {
        item { Column(Modifier.fillMaxWidth().background(Brush.verticalGradient(listOf(tint, L.bg))).statusBarsPadding()) {
            Box(Modifier.fillMaxWidth().heightIn(min = 48.dp)) { if (!liked) Box(Modifier.padding(top = 22.dp).align(Alignment.TopCenter).size(248.dp).shadow(16.dp, RoundedCornerShape(4.dp))) { if (i.imageId == null && list && d.songs.isNotEmpty()) Quad(d.songs) else Cover(i, Modifier.fillMaxSize(), 600) } }
            Text(i.name, Modifier.padding(16.dp, if (liked) 26.dp else 20.dp, 16.dp, 6.dp).semantics { heading() }, style = if (liked) Big else Big.copy(fontSize = 26.sp))
            if (album) Row(Modifier.clickable(onClickLabel = "Go to artist") { ui.openArtist(i) }.padding(16.dp, 5.dp).fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Cover(Item(i.artistId.orEmpty(), "", "MusicArtist", imageId = i.artistId), Modifier.size(24.dp), 80); Text(i.artist, style = Strong.copy(fontSize = 14.sp)) }
            if (list) Row(Modifier.padding(16.dp, 5.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Avatar(24.dp); Text(Store.userName, style = Strong.copy(fontSize = 14.sp)) }
            if (i.type == "Mix" && i.artist.isNotEmpty()) Text(i.artist, Modifier.padding(16.dp, 2.dp), style = Small.copy(fontSize = 14.sp), color = L.text.copy(alpha = .75f))
            val mins = d.songs.sumOf { it.durationMs } / 60_000; val n = tally(d.songs.size); val length = if (mins > 0) "$n, ${if (mins >= 60) "${mins / 60} hr " else ""}${mins % 60} min" else n
            Text(if (album) listOfNotNull("Album", i.released).joinToString(" • ") else if (!d.ready) " " else length, Modifier.padding(16.dp, 4.dp), style = Small, color = L.text.copy(alpha = .75f))
            if (d.songs.isNotEmpty() || !d.ready) Actions(d, pin, songs) { if (album && d.ready) SaveBtn(i, L.sub) }
        } }
        if (list && d.ready) item { Chips { item { Chip("Add songs") { ui.cover("AddSongs", i) } }; item { Chip("Edit") { ui.run { ui.cover("Edit", i, Api.playlistTracks(i.id, true)) } } }; if (d.songs.isNotEmpty()) item { Chip(if (sort == "Playlist order") "Sort" else sort, sort != "Playlist order") { ui.sheet = Sheet("Pick", title = "Sort by", options = listOf("Playlist order", "Title", "Artist", "Album").map { s -> Triple(s, s == sort) { sort = s } }) } } } }
        if (genres.size > 1) item { Chips { items(genres) { Chip(it, genre == it) { genre = if (genre == it) "" else it } } } }
        if (!d.ready) item { Ghosts(8, if (album) null else 48.dp) } else if (d.songs.isEmpty()) item { Notice(if (Asian.on || !Asian.explicit) "Nothing to show. Songs you excluded in Settings are hidden." else if (list) "No songs yet. Tap Add songs to fill it up." else if (liked) "Tap + on a song to keep it here." else "No songs here.") }
        itemsIndexed(songs) { n, s ->
            if (album && (d.songs.lastOrNull()?.disc ?: 1) > 1 && (n == 0 || songs[n - 1].disc != s.disc)) Text("Disc ${s.disc}", Modifier.padding(16.dp, 12.dp), style = Small)
            SongRow(s, { Deck.play(songs, n, i.name) }, art = !album, menu = { ui.show(s, i.takeIf { list }) }, tick = !liked) }
        if (album && d.ready && d.songs.isNotEmpty()) item { val mins = d.songs.sumOf { it.durationMs } / 60_000; Text(tally(d.songs.size) + if (mins > 0) " • ${if (mins >= 60) "${mins / 60} hr " else ""}${mins % 60} min" else "", Modifier.padding(16.dp, 14.dp, 16.dp, 0.dp), style = Small) }
        if (album) item { Shelf("More by ${i.artist}", d.albums.map { it.copy(artist = it.year?.toString() ?: "") }) }
    }; PinBar(d, pin, tint, songs) }
}

@Composable fun ArtistPage(d: Detail) {
    val ui = LocalUi.current; val i = d.item; var all by rememberSaveable { mutableStateOf(false) }; val scrim = if (L.light) Color(0xFF121212) else L.bg; val plays = d.songs.sumOf { it.plays }; val pin = rememberPin(1)
    Box { LazyColumn(Modifier.fillMaxSize(), pin.list, contentPadding = DockSpace) {
        item { Box(Modifier.fillMaxWidth().height(353.dp)) { Cover(i.copy(type = "Hero"), Modifier.fillMaxSize(), 1000, 0.dp); Box(Modifier.fillMaxSize().background(Brush.verticalGradient(.4f to scrim.copy(alpha = .1f), 1f to scrim.copy(alpha = .92f))))
            Text(i.name, Modifier.align(Alignment.BottomStart).padding(16.dp, 14.dp).semantics { heading() }, style = Title.copy(fontSize = if (i.name.length > 16) 36.sp else 46.sp, fontWeight = FontWeight.Black, letterSpacing = (-1.5).sp, lineHeight = 46.sp), color = Color.White, maxLines = 3, overflow = TextOverflow.Ellipsis) } }
        item { Text(if (!d.ready) " " else "${d.albums.size} ${if (d.albums.size == 1) "album" else "albums"}, ${tally(d.songs.size)}." + if (plays > 0) " You've played them $plays times." else "", Modifier.padding(16.dp, 12.dp, 16.dp, 0.dp), style = Small.copy(fontSize = 14.sp))
            Actions(d, pin) { Spacer(Modifier.width(10.dp)); FollowBtn(i); IconBtn(Ic.mix, "Start a mix", L.sub, 27.dp) { ui.run { Deck.play(Api.mix(i.id), from = "${i.name} mix") } } } }
        if (d.songs.isNotEmpty() || !d.ready) item { H2("Popular", 6.dp) }
        if (!d.ready) item { Ghosts(5) }
        itemsIndexed(if (all) d.songs else d.songs.take(5)) { n, s -> SongRow(s, { Deck.play(d.songs, n, i.name) }, n + 1, sub = if (s.plays > 0) "Played ${s.plays} ${if (s.plays == 1) "time" else "times"}" else s.album) }
        if (d.songs.size > 5) item { Box(Modifier.padding(16.dp, 8.dp)) { Chip(if (all) "Show fewer" else "Show all ${d.songs.size} songs") { all = !all } } }
        item { Shelf("Albums", d.albums.map { it.copy(artist = it.year?.toString() ?: "") }) }; item { Shelf("Similar in your library", d.similar, 112.dp) }; if (d.ready) item { AboutCard(i.id, i.name, "About") }
    }; PinBar(d, pin, coverTint(i), photo = true) }
}
@Composable fun GenrePage(d: Detail) { val pin = rememberPin(1); val tint = if (L.light) lerp(genreColor(d.item.name), Color.White, .7f) else genreColor(d.item.name)
    Box { LazyColumn(Modifier.fillMaxSize(), pin.list, contentPadding = DockSpace) {
        item { Column(Modifier.fillMaxWidth().background(Brush.verticalGradient(listOf(tint, L.bg))).statusBarsPadding()) { Spacer(Modifier.height(48.dp)); Text(d.item.name, Modifier.padding(16.dp, 40.dp, 16.dp, 10.dp).semantics { heading() }, style = Title.copy(fontSize = 44.sp, fontWeight = FontWeight.Black, letterSpacing = (-1.2).sp, lineHeight = 46.sp)) } }
        item { Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) { Text(if (!d.ready) " " else if (d.songs.size == 300) "Your 300 most played" else tally(d.songs.size), Modifier.weight(1f), style = Small.copy(fontSize = 14.sp)); IconBtn(Ic.shuffle, "Shuffle", L.sub, 28.dp) { Deck.play(d.songs, from = d.item.name, shuffled = true) }; Spacer(Modifier.width(8.dp)); Box(Modifier.pinned(pin)) { RoundPlay(d) { Deck.play(d.songs, from = d.item.name) } } } }
        item { Shelf("Albums", d.albums) }; item { H2("Most played", 24.dp) }
        if (!d.ready) item { Ghosts() }
        itemsIndexed(d.songs) { n, s -> SongRow(s, { Deck.play(d.songs, n, d.item.name) }) }
    }; PinBar(d, pin, tint) } }

@Composable fun Ask(title: String, text: String, yes: String, no: String, close: () -> Unit, ok: () -> Unit) = AlertDialog(close, { TextButton({ close(); ok() }) { Text(yes, color = L.danger) } }, dismissButton = { TextButton(close) { Text(no) } }, title = { Text(title) }, text = { Text(text) }, containerColor = L.card)

@Composable fun AddressesScreen() { val ui = LocalUi.current; var home by remember { mutableStateOf(Store.servers.getOrElse(0) { "" }) }; var away by remember { mutableStateOf(Store.servers.getOrElse(1) { "" }) }
    Column(Modifier.fillMaxSize().statusBarsPadding().imePadding().verticalScroll(rememberScrollState())) { TopBar("Addresses", onBack = { ui.back() }); Column(Modifier.padding(24.dp), Arrangement.spacedBy(22.dp)) {
        Field("Server address at home", home, { home = it }, url = true); Field("Server address when out", away, { away = it }, url = true); Text("Kiku uses the first one that answers.", style = Small)
        Pill("Save and connect", modifier = Modifier.fillMaxWidth()) { val wrong = Store.setServers("$home\n$away"); if (wrong != null) ui.say(wrong) else ui.run { ui.say(if (Api.connect()) Store.online!! else "Can't reach either address."); Likes.changed() } } } } }

@Composable fun LooksScreen() { val ui = LocalUi.current
    Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState()).padding(bottom = 180.dp)) { TopBar("Look", onBack = { ui.back() }); Spacer(Modifier.height(10.dp))
        LOOKS.map { it.now() }.forEach { k -> Row(Modifier.padding(16.dp, 7.dp).fillMaxWidth().panel().semantics { selected = k.id == L.id; role = Role.RadioButton }.clickable { Prefs.useLook(k.id) }.padding(14.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
            Column(Modifier.size(84.dp, 112.dp).clip(RoundedCornerShape(10.dp)).background(k.bg).border(1.dp, L.line, RoundedCornerShape(10.dp)).padding(10.dp), Arrangement.spacedBy(6.dp)) { Logo(20.dp, k.accent, k.onAccent); Box(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(4.dp)).background(k.high)); Box(Modifier.size(50.dp, 6.dp).clip(CircleShape).background(k.text)); Box(Modifier.fillMaxWidth().height(12.dp).clip(RoundedCornerShape(4.dp)).background(k.accent)) }
            Column(Modifier.weight(1f)) { Text(k.name, style = Strong.copy(fontSize = 18.sp)); Text(k.about, Modifier.padding(top = 4.dp), style = Small.copy(fontSize = 14.sp, lineHeight = 19.sp)) }
            if (k.id == L.id) Box(Modifier.size(26.dp).clip(CircleShape).background(L.accent), Alignment.Center) { Icon(Ic.check, null, Modifier.size(18.dp), L.onAccent) } } }
        Row(Modifier.padding(16.dp, 7.dp).fillMaxWidth().panel().padding(14.dp, 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { val fixed = L.id == "contract"
            Text("Brightness", Modifier.weight(1f), style = Strong, color = if (fixed) L.sub else L.text)
            listOf("auto" to "Auto", "day" to "Day", "night" to "Night").forEach { (id, name) -> val on = if (fixed) id == "night" else Prefs.tone == id
                Box(Modifier.heightIn(min = 48.dp).clip(CircleShape).background(if (on) L.accent else L.high).semantics { selected = on; role = Role.RadioButton }.clickable(enabled = !fixed) { Prefs.useTone(id) }.padding(14.dp, 8.dp), Alignment.Center) { Text(name, style = Small.copy(fontWeight = FontWeight.Bold), color = if (on) L.onAccent else L.sub) } } }
        Text(if (L.id == "contract") "Contract is always night." else "Auto follows your phone's dark mode.", Modifier.padding(20.dp, 8.dp), style = Small) } }
