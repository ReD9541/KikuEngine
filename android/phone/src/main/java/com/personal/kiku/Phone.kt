package com.personal.kiku

import androidx.activity.*
import androidx.activity.compose.*
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.*
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity

import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*

data class Page(val kind: String, val item: Item? = null) { val key get() = "$kind/${item?.id}" }
/** A full page laid over the tabs, such as the player or Edit playlist. */
data class Over(val kind: String, val item: Item? = null, val songs: List<Item> = emptyList())
/** The panel that slides up from the bottom. [list] is the playlist a song was opened from, [uid] its place in the queue. */
class Sheet(val kind: String, val item: Item? = null, val list: Item? = null, val uid: Long? = null, val title: String = "", val options: List<Triple<String, Boolean, () -> Unit>> = emptyList())


/** Where you are in the app, plus the open panel and short messages. */
class Ui(override val scope: CoroutineScope) : Shell {
    var tab by mutableStateOf(Prefs.startTab); private set
    private val stacks = listOf("Home", "Search", "Library").associateWith { mutableStateListOf(Page(it)) }
    val stack get() = stacks.getValue(tab)
    val page get() = stack.last()
    val over = mutableStateListOf<Over>()
    var sheet by mutableStateOf<Sheet?>(null)
    val snack = SnackbarHostState()
    /** Goes up whenever playlists or likes change, so lists reload. */
    val version get() = Likes.version
    /** Set when a page couldn't reach the server, so it loads again once the server is back. */
    var missed = false
    var libKind by mutableStateOf(""); var libSort by mutableStateOf("Recents")

    fun go(t: String) { over.clear(); if (tab == t) while (stack.size > 1) stack.removeAt(stack.lastIndex) else tab = t }
    fun library(kind: String) { libKind = kind; tab = "Library"; while (stack.size > 1) stack.removeAt(stack.lastIndex) }
    fun push(kind: String, item: Item? = null) { over.clear(); if (page.kind != kind || page.item?.id != item?.id) stack.add(Page(kind, item)) }
    /** Where the lyrics card is on the player, and whether the lyrics page is on its way back into it, or the queue on its way down. */
    var slot = androidx.compose.ui.geometry.Rect.Zero; var leaving by mutableStateOf(false)
    fun back() { if (over.lastOrNull()?.kind.let { it == "Lyrics" || it == "Queue" }) leaving = true else if (over.isNotEmpty()) over.removeAt(over.lastIndex) else if (stack.size > 1) stack.removeAt(stack.lastIndex) else go("Home") }
    fun cover(kind: String, item: Item? = null, songs: List<Item> = emptyList()) { if (kind == "Lyrics" || kind == "Queue") leaving = false; over.add(Over(kind, item, songs)) }
    override fun open(i: Item) {
        if (i.type == "Audio") return Deck.play(listOf(i), from = i.album)
        if (i.type in listOf("MusicAlbum", "MusicArtist", "Playlist", "Liked")) Store.seen(i)
        push("Detail", i)
    }
    /** Opens a song's album or artist straight away with what the song already tells us; the page fills in the rest. */
    fun openAlbum(i: Item) { i.itsAlbum()?.let(::near) }
    fun openArtist(i: Item) { i.itsArtist()?.let(::near) }
    private fun near(i: Item) { push("Detail", i); scope.launch { runCatching { Store.seen(Pages.keptOr { Api.item(i.id) }) } } }
    fun show(i: Item, list: Item? = null, uid: Long? = null) { sheet = Sheet("Menu", i, list, uid) }
    override fun say(text: String) { scope.launch { snack.currentSnackbarData?.dismiss(); snack.showSnackbar(text) } }
    override fun choosePlaylist(songs: List<Item>) = cover("AddTo", songs = songs)
    override fun chooseSleep() { sheet = Sheet("Sleep") }
    // Likes and everything done on the server are the engine's, the same in every app.
    fun run(done: String? = null, block: suspend () -> Unit) = tryTo(done, block)
    fun liked(i: Item) = Likes.on(i)
    fun surprise() = run { Deck.play(Api.items("Audio", "Random", limit = 100), from = "Surprise mix") }
}
val LocalUi = staticCompositionLocalOf<Ui> { error("no ui") }

/** Set when a widget was tapped, until the player is on screen. */
var openPlayer by mutableStateOf(false)

/** The whole app for a phone: signing in, the pages and the player. [updates] is shown under the version in Settings, and [started] is called with a way to say something once someone is signed in. */
@Composable fun PhoneMusic(started: ((String) -> Unit) -> Unit = {}, updates: @Composable () -> Unit = {}) {
    phoneDark = androidx.compose.foundation.isSystemInDarkTheme()
    CompositionLocalProvider(LocalUpdates provides updates) { KikuTheme { Surface(Modifier.fillMaxSize(), color = L.bg) { if (Store.token == null) SignIn() else Main(started) } } }
}
internal val LocalUpdates = staticCompositionLocalOf<@Composable () -> Unit> { {} }

@Composable private fun Main(started: ((String) -> Unit) -> Unit) {
    val scope = rememberCoroutineScope(); val ui = remember { Ui(scope) }; val saved = rememberSaveableStateHolder()
    LaunchedEffect(Connect.remote != null, Deck.current?.id) { if (Connect.remote != null) Deck.current?.let { runCatching { Likes.check(listOf(it)) } } }
    LaunchedEffect(Unit) { if (Api.connect()) { Downloads.resume(); runCatching { Likes.checkKept() }; runCatching { Downloads.syncLiked() }; runCatching { Kept.refresh() } } }
    val moves = remember { Store.moves }; LaunchedEffect(Store.moves) { if (Store.moves != moves) { ui.missed = false; Likes.changed() } }
    LaunchedEffect(Unit) { started(ui::say) }
    LaunchedEffect(Store.token, Store.online != null) { Asian.run() }
    LaunchedEffect(Asian.changes) { if (Asian.changes > 0) Likes.changed() }
    LaunchedEffect(Store.online != null) { if (Store.online != null && ui.missed) { ui.missed = false; Likes.changed() } }
    LaunchedEffect(Playback.error) { Playback.error?.let { ui.say(it); Playback.error = null } }
    LaunchedEffect(Downloads.error) { Downloads.error?.let { ui.say(it); Downloads.error = null } }
    LaunchedEffect(Connect.error) { Connect.error?.let { ui.say(it); Connect.error = null } }
    LaunchedEffect(openPlayer) { if (openPlayer) { if (Deck.current != null && ui.over.none { it.kind == "Player" }) ui.cover("Player"); openPlayer = false } }
    BackHandler(ui.over.isNotEmpty() || ui.stack.size > 1 || ui.tab != "Home") { ui.back() }
    CompositionLocalProvider(LocalUi provides ui) {
        Box(Modifier.fillMaxSize()) {
            val page = ui.page
            saved.SaveableStateProvider(ui.tab + page.key) { Box(Modifier.fillMaxSize().then(if (page.kind == "Detail") Modifier else Modifier.scenery())) { when (page.kind) {
                "Home" -> HomeScreen(); "Search" -> SearchScreen(); "Library" -> LibraryScreen(); "Settings" -> SettingsScreen(); "Find" -> SettingsFind(); "Set" -> SettingsPage(page.item!!.id); "Name" -> NameScreen(); "Looks" -> LooksScreen()
                "Addresses" -> AddressesScreen(); else -> DetailScreen(page.item!!)
            } } }
            var dock by remember { mutableIntStateOf(0) }; val fade = with(LocalDensity.current) { 24.dp.roundToPx() }
            Dock(Modifier.align(Alignment.BottomCenter).onSizeChanged { dock = it.height })
            ui.over.forEachIndexed { n, o -> key(n, o.kind) {
                val on = remember { androidx.compose.animation.core.MutableTransitionState(false).apply { targetState = true } }
                if (o.kind == "Lyrics") Box(Modifier.fillMaxSize().clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) { LyricsOver(ui.slot, ui.leaving) { ui.over.remove(o); ui.leaving = false } }
                else if (o.kind == "Queue") QueueScreen(ui.leaving) { ui.over.remove(o); ui.leaving = false }
                else AnimatedVisibility(on, enter = slideInVertically { it }, exit = ExitTransition.None) { Box(Modifier.fillMaxSize().background(L.bg).clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) { when (o.kind) {
                    "Player" -> PlayerScreen(); "About" -> AboutScreen(o.item!!); "NewPlaylist" -> NewPlaylistScreen(o.songs); "AddTo" -> AddToScreen(o.songs)
                    "Edit" -> EditPlaylistScreen(o.item!!, o.songs); "AddSongs" -> AddSongsScreen(o.item!!)
                } } }
            } }
            // Right above the bar at the bottom, or at the very bottom of a page that covers it, and never behind the keyboard.
            val under = if (ui.over.isEmpty()) WindowInsets(bottom = (dock - fade).coerceAtLeast(0)) else WindowInsets.navigationBars.union(WindowInsets(bottom = 16.dp))
            SnackbarHost(ui.snack, Modifier.align(Alignment.BottomCenter).windowInsetsPadding(under.union(WindowInsets.ime)).padding(8.dp)) {
                Text(it.visuals.message, Modifier.fillMaxWidth().clip(RoundedCornerShape(if (L.light) 16.dp else 8.dp)).background(L.text).padding(16.dp, 14.dp), style = Strong.copy(fontSize = 14.sp), color = L.bg) }
        }
        ui.sheet?.let { BottomSheet(it) }
    }
}

/** What's playing, with the four places underneath. Some Samsung phones draw the gesture bar but report no space for it, hence the smallest gap. */
@Composable fun Dock(modifier: Modifier) {
    val ui = LocalUi.current; val now = Deck.current
    Column(modifier.fillMaxWidth().background(Brush.verticalGradient(0f to L.bg.copy(alpha = 0f), .4f to L.bg, 1f to L.bg)).windowInsetsPadding(WindowInsets.navigationBars.union(WindowInsets(bottom = 12.dp))).padding(top = 24.dp)) {
        if (now != null) {
            val shape = if (L.trim != null) RoundedCornerShape(bottomStart = 12.dp, bottomEnd = 12.dp) else RoundedCornerShape(if (L.light) 16.dp else 8.dp)
            Box(Modifier.padding(horizontal = 8.dp).fillMaxWidth().height(56.dp).clip(shape).background(L.mini ?: coverTint(now)).drawWithContent { drawContent(); L.trim?.let { drawRect(it, size = Size(size.width, 2 * density)) } }) {
                Row(Modifier.fillMaxSize().clickable(onClickLabel = "Open player") { ui.cover("Player") }.padding(start = 8.dp, end = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                    Cover(now, Modifier.size(40.dp), 160, 4.dp)
                    Column(Modifier.weight(1f).padding(horizontal = 10.dp)) {
                        val away = Connect.remote; val out = Playback.output; val place = away?.name ?: out?.name
                        if (place != null) Marked(now.id, Color.White) { Text("${now.name} • ${now.artist}", Modifier.basicMarquee(Int.MAX_VALUE, repeatDelayMillis = 3000, initialDelayMillis = 3000), style = Body.copy(fontSize = 14.sp, fontWeight = FontWeight.Normal), color = Color.White, maxLines = 1) }
                        else Text(now.name, Modifier.basicMarquee(Int.MAX_VALUE, repeatDelayMillis = 3000, initialDelayMillis = 3000), style = Body.copy(fontSize = 14.sp, fontWeight = FontWeight.Normal), color = Color.White, maxLines = 1)
                        if (place != null) Row(Modifier.semantics(true) {}, Arrangement.spacedBy(5.dp), Alignment.CenterVertically) { Icon(if (away != null) Ic.cast else if (out!!.headphones) Ic.headphones else Ic.speaker, "Playing on", Modifier.size(14.dp), L.miniAccent); Text(place, style = Small.copy(fontWeight = FontWeight.Bold), color = L.miniAccent, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                        else Marked(now.id, Color.White.copy(alpha = .8f)) { Text(now.artist, style = Small, color = Color.White.copy(alpha = .8f), maxLines = 1, overflow = TextOverflow.Ellipsis) }
                    }
                    IconBtn(Ic.cast, "Devices", if (Connect.remote != null || Playback.output != null) L.miniAccent else Color.White, 22.dp) { ui.sheet = Sheet("Devices") }
                    SaveBtn(now, Color.White, 24.dp, L.miniAccent)
                    IconBtn(if (Deck.playing || Deck.buffering) Ic.pause else Ic.play, if (Deck.playing) "Pause" else "Play", Color.White, 30.dp) { Deck.toggle() }
                }
                MiniBar(Modifier.align(Alignment.BottomStart).padding(horizontal = 8.dp))
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 4.dp).selectableGroup()) {
            listOf(Triple("Home", "Home", Ic.home), Triple("Search", "Search", Ic.search), Triple("Library", "Library", Ic.library), Triple("", "Create", Ic.plus)).forEach { (t, name, icon) ->
                val on = ui.tab == t
                Column(Modifier.weight(1f).height(50.dp).clickable { if (t == "") ui.sheet = Sheet("Create") else ui.go(t) }.semantics { role = if (t == "") Role.Button else Role.Tab; if (t != "") selected = on }, Arrangement.Center, Alignment.CenterHorizontally) {
                    Icon(if (!on) icon else when (t) { "Home" -> Ic.homeOn; "Search" -> Ic.searchOn; else -> Ic.libraryOn }, null, Modifier.size(26.dp), if (on) L.text else L.sub); Text(name, Modifier.padding(top = 3.dp), style = Small.copy(fontSize = 11.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium), color = if (on) L.text else L.sub)
                }
            }
        }
    }
}

@Composable fun Field(label: String, value: String, set: (String) -> Unit, hidden: Boolean = false, url: Boolean = false) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
    Text(label, style = Strong.copy(fontSize = 14.sp))
    BasicTextField(value, set, Modifier.fillMaxWidth().clip(RoundedCornerShape(5.dp)).background(L.high).semantics { contentDescription = label }.padding(horizontal = 14.dp, vertical = 15.dp), textStyle = Body, singleLine = true, cursorBrush = SolidColor(L.accent),
        visualTransformation = if (hidden) PasswordVisualTransformation() else VisualTransformation.None, keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, keyboardType = if (hidden) KeyboardType.Password else if (url) KeyboardType.Uri else KeyboardType.Text))
}

@Composable fun SignIn() {
    val scope = rememberCoroutineScope(); var step by remember { mutableStateOf("") }; var home by remember { mutableStateOf(Store.servers.getOrElse(0) { "" }) }; var away by remember { mutableStateOf(Store.servers.getOrElse(1) { "" }) }
    var name by remember { mutableStateOf("") }; var pass by remember { mutableStateOf("") }; var code by remember { mutableStateOf("") }; var error by remember { mutableStateOf<String?>(null) }; var busy by remember { mutableStateOf(false) }; var job by remember { mutableStateOf<Job?>(null) }
    fun go(block: suspend () -> Unit) { job?.cancel(); job = scope.launch {
        busy = true; error = null; code = ""
        try { if (!Api.connect()) error = "Can't reach your server. Check the addresses, or turn on Tailscale if you're out." else block() }
        catch (e: ApiError) { error = if (e.code == 401) (if (step == "Code") "Quick Connect is turned off on your server." else "That name or password isn't right.") else e.message }
        catch (e: java.io.IOException) { error = "Lost the connection to your server." }
        busy = false
    } }
    fun withCode() { step = "Code"; go {
        val (shown, secret) = Api.quickStart(); code = shown
        withTimeoutOrNull(300_000) { while (!Api.quickReady(secret)) delay(2500); true } ?: throw ApiError(0, "The code ran out. Get a new one.")
        Api.quickFinish(secret)
    } }
    fun leave() { job?.cancel(); busy = false; error = null; step = "" }
    LaunchedEffect(Unit) { Api.connect() }
    BackHandler(step != "") { leave() }
    Column(Modifier.fillMaxSize().scenery().systemBarsPadding().imePadding().then(if (step == "") Modifier else Modifier.verticalScroll(rememberScrollState()))) {
        when (step) {
            "" -> Column(Modifier.fillMaxWidth().padding(horizontal = 28.dp).weight(1f), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
                Spacer(Modifier.weight(1f)); Logo(92.dp); Text("All your music.\nOn your server.", Modifier.padding(top = 10.dp).semantics { heading() }, style = Title.copy(fontSize = 34.sp, lineHeight = 38.sp), textAlign = TextAlign.Center); Spacer(Modifier.weight(1f))
                Pill("Sign in with a code", modifier = Modifier.fillMaxWidth()) { withCode() }
                Pill("Use a password", "line", Modifier.fillMaxWidth()) { step = "Password" }
                Text(Store.online ?: "No server found yet. Use a password to change the addresses.", Modifier.padding(top = 10.dp, bottom = 28.dp), style = Small, textAlign = TextAlign.Center)
            }
            "Code" -> { TopBar("Sign in with a code", onBack = ::leave); Column(Modifier.padding(28.dp, 36.dp), Arrangement.spacedBy(28.dp)) {
                Row(Modifier.fillMaxWidth().semantics(true) { contentDescription = "Code $code" }, Arrangement.spacedBy(8.dp)) { code.padEnd(6).forEach { Box(Modifier.weight(1f).height(62.dp).clip(RoundedCornerShape(6.dp)).background(L.high), Alignment.Center) { Text("$it", style = Title.copy(fontSize = 30.sp)) } } }
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { listOf("Open Jellyfin where you're already signed in.", "Open your profile and choose Quick Connect.", "Type in this code.").forEachIndexed { n, t -> Row { Text("${n + 1}.", Modifier.width(26.dp), style = Body); Text(t, style = Body) } } }
                Text(error ?: "Kiku continues by itself once the code is accepted.", style = Small.copy(fontSize = 14.sp), color = if (error != null) L.danger else L.sub)
                Pill("Get a new code", "line", Modifier.fillMaxWidth()) { withCode() }
            } }
            else -> { TopBar("Use a password", onBack = ::leave); Column(Modifier.padding(24.dp), Arrangement.spacedBy(22.dp)) {
                Field("Username", name, { name = it }); Field("Password", pass, { pass = it }, hidden = true)
                Field("Server address at home", home, { home = it }, url = true); Field("Server address when out", away, { away = it }, url = true)
                error?.let { Text(it, style = Body, color = L.danger) }
                Pill("Sign in", modifier = Modifier.fillMaxWidth(), enabled = !busy && name.isNotBlank()) { error = Store.setServers("$home\n$away"); if (error == null) go { Api.login(name.trim(), pass) } }
                if (home != Store.servers.getOrElse(0) { "" } || away != Store.servers.getOrElse(1) { "" }) Pill("Save addresses and use a code", "line", Modifier.fillMaxWidth()) { error = Store.setServers("$home\n$away"); if (error == null) withCode() }
            } }
        }
    }
}
