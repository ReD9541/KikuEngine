package com.personal.kiku

import android.content.*
import android.os.Build
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.*
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import androidx.media3.common.Player
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import androidx.compose.foundation.interaction.collectIsDraggedAsState

/** Opens the phone's own picker for speakers, headphones and TVs. */
fun pickDevice(c: Context) {
    fun open(i: Intent) = runCatching { c.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.isSuccess
    if (Build.VERSION.SDK_INT >= 34 && android.media.MediaRouter2.getInstance(c).showSystemOutputSwitcher()) return
    if (Build.VERSION.SDK_INT in 31..33) return c.sendBroadcast(Intent("com.android.systemui.action.LAUNCH_MEDIA_OUTPUT_DIALOG").setPackage("com.android.systemui").putExtra("package_name", c.packageName))
    if (!open(Intent("com.android.settings.panel.action.MEDIA_OUTPUT").putExtra("com.android.settings.panel.extra.PACKAGE_NAME", c.packageName))) open(Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS))
}
/** The cover's colour as bright as it can be with white words still readable on it. Covers that are nearly grey stay grey. */
@Composable fun lyricsColor(i: Item?): Color { val t = coverTint(i); L.lyrics?.let { return it }
    val c = FloatArray(3); android.graphics.Color.colorToHSV(t.toArgb(), c); val sat = minOf(maxOf(c[1], .75f), c[1] * 5); var v = .92f
    while (Color.hsv(c[0], sat, v).luminance() > .17f) v -= .02f; return Color.hsv(c[0], sat, v) }

fun looping() = when (Deck.repeat) { Player.REPEAT_MODE_ONE -> "Repeating this song"; Player.REPEAT_MODE_ALL -> "Repeating everything"; else -> "Repeat is off" }
@Composable fun Controls() = Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) { val ui = LocalUi.current; val off = if (L.light) L.sub else L.text
    ShuffleBtn(Deck.shuffle, if (Deck.shuffle) "Shuffle is on" else "Shuffle is off", off, 27.dp) { Deck.toggleShuffle() }
    IconBtn(Ic.previous, "Previous", L.knob, 42.dp) { Deck.prev() }
    BigPlay(64.dp, L.knob, L.knobInk)
    IconBtn(Ic.next, "Next", L.knob, 42.dp) { Deck.next() }
    ShuffleBtn(timing, if (timing) "Sleep timer is on" else "Sleep timer", off, 27.dp, Ic.timer) { ui.sheet = Sheet("Sleep") }
}
private val timing get() = Playback.sleepAt != null || Playback.sleepAfterSong
@Composable fun BigPlay(size: Dp, bg: Color, fg: Color) = Box(Modifier.size(size).clip(CircleShape).background(bg).clickable(role = Role.Button) { Deck.toggle() }, Alignment.Center) {
    if (Deck.buffering) CircularProgressIndicator(Modifier.size(size * .5f).semantics { contentDescription = "Loading" }, fg) else Icon(if (Deck.playing) Ic.pause else Ic.play, if (Deck.playing) "Pause" else "Play", Modifier.size(size * .58f), fg)
}
@Composable fun Modifier.pullDown(close: () -> Unit): Modifier = pointerInput(Unit) { var y = 0f; detectVerticalDragGestures({ y = 0f }, { if (y > 120) close() }) { _, d -> y += d } }

@Composable fun PlayerScreen() {
    val ui = LocalUi.current; val now = Deck.current ?: return SideEffect { ui.over.clear() }
    val tint = coverTint(now); val mid = L.mid; val soft = L.text.copy(alpha = .8f)
    // The last song's card stays, emptied, until the new words arrive. Taking it away would make the page shorter, and it would jump.
    val words = load(now.id) { part -> Api.lyrics(now, part) }; val lines = words.value.orEmpty(); var card by remember { mutableStateOf(false) }
    val sings = lines.isNotEmpty() || card && words.value == null && !words.failed; SideEffect { card = sings }
    val scroll = rememberScrollState(); var end by remember { mutableIntStateOf(Int.MAX_VALUE) }; val bar = with(LocalDensity.current) { 64.dp.roundToPx() }; val stuck by remember { derivedStateOf { scroll.value > end - bar } }
    BoxWithConstraints(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to tint, .62f to mid, 1f to L.bg))) { val roomy = maxHeight
        Column(Modifier.fillMaxSize().verticalScroll(scroll).systemBarsPadding()) {
            Row(Modifier.fillMaxWidth().pullDown { ui.back() }.padding(horizontal = 6.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                IconBtn(Ic.down, "Close player", size = 27.dp) { ui.back() }
                Text(Connect.remote?.let { "Playing on ${it.name}" } ?: Deck.source.ifEmpty { "Your library" }, Modifier.weight(1f), style = Strong.copy(fontSize = 14.sp), textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis)
                IconBtn(Ic.more, "More", size = 27.dp) { ui.show(now) } }
            Box(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = if (roomy > 760.dp) 30.dp else 14.dp), Alignment.Center) { Cover(now, Modifier.widthIn(max = minOf(420.dp, roomy * .46f)).aspectRatio(1f).pointerInput(Unit) { var x = 0f; var y = 0f; detectDragGestures({ x = 0f; y = 0f }, { if (y > 160 && y > kotlin.math.abs(x)) ui.back() else if (x < -120) Deck.next() else if (x > 120) Deck.prev() }) { _, d -> x += d.x; y += d.y } }, 1000, 8.dp) }
            Row(Modifier.padding(start = 24.dp, end = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Text(now.name, Modifier.basicMarquee(Int.MAX_VALUE, repeatDelayMillis = 3000, initialDelayMillis = 3000), style = Title, maxLines = 1); Marked(now.id, soft) { Text(now.artist, Modifier.clickable(onClickLabel = "Go to artist") { ui.openArtist(now) }.padding(vertical = 3.dp), style = Body, color = soft, maxLines = 1, overflow = TextOverflow.Ellipsis) } }
                SaveBtn(now, size = 30.dp) }
            Column(Modifier.padding(horizontal = 24.dp, vertical = 4.dp)) { SeekBar(sub = soft) }
            Box(Modifier.onPlaced { end = (it.positionInParent().y + it.size.height).toInt() }) { Controls() }
            Row(Modifier.padding(horizontal = 12.dp)) {
                DeviceButton { ui.sheet = Sheet("Devices") }; Spacer(Modifier.weight(1f)); IconBtn(Ic.queue, "Queue", size = 26.dp) { ui.cover("Queue") } }
            if (Prefs.lyrics && sings) LyricsCard(lines, lyricsColor(now), { ui.slot = it }) { ui.cover("Lyrics") }
            now.artistId?.let { AboutCard(it, now.main, "About the artist"); MoreCard(now) }
            CreditsCard(now); Spacer(Modifier.height(16.dp))
        }
        AnimatedVisibility(stuck, enter = slideInVertically(tween(180)) { -it }, exit = slideOutVertically(tween(160)) { -it }) { StuckBar(now, if (L.light) L.hue!! else L.mini ?: lerp(tint, Color.Black, .15f)) { ui.scope.launch { scroll.animateScrollTo(0) } } }
    }
}
/** The song and its play button, at the top once the player's own controls have scrolled away. Tapping it goes back up to them. */
@Composable private fun StuckBar(now: Item, bg: Color, up: () -> Unit) { val ink = if (L.light) L.text else Color.White; val ui = LocalUi.current
    Column(Modifier.fillMaxWidth().background(bg).pullDown { ui.back() }.clickable(onClickLabel = "Back to the controls", onClick = up).statusBarsPadding()) {
        Row(Modifier.height(62.dp).padding(start = 16.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) { Text(now.name, style = Body, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis); Marked(now.id, ink.copy(alpha = .75f)) { Text(now.artist, Modifier.padding(top = 1.dp), style = Small, color = ink.copy(alpha = .75f), maxLines = 1, overflow = TextOverflow.Ellipsis) } }
            SaveBtn(now, ink, 26.dp); IconBtn(if (Deck.playing || Deck.buffering) Ic.pause else Ic.play, if (Deck.playing) "Pause" else "Play", if (L.light) L.accent else ink, 30.dp) { Deck.toggle() } }
        MiniBar(Modifier, if (L.light) L.accent else Color.White) } }

@Composable private fun CardTitle(text: String, all: (() -> Unit)? = null) = Row(Modifier.fillMaxWidth().heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically) { Text(text, Modifier.weight(1f).semantics { heading() }, style = Strong)
    if (all != null) Text("Show all", Modifier.clip(CircleShape).clickable(role = Role.Button, onClick = all).padding(horizontal = 4.dp, vertical = 8.dp), style = Strong.copy(fontSize = 14.sp), color = L.accent) }
/** Other albums by the artist that is playing. */
@Composable private fun MoreCard(now: Item) { val ui = LocalUi.current
    val more = load(now.artistId, ui.version) { Api.items("MusicAlbum", "ProductionYear,SortName", true, 20, albumArtist = now.artistId) }.value.orEmpty().filter { it.id != now.albumId }.take(3); if (more.isEmpty()) return
    Column(Modifier.padding(16.dp, 8.dp).fillMaxWidth().panel().padding(top = 10.dp, bottom = 8.dp)) { Box(Modifier.padding(horizontal = 16.dp)) { CardTitle("Discover more by ${now.main}") { ui.openArtist(now) } }
        more.forEach { a -> Line(a.name, listOfNotNull("Album", a.year?.toString()).joinToString(" • "), { Cover(a, Modifier.size(64.dp), 240) }, onLong = { ui.show(a) }, end = { SaveBtn(a) }) { ui.open(a) } } } }
@Composable private fun credits(id: String) = load(id) { Credits.of(id) }.value.orEmpty()
/** Who made the song, as far as its tags say. */
@Composable private fun CreditsCard(now: Item) { val ui = LocalUi.current; val all = credits(now.id); if (all.isEmpty()) return
    Column(Modifier.padding(16.dp, 8.dp).fillMaxWidth().panel().padding(16.dp, 10.dp)) { CardTitle("Credits", if (all.size > 3) ({ ui.sheet = Sheet("Credits", now) }) else null); all.take(3).forEach { CreditRow(it) } } }
@Composable private fun CreditRow(c: Credit, done: () -> Unit = {}) { val ui = LocalUi.current
    Row(Modifier.fillMaxWidth().then(if (c.id != null) Modifier.clickable(onClickLabel = "Go to artist") { done(); ui.openArtist(Item(c.id!!, c.name, "Audio", c.name, c.id, lead = c.name)) } else Modifier).heightIn(min = 58.dp), verticalAlignment = Alignment.CenterVertically) {
        Two(c.name, c.roles.joinToString(" • ")); c.id?.let { id -> if (c.roles[0] == "Main Artist") FollowBtn(artist(id) ?: Item(id, c.name, "MusicArtist", imageId = id)) } } }

/** How see-through the lines before and after the one being sung are. */
private const val DIM = .6f
/** The line being sung: the last one that has started. The page is redrawn when the line changes, not every time the clock moves. It sleeps until the next line, but looks up twice a second in case the song was moved. */
@Composable private fun sung(lines: List<LyricLine>): State<Int> = produceState(-1, lines) { if (lines.any { it.ms != null }) while (true) {
    val at = Deck.exact + 150; value = lines.indexOfLast { (it.ms ?: Long.MAX_VALUE) <= at }
    kotlinx.coroutines.delay(((lines.firstOrNull { (it.ms ?: Long.MIN_VALUE) > at }?.ms ?: Long.MAX_VALUE) - at).coerceIn(30, 500)) } }
/** The next few lines, on the player. Only its button opens the lyrics page. */
@Composable private fun LyricsCard(lines: List<LyricLine>, bg: Color, place: (androidx.compose.ui.geometry.Rect) -> Unit, open: () -> Unit) { val at by sung(lines)
    // At the end the last five lines stay, so the card never runs empty while the song plays out.
    val said = remember(lines) { lines.indices.filter { lines[it].text.isNotBlank() } }; val from = said.indexOfFirst { it >= at }.let { if (it < 0) said.size else it }.coerceAtMost((said.size - 5).coerceAtLeast(0))
    Column(Modifier.padding(16.dp, 14.dp, 16.dp, 0.dp).fillMaxWidth().onGloballyPositioned { place(it.boundsInRoot()) }.panel(bg).padding(18.dp)) { Text("", Modifier.clearAndSetSemantics {}, style = Strong.copy(fontSize = 15.sp))
        Text(buildAnnotatedString { said.drop(from).take(5).forEachIndexed { k, n -> if (k > 0) append("\n"); withStyle(SpanStyle(Color.White.copy(alpha = if (lines[n].ms == null || n == at) 1f else DIM))) { append(lines[n].text) } } },
            Modifier.padding(top = 12.dp), style = Heading.copy(fontSize = 22.sp, lineHeight = 31.sp), minLines = 5, maxLines = 5, overflow = TextOverflow.Ellipsis)
        Box(Modifier.padding(top = 16.dp).heightIn(min = 38.dp).clip(CircleShape).background(Color.White).clickable(role = Role.Button, onClick = open).padding(horizontal = 18.dp, vertical = 9.dp), Alignment.Center) { Text("Show lyrics", style = Strong.copy(fontSize = 14.sp), color = if (L.light) L.accent else Color(0xFF0B0B0B)) } } }
/** The devices button, with the name of wherever the music plays when that isn't the phone's own speaker. */
@Composable private fun DeviceButton(open: () -> Unit) { LaunchedEffect(Unit) { Playback.findOutput() }; val away = Connect.remote; val out = Playback.output; val name = away?.name ?: out?.name; val tint = if (name != null) L.accent else L.text
    Row(Modifier.heightIn(min = 48.dp).widthIn(48.dp, 190.dp).clip(CircleShape).clickable(role = Role.Button, onClick = open).semantics { contentDescription = if (name != null) "Devices, playing on $name" else "Devices" }.padding(horizontal = 12.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
        Icon(if (away != null || out == null) Ic.cast else if (out.headphones) Ic.headphones else Ic.speaker, null, Modifier.size(24.dp), tint); if (name != null) Text(name, style = Small.copy(fontWeight = FontWeight.Bold), color = tint, maxLines = 1, overflow = TextOverflow.Ellipsis) } }

@Composable fun LyricsScreen() {
    val ui = LocalUi.current; val now = Deck.current ?: return SideEffect { ui.over.clear() }; val bg = lyricsColor(now)
    val view = androidx.compose.ui.platform.LocalView.current; DisposableEffect(Prefs.awake) { view.keepScreenOn = Prefs.awake; onDispose { view.keepScreenOn = false } }
    Column(Modifier.fillMaxSize().background(bg).systemBarsPadding()) {
        Row(Modifier.fillMaxWidth().pullDown { ui.back() }.padding(6.dp, 4.dp), verticalAlignment = Alignment.CenterVertically) { IconBtn(Ic.down, "Close lyrics", Color.White, 27.dp) { ui.back() }
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) { Text(now.name, style = Strong.copy(fontSize = 15.sp), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis); Marked(now.id, Color.White) { Text(now.artist, style = Small, color = Color.White, maxLines = 1) } }; Spacer(Modifier.width(48.dp)) }
        Box(Modifier.weight(1f)) { load(now.id) { part -> Api.lyrics(now, part) }.Show({}) { lines ->
            if (lines.isEmpty()) Text("Your server has no lyrics for this song.", Modifier.padding(24.dp, 34.dp), style = Heading.copy(fontSize = 27.sp, lineHeight = 34.sp), color = Color.White) else {
                val state = rememberLazyListState(); val synced = lines.any { it.ms != null }; val at by sung(lines); val held by state.interactionSource.collectIsDraggedAsState(); var placed by remember { mutableStateOf(false) }
                LaunchedEffect(at) { if (at < 0 || held) return@LaunchedEffect
                    val spot = snapshotFlow { state.layoutInfo.viewportSize.height }.first { it > 0 } * 3 / 10; val seen = state.layoutInfo.visibleItemsInfo.firstOrNull { it.index == at }
                    if (!placed) state.scrollToItem(at, -spot) else if (seen != null) state.animateScrollBy((seen.offset - spot).toFloat(), tween(500)) else state.animateScrollToItem(at, -spot); placed = true }
                LazyColumn(Modifier.fillMaxSize(), state, contentPadding = PaddingValues(top = 26.dp, bottom = 200.dp)) {
                    if (!synced) item { Text("These lyrics aren't synced to the song yet.", Modifier.padding(24.dp, 0.dp, 24.dp, 14.dp), style = Strong.copy(fontSize = 15.sp), color = Color.White.copy(alpha = .75f)) }
                    itemsIndexed(lines) { n, l -> val shown by animateFloatAsState(if (l.ms == null || n == at) 1f else DIM, tween(300), label = "line")
                    if (l.text.isBlank() && !synced) Spacer(Modifier.height(22.dp)) else Text(l.text.ifBlank { "♪" }, Modifier.fillMaxWidth().clickable(l.ms != null) { Deck.seek(l.ms!!) }.semantics { selected = n == at }.padding(24.dp, 9.dp).graphicsLayer { alpha = shown }, style = Heading.copy(fontSize = 27.sp, lineHeight = 34.sp), color = Color.White) } }
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(64.dp).background(Brush.verticalGradient(listOf(bg.copy(alpha = 0f), bg))))
            } } }
        Column(Modifier.padding(24.dp, 6.dp, 24.dp, 14.dp), horizontalAlignment = Alignment.CenterHorizontally) { SeekBar(Color.White, Color.White); BigPlay(62.dp, Color.White, if (L.light) L.accent else Color(0xFF0B0B0B)) }
    }
}

/** How much of the screen the queue covers when it opens. Pulling it up shows more. */
private const val HALF = .64f
/** The queue, in a panel over the player. [leaving] sends it back down, then it calls [gone]. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun QueueScreen(leaving: Boolean, gone: () -> Unit) {
    val ui = LocalUi.current; val now = Deck.current ?: return SideEffect { ui.over.clear() }; val picked = Deck.picked; val state = rememberLazyListState(); val scope = rememberCoroutineScope()
    val rest = Deck.queue.drop(Deck.index + 1 + picked.size); val from = Deck.source.ifEmpty { "Your library" }
    // One flat list of headings and songs, so a song can be dragged from one part to the other.
    val rows: List<Any> = (if (picked.isEmpty()) emptyList() else listOf<Any>(PICKED) + picked) + (if (rest.isEmpty()) emptyList() else listOf(if (Connect.remote == null && Playback.isSimilar(rest[0])) SIMILAR else if (Deck.shuffle) "Shuffling from: $from" else "Next from: $from") + rest)
    fun at(uid: Any) = Deck.queue.indexOfFirst { it.uid == uid }
    val drag = rememberReorder(state) { a, b -> Deck.move(at(a), at(b)) }
    val up = remember { Animatable(0f) }; val shape = if (L.trim != null) RectangleShape else RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp)
    LaunchedEffect(leaving) { if (leaving) { up.animateTo(0f, tween(220)); gone() } else up.animateTo(HALF, tween(300, easing = FastOutSlowInEasing)) }
    val bg = if (L.light) L.bg else if (L.hue != null) L.card else lerp(Color(0xFF1C1C1C), coverTint(now), .45f)
    BoxWithConstraints(Modifier.fillMaxSize()) { val tall = constraints.maxHeight.toFloat()
        Box(Modifier.fillMaxSize().drawBehind { drawRect(Color.Black, alpha = (up.value / HALF).coerceIn(0f, 1f) * .6f) }.clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null, onClickLabel = "Close queue") { ui.back() })
        // The page is laid out for the height it is resting at or pulled to, so its buttons stay in sight.
        Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth().statusBarsPadding().layout { m, c -> val h = (tall * maxOf(up.value, HALF)).toInt().coerceAtMost(c.maxHeight); val p = m.measure(c.copy(minHeight = h, maxHeight = h)); layout(p.width, h) { p.place(0, (tall * (HALF - up.value).coerceAtLeast(0f)).toInt()) } }
            .clip(shape).background(bg).then(if (L.light) Modifier.scenery() else Modifier).clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) {
            Column(Modifier.fillMaxWidth().pointerInput(Unit) { val speed = androidx.compose.ui.input.pointer.util.VelocityTracker()
                fun settle(v: Float) { val to = if (v > 900 && up.value <= HALF || up.value < HALF - .14f && v > -900) 0f else if (v < -900 || v <= 900 && up.value > (1 + HALF) / 2) 1f else HALF; if (to == 0f) ui.back() else scope.launch { up.animateTo(to, tween(220)) } }
                detectVerticalDragGestures({ speed.resetTracking() }, { settle(speed.calculateVelocity().y) }, { settle(0f) }) { p, d -> speed.addPosition(p.uptimeMillis, androidx.compose.ui.geometry.Offset(0f, -up.value * tall)); scope.launch { up.snapTo((up.value - d / tall).coerceIn(0f, 1f)) } } }) {
                L.trim?.let { Box(Modifier.fillMaxWidth().height(2.dp).background(it)) }
                Box(Modifier.padding(top = 10.dp).size(38.dp, 4.dp).clip(CircleShape).background(L.line).align(Alignment.CenterHorizontally))
                Text("Queue", Modifier.padding(16.dp, 10.dp, 16.dp, 0.dp).semantics { heading() }, style = Heading.copy(fontSize = 19.sp))
                Text(buildAnnotatedString { append("Playing "); withStyle(SpanStyle(L.text)) { append(from) } }, Modifier.padding(16.dp, 3.dp, 16.dp, 6.dp), style = Small.copy(fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                SongRow(now, {}, menu = { ui.show(now) }) { Box(Modifier.padding(end = 12.dp)) { BigPlay(38.dp, L.knob, L.knobInk) } }
            }
            LazyColumn(Modifier.weight(1f), state, contentPadding = PaddingValues(bottom = 12.dp)) {
                if (rows.isEmpty()) item { Text("Nothing comes after this song.", Modifier.padding(16.dp, 14.dp), style = Small.copy(fontSize = 14.sp)) }
                items(rows, key = { if (it is Item) it.uid else it }, contentType = { if (it is Item) "drag" else "fixed" }) { r -> when (r) {
                    is String -> Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp).heightIn(min = 40.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { if (r.startsWith("Shuffling")) Icon(Ic.shuffle, null, Modifier.size(18.dp), L.sub); Text(r, Modifier.weight(1f).semantics { heading() }, style = Small.copy(fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis); if (r == PICKED && picked.any { it.manual }) TextButton({ Deck.clearPicked() }) { Text("Clear queue", style = Small.copy(fontWeight = FontWeight.Bold)) } }
                    is Item -> { val swipe = rememberSwipeToDismissBoxState(confirmValueChange = { it == SwipeToDismissBoxValue.Settled || at(r.uid).let { n -> if (n > 0) Deck.removeAt(n); at(r.uid) < 0 } })
                        SwipeToDismissBox(swipe, { if (swipe.dismissDirection == SwipeToDismissBoxValue.EndToStart) Box(Modifier.fillMaxSize().background(L.danger.copy(alpha = .25f)).padding(horizontal = 20.dp), Alignment.CenterEnd) { Text("Remove", style = Strong) } }, Modifier.dragged(drag, r.uid), enableDismissFromStartToEnd = false) { Box(if (swipe.dismissDirection == SwipeToDismissBoxValue.EndToStart) Modifier.background(bg) else Modifier) {
                            SongRow(r, { Deck.jump(at(r.uid)) }, sub = r.artist, menu = { ui.show(r, uid = r.uid) }) { Handle(drag, r.uid, r.name, { at(r.uid).let { Deck.move(it, it - 1) } }, { at(r.uid).let { Deck.move(it, it + 1) } }) } } } }
                } }
            }
            Row(Modifier.fillMaxWidth().padding(16.dp, 8.dp, 16.dp, 10.dp).windowInsetsPadding(WindowInsets.navigationBars.union(WindowInsets(bottom = 16.dp))), Arrangement.spacedBy(8.dp)) {
                Tool("Shuffle", Ic.shuffle, Deck.shuffle, if (Deck.shuffle) "Shuffle is on" else "Shuffle is off") { Deck.toggleShuffle() }
                Tool("Repeat", if (Deck.repeat == Player.REPEAT_MODE_ONE) Ic.repeatOne else Ic.repeat, Deck.repeat != Player.REPEAT_MODE_OFF, looping()) { Deck.cycleRepeat() }
                Tool("Timer", Ic.timer, timing, if (timing) "Sleep timer is on" else "Sleep timer") { ui.sheet = Sheet("Sleep") }
            }
        }
    }
}
private const val PICKED = "Next in queue"
@Composable private fun RowScope.Tool(name: String, icon: androidx.compose.ui.graphics.vector.ImageVector, on: Boolean, says: String, f: () -> Unit) { val ink = if (on) L.accent else L.text
    Column(Modifier.weight(1f).height(62.dp).clip(RoundedCornerShape(10.dp)).background(if (L.light) L.high else Color.White.copy(alpha = .1f)).semantics(true) { contentDescription = says }.clickable(role = Role.Button, onClick = f), Arrangement.Center, Alignment.CenterHorizontally) { Icon(icon, null, Modifier.size(26.dp), ink); Text(name, Modifier.padding(top = 3.dp), style = Small.copy(fontWeight = FontWeight.Medium), color = ink) } }

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun BottomSheet(s: Sheet) { val ui = LocalUi.current; val close = { ui.sheet = null }
    @Composable fun row(t: String, icon: androidx.compose.ui.graphics.vector.ImageVector, sub: String? = null, color: Color = L.text, f: () -> Unit) = MenuRow(t, icon, sub, color) { close(); f() }
    ModalBottomSheet(close, sheetState = rememberModalBottomSheetState(true), containerColor = L.card, shape = if (L.trim != null) RectangleShape else RoundedCornerShape(topStart = if (L.light) 24.dp else 14.dp, topEnd = if (L.light) 24.dp else 14.dp),
        dragHandle = { Column(horizontalAlignment = Alignment.CenterHorizontally) { L.trim?.let { Box(Modifier.fillMaxWidth().height(2.dp).background(it)) }; Box(Modifier.padding(top = 10.dp, bottom = 14.dp).size(38.dp, 4.dp).clip(CircleShape).background(L.line)) } }) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(bottom = 18.dp)) { when (s.kind) {
            "Menu" -> Menu(s, close)
            "Devices" -> Devices(close)
            "Credits" -> { Text("Credits", Modifier.fillMaxWidth().padding(bottom = 6.dp).semantics { heading() }, style = Heading.copy(fontSize = 19.sp), textAlign = TextAlign.Center); Text(s.item!!.name, Modifier.fillMaxWidth().padding(20.dp, 0.dp, 20.dp, 6.dp), style = Small.copy(fontSize = 14.sp), textAlign = TextAlign.Center)
                Column(Modifier.padding(horizontal = 20.dp)) { credits(s.item.id).forEach { CreditRow(it, close) } } }
            "Sleep" -> { Text("Stop the music in", Modifier.fillMaxWidth().padding(bottom = 10.dp).semantics { heading() }, style = Heading.copy(fontSize = 19.sp), textAlign = TextAlign.Center)
                SLEEPS.forEach { (t, m) -> row(t, Ic.timer) { Deck.sleep(m); ui.say(if (m == 0) "Stopping after this song" else "Stopping in $t") } }
                if (Connect.remote != null) row("Turn off timer", Ic.close) { Deck.sleep(null) } else if (Playback.sleepAt != null || Playback.sleepAfterSong) row("Turn off timer", Ic.close, Playback.sleepAt?.let { "${((it - System.currentTimeMillis()) / 60_000).coerceAtLeast(0) + 1} minutes left" } ?: "On until this song ends") { Playback.sleep(null) } }
            "Create" -> { row("Playlist", Ic.note, "Start empty and add songs") { ui.cover("NewPlaylist") }
                row("Surprise mix", Ic.mix, "100 random songs from your library") { ui.surprise() }
                row("Mix from Liked Songs", Ic.heart, "Songs that go with what you love") { ui.run { val l = Api.items("Audio", "Random", filters = "IsFavorite", limit = 3); if (l.isEmpty()) ui.say("Like a few songs first.") else Deck.play(l.flatMap { Api.mix(it.id) }.distinctBy { it.id }.shuffled(), from = "Mix from Liked Songs") } } }
            else -> { Text(s.title, Modifier.padding(20.dp, 0.dp, 20.dp, 8.dp).semantics { heading() }, style = Strong.copy(fontSize = 15.sp))
                s.options.forEach { (t, on, f) -> Row(Modifier.fillMaxWidth().semantics { selected = on; role = Role.RadioButton }.clickable { close(); f() }.padding(horizontal = 20.dp).heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) { Text(t, Modifier.weight(1f), style = Body, color = if (on) L.accent else L.text); if (on) Icon(Ic.check, null, tint = L.accent) } } }
        } }
    }
}
/** Where the music plays: this phone, or anything else signed in to your server that can play. */
@Composable private fun Devices(close: () -> Unit) { val ctx = LocalContext.current; val away = Connect.remote
    DisposableEffect(Unit) { Connect.choosing = true; onDispose { Connect.choosing = false } }
    @Composable fun row(name: String, icon: androidx.compose.ui.graphics.vector.ImageVector, on: Boolean, sub: String?, f: () -> Unit) = Box(Modifier.semantics { selected = on }) { MenuRow(name, icon, sub, if (on) L.accent else L.text, if (on) { { Icon(Ic.check, null, tint = L.accent) } } else null) { close(); f() } }
    Text("Where the music plays", Modifier.fillMaxWidth().padding(bottom = 10.dp).semantics { heading() }, style = Heading.copy(fontSize = 19.sp), textAlign = TextAlign.Center)
    LaunchedEffect(Unit) { while (true) { Playback.findOutput(); kotlinx.coroutines.delay(1000) } }
    val out = Playback.output; row(out?.name ?: "This phone", if (out == null) Ic.phone else if (out.headphones) Ic.headphones else Ic.speaker, away == null, if (out == null) null else "Connected to this phone") { Connect.moveTo(null) }
    Connect.others.forEach { d -> row(d.name, if (d.kiku) Ic.phone else Ic.speaker, d.id == away?.id, d.item?.let { (if (d.playing) "Playing " else "Paused on ") + it.name }) { Connect.moveTo(d) }; if (away != null && d.id == away.id) VolumeBar(away) }
    if (Connect.others.isEmpty()) Text("Open Kiku on your other phone and it shows up here.", Modifier.padding(horizontal = 20.dp, vertical = 10.dp), style = Small)
    HorizontalDivider(Modifier.padding(vertical = 8.dp), color = L.track)
    if (away?.tunes == true) { val ui = LocalUi.current; fun open(page: String) { close(); ui.push("Set", Item(page, page, "Set")) }
        MenuRow("Playback settings", Ic.volume, "Crossfade and more, also for ${away.name}") { open("Playback") }
        MenuRow("Streaming quality", Ic.bars, "On Wi-Fi, also for ${away.name}") { open("Media quality") } }
    MenuRow("Speakers and headphones", Ic.speaker, "Bluetooth and speakers for this phone") { close(); pickDevice(ctx) }
}
/** Kiku's picture for each line of the engine's menu, and the one for when it is so already. */
private val ICONS = mapOf("like" to (Ic.addCircle to Ic.checkOn), "playlist" to (Ic.plus to Ic.plus), "remove" to (Ic.minusCircle to Ic.minusCircle), "next" to (Ic.next to Ic.next), "queue" to (Ic.queue to Ic.queue), "download" to (Ic.download to Ic.downloadOn), "mix" to (Ic.mix to Ic.mix), "album" to (Ic.album to Ic.album), "artist" to (Ic.person to Ic.person), "sleep" to (Ic.timer to Ic.timer))
@Composable private fun Menu(s: Sheet, close: () -> Unit) { val ui = LocalUi.current; val i = s.item!!; val song = i.type == "Audio"
    Row(Modifier.padding(horizontal = 20.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Cover(i, Modifier.size(50.dp), 180); Two(i.name, if (song) listOf(i.artist, i.album).filter { it.isNotEmpty() }.joinToString(" • ") else tagged(i)) }
    HorizontalDivider(Modifier.padding(top = 12.dp, bottom = 8.dp), color = L.track)
    ui.acts(i, s.list, s.uid).forEach { a ->
        if (a.id == "sleep") MenuRow("Repeat", if (Deck.repeat == Player.REPEAT_MODE_ONE) Ic.repeatOne else Ic.repeat, looping(), if (Deck.repeat != Player.REPEAT_MODE_OFF) L.accent else L.text) { Deck.cycleRepeat() }
        MenuRow(a.name, ICONS[a.id]?.let { if (a.on) it.second else it.first } ?: Ic.note, color = if (a.danger) L.danger else if (a.on && a.id == "like") L.accent else L.text) { close(); when (a.id) { "album" -> ui.openAlbum(i); "artist" -> ui.openArtist(i); else -> a.run() } }
    }
}

@Composable fun NewPlaylistScreen(songs: List<Item>) { val ui = LocalUi.current; var name by remember { mutableStateOf("") }; val f = remember { androidx.compose.ui.focus.FocusRequester() }; LaunchedEffect(Unit) { f.requestFocus() }
    Column(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(L.hue ?: Color(0xFF4D4D4D), L.bg))).systemBarsPadding().imePadding().padding(28.dp), Arrangement.spacedBy(30.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Text("Give your playlist a name", style = Heading.copy(fontSize = 22.sp)); NameLine(name, { name = it }, 32.sp, Modifier.focusRequester(f))
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { Pill("Cancel", "line") { ui.back() }; Pill("Create", enabled = name.isNotBlank()) { val n = name.trim(); ui.back(); ui.run { val id = Api.createPlaylist(n, songs.map { it.id }); Likes.changed(); if (songs.isEmpty()) ui.open(Item(id, n, "Playlist")) else { ui.over.removeAll { it.kind == "AddTo" }; ui.say("Added to $n") } } } } } }
@Composable fun NameLine(v: String, set: (String) -> Unit, size: TextUnit, modifier: Modifier = Modifier) = Column { BasicTextField(v, set, modifier.fillMaxWidth().semantics { contentDescription = "Playlist name" }, textStyle = Title.copy(fontSize = size, textAlign = TextAlign.Center), singleLine = true, cursorBrush = SolidColor(L.accent)); HorizontalDivider(Modifier.padding(top = 8.dp), color = L.line) }

/** What the message says after songs were put in and taken out of lists. Null when nothing changed. */
fun moved(put: List<String>, out: List<String>): String? { fun say(l: List<String>) = l.singleOrNull() ?: "${l.size} playlists"
    return when { put.isEmpty() && out.isEmpty() -> null; out.isEmpty() -> "Added to ${say(put)}"; put.isEmpty() -> "Removed from ${say(out)}"; else -> "Added to ${say(put)}, removed from ${say(out)}" } }

@Composable fun AddToScreen(songs: List<Item>) { val ui = LocalUi.current; val one = songs.singleOrNull(); var find by remember { mutableStateOf("") }
    /** What you ticked or unticked here; anything else is left as it is. */
    val picks = remember { mutableStateMapOf<String, Boolean>() }; val inside = remember { mutableStateMapOf<String, String?>() }; val names = remember { hashMapOf(LIKED.id to LIKED.name) }
    @Composable fun Tick(on: Boolean) = Box(Modifier.size(25.dp).clip(CircleShape).background(if (on) L.accent else Color.Transparent).then(if (on) Modifier else Modifier.border(2.dp, L.line, CircleShape)), Alignment.Center) { if (on) Icon(Ic.check, "In this playlist", Modifier.size(18.dp), L.onAccent) }
    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
        TopBar("Add to playlist", onBack = { ui.back() })
        Box(Modifier.fillMaxWidth().padding(vertical = 10.dp), Alignment.Center) { Pill("New playlist", "solid") { ui.cover("NewPlaylist", songs = songs) } }
        SearchBox(find, { find = it }, "Find a playlist", Modifier.padding(16.dp, 4.dp))
        Box(Modifier.weight(1f)) { load("pick", ui.version) { Api.items("Playlist", "DateCreated", true, 300) }.Show { all -> LazyColumn(contentPadding = PaddingValues(vertical = 8.dp)) {
            if (one != null && find.isBlank()) item { val on = picks[LIKED.id] ?: ui.liked(one); Line(LIKED.name, "Playlist", { Cover(LIKED, Modifier.size(54.dp)) }, end = { Tick(on) }) { picks[LIKED.id] = !on } }
            items(all.filter { it.name.contains(find.trim(), true) }, key = { it.id }) { p ->
                if (one != null) LaunchedEffect(p.id) { if (p.id !in inside) runCatching { inside[p.id] = Api.playlistTracks(p.id).firstOrNull { it.id == one.id }?.entryId } }
                val on = picks[p.id] ?: (inside[p.id] != null); Line(p.name, tally(p.count), { Cover(p, Modifier.size(54.dp), 160) }, end = { Tick(on) }) { picks[p.id] = !on; names[p.id] = p.name } }
        } } }
        Box(Modifier.fillMaxWidth().padding(12.dp), Alignment.Center) { Pill("Done") { ui.back(); val todo = picks.toMap(); if (todo.isNotEmpty()) ui.run { val put = mutableListOf<String>(); val out = mutableListOf<String>(); var twice = false
            for ((p, on) in todo) when { p == LIKED.id -> if (on != ui.liked(one!!)) { Likes.set(one, on); (if (on) put else out).add(LIKED.name) }; on && inside[p] == null -> { val had = Api.playlistTracks(p, true).mapTo(HashSet()) { it.id }; val new = songs.map { it.id }.filter(had::add); if (new.isNotEmpty()) { Api.addToPlaylist(p, new); put.add(names.getValue(p)) } }; !on -> inside[p]?.let { if (Api.playlistTracks(p, true).count { it.id == one?.id } > 1) twice = true else { Api.removeFromPlaylist(p, it); out.add(names.getValue(p)) } } }
            Likes.changed(); if (twice) ui.say(TWICE) else moved(put, out)?.let(ui::say) ?: if (todo.any { it.value }) ui.say("Already in ${todo.filterValues { it }.keys.singleOrNull()?.let(names::getValue) ?: "these playlists"}") else Unit
            if (LIKED.name in put) runCatching { Downloads.syncLiked() } } } }
    } }

@Composable fun AddSongsScreen(list: Item) { val ui = LocalUi.current; var text by remember { mutableStateOf("") }; val added = remember { mutableStateListOf<String>() }; LaunchedEffect(Unit) { runCatching { added.addAll(Api.playlistTracks(list.id, true).map { it.id }) } }; val close = { ui.back(); if (added.isNotEmpty()) Likes.changed() }
    androidx.activity.compose.BackHandler { close() }
    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) { TopBar("Add to ${list.name}", Ic.close, "Done", close); SearchBox(text, { text = it }, "Search for songs", Modifier.padding(16.dp, 4.dp), true)
        load("add", text, mine = { it.first == text }) { text to if (text.isBlank()) Api.items("Audio", "DatePlayed", true, 40, filters = "IsPlayed") else { typed(); Api.items("Audio", limit = 60, search = text.trim()) } }.Show(mine = { it.first == text }) { (_, songs) -> LazyColumn { if (songs.isEmpty()) item { Notice(if (text.isBlank()) "Search your library for songs to add." else "Nothing matches “${text.trim()}”.") }
            items(songs, key = { it.id }) { s -> val on = s.id in added; Line(s.name, s.artist, { Cover(s, Modifier.size(48.dp), 160) }, end = { Icon(if (on) Ic.checkOn else Ic.addCircle, if (on) "Added" else "Add ${s.name}", Modifier.size(28.dp), if (on) L.accent else L.text) }) { if (!on) { added.add(s.id); scopeAdd(ui, list, s, added) } } } } } } }
private fun scopeAdd(ui: Ui, list: Item, s: Item, added: MutableList<String>) = ui.run { try { Api.addToPlaylist(list.id, listOf(s.id)); ui.say("Added to ${list.name}") } catch (e: Exception) { added.remove(s.id); throw e } }

@Composable fun EditPlaylistScreen(list: Item, songs: List<Item>) { val ui = LocalUi.current; var name by remember { mutableStateOf(list.name) }; val rows = remember { songs.filter { it.entryId != null }.mapIndexed { n, s -> s.copy(uid = n + 1L) }.toMutableStateList() }; var asking by remember { mutableStateOf(false) }; var saving by remember { mutableStateOf(false) }
    val state = rememberLazyListState(); var open by remember { mutableStateOf(true) }; DisposableEffect(Unit) { onDispose { open = false } }
    // A song that is in the playlist twice has the same entry both times, so rows go by a number of their own.
    fun at(k: Any) = rows.indexOfFirst { it.uid == k }
    fun move(a: Int, b: Int) { if (a in rows.indices && b in rows.indices) rows.add(b, rows.removeAt(a)) }
    val drag = rememberReorder(state) { a, b -> move(at(a), at(b)) }
    fun save() { saving = true; ui.scope.launch { try {
        if (name.trim() != list.name && name.isNotBlank()) Api.renamePlaylist(list.id, name.trim())
        var now = songs.mapNotNull { it.entryId }.toMutableList(); val want = rows.map { it.entryId!! }
        (now - want.toSet()).forEach { Api.removeFromPlaylist(list.id, it); now.remove(it) }
        // With repeated songs the server may move the other copy, so look at what it made of it and go over it again.
        for (pass in 1..8) {
            want.forEachIndexed { n, e -> if (now[n] != e) { Api.movePlaylistItem(list.id, e, n); now.remove(e); now.add(n, e) } }
            if (want.distinct().size == want.size) break
            now = Api.playlistTracks(list.id, true).mapNotNull { it.entryId }.toMutableList(); if (now == want || now.size != want.size) break
        }
        Likes.changed(); if (open) ui.back() } catch (e: Exception) { Likes.changed(); ui.say("Couldn't save everything. Check the connection and try again.") }; saving = false } }
    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
        TopBar("Edit playlist", Ic.close, "Cancel", { ui.back() }) { TextButton(::save, enabled = !saving) { Text(if (saving) "Saving" else "Save", style = Strong.copy(fontSize = 15.sp), color = L.accent) } }
        LazyColumn(Modifier.weight(1f), state) {
            item { Column(Modifier.fillMaxWidth().padding(28.dp, 12.dp), Arrangement.spacedBy(20.dp), Alignment.CenterHorizontally) { Box(Modifier.size(150.dp)) { if (list.imageId == null && rows.isNotEmpty()) Quad(rows.toList()) else Cover(list, Modifier.fillMaxSize(), 400) }; NameLine(name, { name = it }, 24.sp) } }
            items(rows, key = { it.uid }, contentType = { "drag" }) { s -> val k = s.uid; Row(Modifier.dragged(drag, k).fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                IconBtn(Ic.minusCircle, "Remove ${s.name}") { if (rows.count { it.id == s.id } > 1) ui.say(TWICE) else rows.remove(s) }
                Two(s.name, s.artist); Handle(drag, k, s.name, { move(at(k), at(k) - 1) }, { move(at(k), at(k) + 1) }) } }
            item { Spacer(Modifier.height(12.dp)); MenuRow("Delete playlist", Ic.trash, color = L.danger) { asking = true } }
        } }
    if (asking) Ask("Delete “${list.name}”?", "This removes the playlist from your server for good. The songs stay.", "Delete", "Keep", { asking = false }) { ui.run("Playlist deleted") { Api.deletePlaylist(list.id); Store.forget(list.id); Downloads.forget(list.id); ui.over.clear(); if (ui.page.item?.id == list.id) ui.back(); Likes.changed() } }
}
