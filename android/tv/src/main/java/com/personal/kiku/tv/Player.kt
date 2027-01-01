package com.personal.kiku.tv

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.QueueMusic
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player.REPEAT_MODE_ALL
import androidx.media3.common.Player.REPEAT_MODE_OFF
import androidx.media3.common.Player.REPEAT_MODE_ONE
import com.personal.kiku.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@Composable internal fun TvMusic.Player() {
    val now = Deck.current; val showing = kit.showing(); val first = remember { FocusRequester() }; val tabs = remember { FocusRequester() }; var panel by remember { mutableStateOf("Up next") }
    if (now == null) { LaunchedEffect(showing) { if (showing) kit.back() }; return }
    // Back in the panel goes to the buttons first, then out of the player.
    var inside by remember { mutableStateOf(false) }; BackHandler(showing && inside) { runCatching { first.requestFocus() } }
    val away = Connect.remote; val timing = away == null && (Playback.sleepAt != null || Playback.sleepAfterSong)
    Column(Modifier.fillMaxSize().then(kit.page(first)).padding(horizontal = 32.dp, vertical = 18.dp)) {
        Row(Modifier.weight(1f).padding(top = 6.dp)) {
            Column(Modifier.weight(1f).padding(start = 60.dp, end = 30.dp), Arrangement.Center) {
                Crossfade(now, Modifier.weight(1f, false).aspectRatio(1f).clip(RoundedCornerShape(kit.radius)), tween(500), "art") { Art(it, 1000, Modifier.fillMaxSize()) }
                Spacer(Modifier.height(14.dp))
                Text(now.name, style = kit.big, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(now.artist, style = kit.text.copy(fontSize = 17.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(away?.let { "Playing on ${it.name}" } ?: listOf(now.album, now.year?.toString().orEmpty()).filter { it.isNotEmpty() }.joinToString(" · "), style = kit.small, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            // Coming in lands on its buttons, and ◀ in a list goes back to them, so a long queue is never in the way.
            kit.Panel(Modifier.weight(1.1f).fillMaxHeight().onFocusChanged { inside = it.hasFocus }.focusProperties { enter = { tabs } }.focusGroup()) {
                Row(Modifier.then(kit.buttons()), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    listOf("Up next", "Lyrics", "Credits").forEach { p -> kit.Pill(p, null, false, p == panel, Modifier, tabs.takeIf { p == panel }) { panel = p } }
                    Spacer(Modifier.weight(1f)); if (panel == "Up next" && away == null) kit.Pill("Clear", null, false, false, Modifier, null) { Playback.clear() } }
                Column(Modifier.onPreviewKeyEvent { e -> if (e.key == Key.DirectionLeft && e.type == KeyEventType.KeyDown) { runCatching { tabs.requestFocus() }; true } else false }) {
                    when (panel) { "Lyrics" -> Lyrics(now); "Credits" -> Made(now); else -> Queue() } }
            }
        }
        Row(Modifier.padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) { val at = Deck.position; val long = Deck.duration
            Text(clock(at), style = kit.small, color = kit.ink); kit.Seek(at, long, Modifier.weight(1f).padding(horizontal = 14.dp)) { by -> Deck.seek((Deck.exact + by).coerceIn(0, long.coerceAtLeast(0))) }; Text(clock(long), style = kit.small, color = kit.ink) }
        Row(Modifier.fillMaxWidth().padding(top = 8.dp), Arrangement.spacedBy(14.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
            val on = Likes.on(now); val loop = Deck.repeat
            kit.Round(if (on) Icons.Default.Favorite else Icons.Default.FavoriteBorder, if (on) "Remove from Liked Songs" else "Add to Liked Songs", 46.dp, false, false, kit.accent, null) { tryTo { say(Likes.flip(now)) } }
            kit.Round(Icons.Default.Shuffle, if (Deck.shuffle) "Shuffle, on" else "Shuffle, off", 46.dp, false, Deck.shuffle, kit.sub, null) { Deck.toggleShuffle() }
            kit.Round(Icons.Default.SkipPrevious, "Previous song", 54.dp, false, false, kit.ink, null) { Deck.prev() }
            kit.Round(if (Deck.playing || Deck.buffering) Icons.Default.Pause else Icons.Default.PlayArrow, if (Deck.playing) "Pause" else "Play", 68.dp, true, false, kit.ink, first) { Deck.toggle() }
            kit.Round(Icons.Default.SkipNext, "Next song", 54.dp, false, false, kit.ink, null) { Deck.next() }
            kit.Round(if (loop == REPEAT_MODE_ONE) Icons.Default.RepeatOne else Icons.Default.Repeat, when (loop) { REPEAT_MODE_ONE -> "Repeat one song"; REPEAT_MODE_ALL -> "Repeat all"; else -> "Repeat, off" }, 46.dp, false, loop != REPEAT_MODE_OFF, kit.sub, null) { Deck.cycleRepeat() }
            kit.Round(Icons.Default.Devices, "Devices", 46.dp, false, away != null, kit.sub, null) { devices() }
            kit.Round(Icons.Default.Bedtime, if (timing) "Sleep timer, on" else "Sleep timer", 46.dp, false, timing, kit.sub, null) { chooseSleep() }
            kit.Round(Icons.Default.MoreHoriz, "More", 46.dp, false, false, kit.sub, null) { menu(now, uid = now.uid) }
        }
    }
}

@Composable private fun TvMusic.Queue() { val list = Deck.queue; val at = Deck.index
    val left = (list.drop(at).sumOf { it.durationMs } - Deck.position).coerceAtLeast(0) / 60_000
    Text("${tally(list.size)}, ${if (left >= 60) "${left / 60} h ${left % 60} min" else "$left min"} left, ends about ${SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(System.currentTimeMillis() + left * 60_000))}", Modifier.padding(vertical = 10.dp), style = kit.small)
    val state = rememberLazyListState(at); var inside by remember { mutableStateOf(false) }
    // Follows the music, unless you are looking through the list.
    LaunchedEffect(at) { if (!inside) state.animateScrollToItem(at) }
    // Only what is still to come can be moved, and another app's queue can't be.
    val scope = rememberCoroutineScope(); val ordered = Connect.remote?.kiku != false
    fun move(uid: Long, by: Int) { val q = Deck.queue; val n = q.indexOfFirst { it.uid == uid }; val to = n + by
        if (n > Deck.index && to > Deck.index && to < q.size) { Deck.move(n, to); scope.launch { state.animateScrollToItem((to - 3).coerceAtLeast(0)) } } }
    LazyColumn(Modifier.onFocusChanged { inside = it.hasFocus }, state, PaddingValues(6.dp)) { items(list.size, key = { list[it].uid.let { u -> if (u == 0L) "at$it" else u } }) { n -> val q = list[n]; val now = n == at; val held = q.uid != 0L && moving == q.uid; val lit = now || held; val sub = if (lit) kit.onChosen else kit.sub
        val start: (() -> Unit)? = if (n > at && q.uid != 0L && ordered) ({ moving = q.uid }) else null
        Movable(held, { move(q.uid, it) }, { moving = null }) { focus -> kit.Press({ Deck.jump(n) }, Modifier.fillMaxWidth(), RoundedCornerShape(10.dp), if (lit) kit.chosen else Color.Transparent, focus, { menu(q, uid = q.uid, move = start) }) { Row(Modifier.padding(horizontal = 10.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.width(34.dp)) { if (now) kit.Bars(Deck.playing) else if (held) Icon(Icons.Default.SwapVert, "Moving", Modifier.size(18.dp), kit.onChosen) else if (n > at) Text("${n - at}", style = kit.small) }
            Art(q, 240, Modifier.size(38.dp).clip(RoundedCornerShape(8.dp))); Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) { Text(q.name, style = kit.label, color = if (lit) kit.onChosen else kit.ink, maxLines = 1, overflow = TextOverflow.Ellipsis); Text(q.artist, style = kit.small, color = sub, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            Text(clock(q.durationMs), style = kit.small, color = sub) } } } } }
}

@Composable private fun TvMusic.Lyrics(song: Item) {
    val lines by produceState<List<LyricLine>?>(null, song.id) { value = null; value = try { Api.lyrics(song) { value = it } } catch (e: CancellationException) { throw e } catch (_: Exception) { value ?: emptyList() } }
    val l = lines; if (l == null) return kit.Wait(); if (l.isEmpty()) return Text("Your server has no lyrics for this song.", Modifier.padding(6.dp, 16.dp), style = kit.text)
    val timed = l.any { it.ms != null }; val showing = kit.showing()
    val at by produceState(-1, l, showing) { while (timed && showing) { value = sung(l, Deck.exact); delay(120) } }
    val state = rememberLazyListState(); var inside by remember { mutableStateOf(false) }
    LaunchedEffect(at) { if (at >= 0 && !inside) state.animateScrollToItem((at - 2).coerceAtLeast(0)) }
    if (!timed) Text("These lyrics aren't timed to the song.", Modifier.padding(6.dp, 10.dp), style = kit.small)
    // OK on a line goes to that part of the song.
    LazyColumn(Modifier.padding(top = 8.dp).onFocusChanged { inside = it.hasFocus }, state, PaddingValues(6.dp)) { items(l.size) { n -> val line = l[n]
        kit.Press({ line.ms?.let(Deck::seek) }, Modifier.fillMaxWidth(), RoundedCornerShape(10.dp), Color.Transparent, null, null) { Text(line.text.ifBlank { "♪" }, Modifier.padding(8.dp, 5.dp), style = kit.head.copy(fontSize = 19.sp, lineHeight = 25.sp), color = if (n == at) kit.accent else if (timed) kit.sub else kit.ink) } } }
}

@Composable private fun TvMusic.Made(song: Item) { val got = fetched("credits${song.id}") { Credits.of(song.id) }; val all = got.value ?: return if (got.failed) kit.Failed("Can't reach your server.", got.retry) else kit.Wait()
    if (all.isEmpty()) return Text("This song's file doesn't say who made it.", Modifier.padding(6.dp, 16.dp), style = kit.text)
    LazyColumn(Modifier.padding(top = 8.dp), contentPadding = PaddingValues(6.dp)) { items(all.size) { n -> val c = all[n]
        kit.Press({ c.id?.let { open(Item(it, c.name, "MusicArtist", imageId = it)) } }, Modifier.fillMaxWidth(), RoundedCornerShape(10.dp), Color.Transparent, null, null) { Column(Modifier.padding(10.dp, 7.dp)) { Text(c.name, style = kit.label); Text(c.roles.joinToString(" · ") + if (c.id != null) " · Go to artist" else "", style = kit.small) } } } }
}
