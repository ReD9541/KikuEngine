package com.personal.kiku

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*

@Composable fun Opt(t: String, s: String, end: @Composable () -> Unit = { Icon(Ic.chevron, null, tint = L.sub) }, f: () -> Unit) = Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = f).padding(16.dp, 8.dp).heightIn(min = 46.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) { Column(Modifier.weight(1f)) { Text(t, style = Body); Text(s, Modifier.padding(top = 2.dp), style = Small) }; end() }
@Composable fun Toggle(t: String, s: String, on: Boolean, f: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().semantics(true) { toggleableState = androidx.compose.ui.state.ToggleableState(on) }.clickable(role = Role.Switch) { f(!on) }.padding(16.dp, 8.dp).heightIn(min = 46.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
    Column(Modifier.weight(1f)) { Text(t, style = Body); Text(s, Modifier.padding(top = 2.dp), style = Small) }; Switch(on, null, colors = SwitchDefaults.colors(checkedThumbColor = Color.White)) }
private fun <T> Ui.pick(title: String, now: T, of: List<T>, name: (T) -> String, set: (T) -> Unit) { sheet = Sheet("Pick", title = title, options = of.map { v -> Triple(name(v), v == now) { set(v) } }) }
private fun kbps(k: Int) = when (k) { 0 -> "Original quality"; else -> "$k kbps" }
/** The engine's settings that have a place of their own here. Any other is new, and goes at the end of Playback. */
private val PLACED = listOf("explicit", "asian", "quiet", "crossfade", "gapless", "level", "endless", "together", "shared", "quality")
private fun new() = options().filter { it.id !in PLACED }
/** A setting of the engine, in its words or in Kiku's. */
@Composable private fun Setting(o: Option, title: String = o.name, about: String = o.about, says: (String) -> String = { it }) { val ui = LocalUi.current; val names = o.choices.map { it.first }
    if (names == listOf("On", "Off")) Toggle(title, about, o.at == 0) { o.choices[if (it) 0 else 1].second() }
    else Opt(title, says(names[o.at])) { ui.pick(title, o.at, names.indices.toList(), { says(names[it]) }) { o.choices[it].second() } } }

/** The groups of settings, each with its own page. */
private val GROUPS = listOf<Triple<String, ImageVector, String>>(
    Triple("Account", Ic.account, "Username • Your server"), Triple("Content and display", Ic.note, "Look • Asian songs • Lyrics"), Triple("Privacy and social", Ic.lock, "Private session • Recently opened"),
    Triple("Playback", Ic.volume, "Gapless playback • Autoplay"), Triple("Apps and devices", Ic.cast, "Share stream • Remote control"), Triple("Data-saving and offline", Ic.download, "Data saver • Downloads on Wi-Fi only"),
    Triple("Media quality", Ic.bars, "Wi-Fi streaming quality • Mobile data quality"), Triple("About", Ic.info, "Version • Updates • Sources"))
/** Every setting with the page it is on, for the search. The last part holds other words people look for. */
private val ALL = listOf(
    Triple("Your library", "Account", "songs albums artists count"), Triple("Look for new music", "Account", "scan server refresh"), Triple("Addresses", "Account", "server url home out"), Triple("Log out", "Account", "sign out"),
    Triple("Look", "Content and display", "theme colour haruki contract neutral dark light day night brightness"), Triple("Explicit songs", "Content and display", "clean swearing lyrics"), Triple("Exclude Asian songs", "Content and display", "japanese korean chinese language"), Triple("Open Kiku on", "Content and display", "start page tab"), Triple("Show lyrics on the player", "Content and display", "words"), Triple("Keep the screen on for lyrics", "Content and display", "awake words"),
    Triple("Private session", "Privacy and social", "listening history hidden"), Triple("Clear recently opened", "Privacy and social", "history"),
    Triple("Crossfade", "Playback", "overlap fade"), Triple("Gapless playback", "Playback", "albums"), Triple("Normalise volume", "Playback", "even loud quiet level"), Triple("Autoplay", "Playback", "similar songs endless"),
    Triple("This phone's name", "Apps and devices", "device"), Triple("Share stream", "Apps and devices", "sync together separate own different music"), Triple("Let other devices play here", "Apps and devices", "remote control connect"),
    Triple("Data saver", "Data-saving and offline", "mobile cellular"), Triple("Download on Wi-Fi only", "Data-saving and offline", "cellular mobile offline"), Triple("Download songs you like", "Data-saving and offline", "liked offline"), Triple("Downloads", "Data-saving and offline", "storage space remove offline"), Triple("Saved pages and covers", "Data-saving and offline", "cache storage space clear"),
    Triple("Wi-Fi streaming quality", "Media quality", "kbps bitrate sound"), Triple("Mobile data quality", "Media quality", "kbps bitrate sound cellular"), Triple("Version", "About", "kiku"), Triple("Check for updates", "About", "new version install release"))

/** The bar on top of a settings page, with round buttons. */
@Composable private fun Head(title: String, find: Boolean = false) = Box(Modifier.fillMaxWidth().height(52.dp)) { val ui = LocalUi.current
    Text(title, Modifier.align(Alignment.Center).padding(horizontal = 64.dp).semantics { heading() }, style = Strong.copy(fontSize = 17.sp), maxLines = 1)
    BackBtn { ui.back() }; if (find) Box(Modifier.align(Alignment.TopEnd).padding(end = 8.dp)) { BackBtn(icon = Ic.search, label = "Search settings") { ui.push("Find") } } }
/** One of the two switches on top, for what is changed most often. */
@Composable private fun RowScope.Tile(icon: ImageVector, name: String, on: Boolean, set: (Boolean) -> Unit) = Column(Modifier.weight(1f).heightIn(min = 92.dp).panel(L.high).semantics(true) { toggleableState = androidx.compose.ui.state.ToggleableState(on) }.clickable(role = Role.Switch) { set(!on) }.padding(8.dp, 12.dp), Arrangement.Center, Alignment.CenterHorizontally) {
    Icon(icon, null, Modifier.size(28.dp), if (on) L.accent else L.text); Text(name, Modifier.padding(top = 6.dp), style = Body.copy(fontSize = 14.sp)); Text(if (on) "On" else "Off", style = Small, color = if (on) L.accent else L.sub) }
private fun saver(on: Boolean) { Store.useSaver(on); Playback.refresh() }
private fun leave(ui: Ui) = ui.run { Playback.clear(); Api.logout(); Store.signOut(); Pages.clear() }

@Composable fun SettingsScreen() { val ui = LocalUi.current
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().padding(bottom = 180.dp)) {
        Head("Settings", true)
        Row(Modifier.padding(12.dp, 12.dp, 12.dp, 8.dp), Arrangement.spacedBy(8.dp)) { Tile(Ic.saver, "Data saver", Store.saver, ::saver); Tile(Ic.hidden, "Private session", Store.quiet, Playback::quiet) }
        Row(Modifier.padding(16.dp, 16.dp, 16.dp, 12.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Avatar(44.dp); Two(Store.userName, Store.online ?: "Can't reach your server") }
        GROUPS.forEach { (name, icon, about) -> Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { ui.push("Set", Item(name, name, "Set")) }.padding(12.dp, 7.dp, 14.dp, 7.dp).heightIn(min = 42.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Icon(icon, null, Modifier.size(26.dp), L.text); Column(Modifier.weight(1f)) { Text(name, style = Body); Text(about, Modifier.padding(top = 2.dp), style = Small, maxLines = 1, overflow = TextOverflow.Ellipsis) }; Icon(Ic.chevron, null, Modifier.size(20.dp), L.sub) } }
        Box(Modifier.fillMaxWidth().padding(20.dp, 22.dp, 20.dp, 12.dp), Alignment.Center) { Pill("Log out", if (L.light) "accent" else "solid") { leave(ui) } }
    }
}
/** Looks through the names of all settings. */
@Composable fun SettingsFind() { val ui = LocalUi.current; var text by rememberSaveable { mutableStateOf("") }; val find = text.trim().lowercase()
    Column(Modifier.fillMaxSize().statusBarsPadding()) { Head("Search settings"); SearchBox(text, { text = it }, "What are you looking for?", Modifier.padding(16.dp, 8.dp), true)
        val hits = if (find == "") emptyList() else (ALL + new().map { Triple(it.name, "Playback", "") }).filter { (name, page, words) -> find in name.lowercase() || find in words || find in page.lowercase() }
        Column(Modifier.verticalScroll(rememberScrollState()).imePadding().padding(bottom = 180.dp)) { if (find != "" && hits.isEmpty()) Notice("No setting matches “${text.trim()}”.")
            hits.forEach { (name, page) -> Opt(name, page) { ui.push("Set", Item(page, page, "Set")) } } } } }

@Composable fun SettingsPage(name: String) { val ui = LocalUi.current; var asking by remember { mutableStateOf("") }
    val shared = options().associateBy { it.id }; @Composable fun of(id: String, about: String? = null, title: String? = null, says: (String) -> String = { it }) { shared[id]?.let { Setting(it, title ?: it.name, about ?: it.about, says) } }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).statusBarsPadding().padding(bottom = 180.dp)) {
        Head(name); Spacer(Modifier.height(8.dp))
        when (name) {
            "Account" -> {
                val counts by produceState<String?>(null, Store.online) { value = runCatching { Api.counts() }.getOrNull()?.let { "%,d songs · %,d albums · %,d artists".format(it.songs, it.albums, it.artists) } ?: "Can't reach your server" }
                val owner by produceState(false, Store.online) { value = runCatching { Api.owner() }.getOrDefault(false) }
                Column(Modifier.padding(16.dp, 8.dp)) { Text("Username", style = Body); Text(Store.userName, Modifier.padding(top = 2.dp), style = Small) }
                Column(Modifier.padding(16.dp, 8.dp)) { Text("Your library", style = Body); Text(counts ?: "Counting…", Modifier.padding(top = 2.dp), style = Small) }
                H2("Your server", 18.dp, 17.sp)
                if (owner) Opt("Look for new music", "Your server checks its folders for songs you've added") { ui.run("Your server is looking. New songs show up as it finds them.") { Api.rescan() } }
                Opt("Addresses", Store.online ?: "Can't reach your server") { ui.push("Addresses") }
                Box(Modifier.fillMaxWidth().padding(20.dp, 24.dp), Alignment.Center) { Pill("Log out", "line") { leave(ui) } }
            }
            "Content and display" -> {
                Opt("Look", L.name) { ui.push("Looks") }
                val tabs = listOf("Home", "Search", "Library"); fun tab(t: String) = t
                Opt("Open Kiku on", tab(Prefs.startTab)) { ui.pick("Open Kiku on", Prefs.startTab, tabs, ::tab, Prefs::useStartTab) }
                of("explicit", "Turn off to hide songs marked E"); of("asian", Asian.progress?.let { "Checking lyrics, $it%. Keep Kiku open until it's done." })
                H2("Lyrics", 18.dp, 17.sp)
                Toggle("Show lyrics on the player", "You can see them under the controls", Prefs.lyrics, Prefs::useLyrics)
                Toggle("Keep the screen on for lyrics", "While the lyrics page is open", Prefs.awake, Prefs::useAwake)
            }
            "Privacy and social" -> {
                of("quiet", "What you play isn't added to your history or play counts, and other devices can't see it")
                Opt("Clear recently opened", if (Store.recents.isEmpty()) "Nothing to clear" else "${Store.recents.size} on Home, Search and Library") { if (Store.recents.isEmpty()) ui.say("There's nothing to clear.") else asking = "recents" }
            }
            "Playback" -> {
                of("crossfade") { if (it == "Off") it else "Songs overlap by ${it.removeSuffix(" s")} seconds" }; of("gapless"); of("level"); of("endless", "When your music runs out, Kiku carries on with similar songs")
                new().forEach { Setting(it) }
                Text("The same on all your devices. The last change counts.", Modifier.padding(16.dp, 10.dp), style = Small)
            }
            "Apps and devices" -> {
                Opt("This phone's name", Store.deviceName) { ui.push("Name") }
                of("together", if (Store.together) "This phone joins what your other devices play" else "This phone plays its own music"); of("shared", "Your other devices can control the music on this phone")
            }
            "Data-saving and offline" -> {
                Toggle("Data saver", "On mobile data, songs play at up to 96 kbps and covers load smaller", Store.saver, ::saver)
                val held by produceState<Long?>(null, asking) { value = Pages.bytes() }
                H2("Downloads", 18.dp, 17.sp)
                Toggle("Download on Wi-Fi only", "Downloads are always original quality", Store.wifiOnly) { Store.useWifiOnly(it); Downloads.resume() }
                Toggle("Download songs you like", "Everything in Liked Songs is kept on this phone", Store.likedOffline) { Store.useLikedOffline(it); if (it) ui.run { Downloads.syncLiked() } }
                H2("Space on this phone", 18.dp, 17.sp)
                Opt("Downloads", if (Downloads.songs.isEmpty()) "Nothing downloaded" else "${tally(Downloads.songs.size)} · ${size(Downloads.bytes())}") { if (Downloads.songs.isEmpty() && Downloads.waiting.isEmpty()) ui.say("Nothing is downloaded yet.") else asking = "downloads" }
                Opt("Saved pages and covers", held?.let { "${size(it)}, so pages open without waiting" } ?: "Checking…") { asking = "pages" }
            }
            "Media quality" -> {
                of("quality", title = "Wi-Fi streaming quality") { if (it == "Original") kbps(0) else it }
                Opt("Mobile data quality", if (Store.saver) "${kbps(Store.awayKbps)}, held to 96 kbps by data saver" else kbps(Store.awayKbps)) { ui.pick("Mobile data quality", Store.awayKbps, RATES, ::kbps) { Store.useAway(it); Playback.refresh() } }
                Text("A new quality starts with the next song. Downloads are always original quality. Wi-Fi quality is the same on all your devices. Mobile data quality and data saver are only for this phone.", Modifier.padding(16.dp, 10.dp), style = Small)
            }
            else -> {
                Column(Modifier.fillMaxWidth().padding(16.dp, 20.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) { Logo(72.dp); Text("Kiku ${Host.version}", style = Strong); Text("Music engine ${Host.ENGINE}", style = Small) }
                LocalUpdates.current()
                Column(Modifier.padding(16.dp, 8.dp)) { Text("Songs and credits", style = Body); Text("From your own Jellyfin server and the tags in your files", Modifier.padding(top = 2.dp), style = Small) }
                Column(Modifier.padding(16.dp, 8.dp)) { Text("About the artist", style = Body); Text("From your server, or from English Wikipedia under CC BY-SA", Modifier.padding(top = 2.dp), style = Small) }
            }
        }
    }
    when (asking) {
        "downloads" -> Ask("Remove all downloads?", if (Store.likedOffline) "The songs stay on your server. This also turns off downloading songs you like." else "The songs stay on your server.", "Remove", "Keep", { asking = "" }) { Store.useLikedOffline(false); Downloads.clear() }
        "pages" -> Ask("Clear saved pages and covers?", "They load again from your server as you use Kiku. Your downloads stay.", "Clear", "Keep", { asking = "" }) { ui.run("Cleared") { Pages.clear(); Likes.changed() } }
        "recents" -> Ask("Clear recently opened?", "Your playlists, likes and play counts stay as they are.", "Clear", "Keep", { asking = "" }) { Store.forgetAll() }
    }
}
@Composable fun NameScreen() { val ui = LocalUi.current; var name by remember { mutableStateOf(Store.deviceName) }
    Column(Modifier.fillMaxSize().statusBarsPadding().imePadding()) { TopBar("This phone's name", onBack = { ui.back() }); Column(Modifier.padding(24.dp), Arrangement.spacedBy(22.dp)) {
        Field("Name", name, { name = it.take(40) }); Text("Your other devices show this name when they list where music can play.", style = Small)
        Pill("Save", modifier = Modifier.fillMaxWidth(), enabled = name.isNotBlank()) { Store.useName(name.trim()); Connect.redial(); ui.back() } } } }
