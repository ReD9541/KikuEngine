package com.personal.kiku

import android.graphics.drawable.BitmapDrawable
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.graphics.vector.*
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import coil.compose.AsyncImage
import coil.imageLoader
import coil.request.ImageRequest
import kotlin.math.*

private fun c(v: Long) = Color(0xFF000000 or v)

/** One look for the whole app. [hue] tints page tops and the player; without one they take the cover's colour. */
class Look(
    val id: String, val name: String, val about: String, val light: Boolean,
    val bg: Color, val card: Color, val high: Color, val text: Color, val sub: Color, val accent: Color, val onAccent: Color, val good: Color,
    val mini: Color?, val miniAccent: Color, val hue: Color?, val lyrics: Color?, val liked: Color, val likedTop: Color,
    val line: Color, val track: Color, val danger: Color, val trim: Color?, val mid: Color,
)
/** The same three themes as Yomu, ReadMuch, RedHUD and the homepage. Colours come from RedServer Console, the shared design system. Contract is always night. */
val LOOKS = listOf(
    Look("contract", "Contract", "Violet night with gold trim", false, c(0x110C1B), c(0x1C1529), c(0x2E2147), c(0xF3F5FC), c(0xB4BDD6), c(0xB69BFF), c(0x1A1030), c(0xA8D94A),
        c(0x2E2147), c(0xB69BFF), c(0x3E2C6B), c(0x3E2C6B), c(0x6544B0), c(0x4A3485), c(0x8F99B8), c(0x3B2F55), c(0xFF5A5F), c(0xC9A43A), c(0x1F1733)),
    Look("haruki", "Haruki", "Cherry blossom: blush paper and plum ink", true, c(0xFFF5F7), Color.White, c(0xFBE0E8), c(0x2E1E24), c(0x6F5660), c(0x8C3A5E), Color.White, c(0x55723F),
        c(0x8C3A5E), c(0xF4A6BE), c(0xF4B3C7), c(0x8C3A5E), c(0xD9577F), c(0xF4A6BE), c(0xA87788), c(0xEFCFD9), c(0xB3261E), null, c(0xFDE3EA)),
    Look("neutral", "Neutral", "Quiet greys with one steel blue", true, c(0xF3F4F6), Color.White, c(0xE6E8EC), c(0x1D2024), c(0x4A4F57), c(0x3D5A80), Color.White, c(0x275B41),
        c(0x3D5A80), c(0xDBE7F5), c(0xC9D6E6), c(0x3D5A80), c(0x5B7BA3), c(0xB9CADF), c(0x868C96), c(0xDADDE2), c(0xA01F18), null, c(0xE3E9F1)),
)
private val NIGHT = listOf(
    Look("haruki", "Haruki", "Cherry blossom: blush paper and plum ink", false, c(0x1A1114), c(0x271A20), c(0x3A2A31), c(0xEEDFE4), c(0xD2BFC6), c(0xF2A7C3), c(0x4A1028), c(0xA9C99A),
        c(0x5C2440), c(0xFFD9E4), c(0x5C2440), c(0x5C2440), c(0xD9577F), c(0x7A3252), c(0x9C8790), c(0x4A3840), c(0xFF7B8A), null, c(0x331B27)),
    Look("neutral", "Neutral", "Quiet greys with one steel blue", false, c(0x141517), c(0x1E2023), c(0x2A2D31), c(0xECEEF0), c(0xBCC0C6), c(0x9DB7D6), c(0x14263D), c(0x8FC3A3),
        c(0x2A2D31), c(0x9DB7D6), c(0x34445A), c(0x34445A), c(0x4F6F97), c(0x34445A), c(0x8B9097), c(0x3A3E44), c(0xFF8A80), null, c(0x1F2732)),
)
/** The phone's own dark mode, for Brightness > Auto. */
var phoneDark by mutableStateOf(false)
/** A theme in the brightness you chose. */
fun Look.now(): Look = if (Store.tone == "night" || Store.tone == "auto" && phoneDark) NIGHT.firstOrNull { it.id == id } ?: this else this
/** The look you chose in Settings. Reading it in a page redraws that page when it changes. */
val L: Look get() = (LOOKS.firstOrNull { it.id == Store.lookId } ?: LOOKS[0]).now()

/** What you press on the player. By day it takes the accent; the dark looks leave it the colour of the words. */
val Look.knob get() = if (light) accent else text
val Look.knobInk get() = if (light) onAccent else bg

val Title get() = TextStyle(fontWeight = FontWeight.ExtraBold, fontSize = 24.sp, letterSpacing = (-.4).sp, color = L.text)
val Big get() = Title.copy(fontSize = 28.sp, letterSpacing = (-.6).sp, lineHeight = 33.sp)
val Heading get() = Title.copy(fontSize = 21.sp)
val Body get() = TextStyle(fontSize = 16.sp, color = L.text, fontWeight = FontWeight.Medium)
val Strong get() = Body.copy(fontWeight = FontWeight.Bold)
val Small get() = TextStyle(fontSize = 13.sp, color = L.sub)

@Composable fun KikuTheme(content: @Composable () -> Unit) {
    val base = if (L.light) lightColorScheme() else darkColorScheme()
    MaterialTheme(base.copy(primary = L.accent, onPrimary = L.onAccent, primaryContainer = L.high, onPrimaryContainer = L.text, secondary = L.accent, secondaryContainer = L.high, onSecondaryContainer = L.text,
        background = L.bg, onBackground = L.text, surface = L.card, onSurface = L.text, surfaceContainerLow = L.card, surfaceContainer = L.card, surfaceContainerHigh = L.card, surfaceContainerHighest = L.high,
        onSurfaceVariant = L.sub, outline = L.line, outlineVariant = L.track, error = L.danger)) {
        CompositionLocalProvider(LocalContentColor provides L.text, content = content)
    }
}

/** Kiku's mark: the kanji 菊 (kiku, chrysanthemum) in round, bowed strokes on a flat disc. */
private val MARK = listOf("M25 27.5Q50 20.5 75 27.5M40 15.5V31.5M60 15.5V31.5" to 6.4f, "M35 38Q31.5 48.5 22 56M33.5 43.5Q56 38.5 79 43.5V69Q79 81.5 69 80" to 6.4f,
    "M35.5 64Q50 60 64.5 64M50 51V82" to 5.2f, "M39.5 53L42.5 57M60.5 53L57.5 57M43.5 70.5L35.5 78M56.5 70.5L63 76.5" to 5f).map { (d, w) -> PathParser().parsePathString(d).toPath() to w }
@Composable fun Logo(size: Dp, disc: Color = L.accent, ink: Color = L.onAccent) = Canvas(Modifier.size(size).semantics { contentDescription = "Kiku" }) {
    scale(this.size.width / 100, Offset.Zero) { drawCircle(disc, 48f, Offset(50f, 50f)); MARK.forEach { (p, w) -> drawPath(p, ink, style = Stroke(w, cap = StrokeCap.Round, join = StrokeJoin.Round)) } }
}

/** What sits behind the main pages: Contract's diagonal cut, or Haruki's cherry branch. */
fun Modifier.scenery(): Modifier = drawBehind {
    val d = density
    if (L.id == "contract") {
        val w = size.width; val h = 620 * d
        val cut = Path().apply { moveTo(0f, 0f); lineTo(w * .92f, 0f); lineTo(w * .92f - h * .466f, h); lineTo(0f, h); close() }
        drawPath(cut, Brush.verticalGradient(listOf(c(0x241A3A), c(0x241A3A).copy(alpha = 0f)), 0f, 520 * d))
        drawLine(Brush.verticalGradient(listOf(L.trim!!.copy(alpha = .6f), L.trim!!.copy(alpha = 0f)), 0f, 420 * d), Offset(w * .92f, 0f), Offset(w * .92f - h * .466f, h), d)
    }
    if (L.id == "haruki") translate(size.width - 190 * d, 10 * d) {
        val bark = c(0x6B4A4F).copy(alpha = .22f)
        drawPath(Path().apply { moveTo(200 * d, 70 * d); cubicTo(150 * d, 40 * d, 110 * d, 60 * d, 20 * d, 38 * d) }, bark, style = Stroke(5 * d, cap = StrokeCap.Round))
        drawPath(Path().apply { moveTo(120 * d, 52 * d); quadraticTo(128 * d, 78 * d, 118 * d, 104 * d) }, bark, style = Stroke(3 * d, cap = StrokeCap.Round))
        listOf(Triple(118f, 104f, 16f), Triple(160f, 56f, 20f), Triple(66f, 46f, 13f), Triple(24f, 38f, 10f), Triple(98f, 74f, 7f)).forEach { (x, y, r) -> blossom(Offset(x * d, y * d), r * d) }
    }
}
private fun DrawScope.blossom(at: Offset, r: Float, color: Color = c(0xF4A6BE).copy(alpha = .5f), heart: Color = c(0xD9577F).copy(alpha = .45f), slim: Float = 1f) {
    val petal = PathParser().parsePathString("M0 0C-2.2-2.2-5.5-5.2-5.3-7.2-5.2-9.4-3-10.4-1.6-10L0-8.2 1.6-10C3-10.4 5.2-9.4 5.3-7.2 5.5-5.2 2.2-2.2 0 0z").toPath()
    for (i in 0 until 5) withTransform({ translate(at.x, at.y); rotate(i * 72f, Offset.Zero); scale(r / 10 * slim, r / 10, Offset.Zero) }) { drawPath(petal, color) }
    drawCircle(heart, r * .22f, at)
}
/** A raised card. Contract gives it a gold top edge; Haruki a soft outline. */
fun Modifier.panel(color: Color = L.card): Modifier {
    val t = L.trim; val shape = if (t != null) RoundedCornerShape(bottomStart = 14.dp, bottomEnd = 14.dp) else RoundedCornerShape(if (L.light) 16.dp else 14.dp)
    return clip(shape).background(color).then(if (t != null) Modifier.drawWithContent { drawContent(); drawRect(t, size = Size(size.width, 2 * density)) } else if (L.light && color == L.card) Modifier.border(1.dp, L.track, shape) else Modifier)
}

@Composable fun Cover(item: Item?, modifier: Modifier, px: Int = 400, corner: Dp = 4.dp) {
    val artist = item?.type == "MusicArtist"
    if (item?.type == "Liked") return LikedArt(modifier, corner)
    Box(modifier.clip(if (artist) CircleShape else RoundedCornerShape(corner)).background(L.high), Alignment.Center) {
        Icon(if (artist) Ic.person else if (item?.type == "Playlist") Ic.queue else if (item?.type == "Saved") Ic.downArrow else Ic.note, null, Modifier.fillMaxSize(.4f), L.sub)
        val ctx = LocalContext.current; val size = Api.size(px)
        // A cover that didn't load gets another try when the address changes or the server is back.
        val way = "${Store.moves}${Store.online != null}"
        val art = remember(item?.imageId, item?.tag, size, Store.token, way) { picture(ctx, item, size, way) }
        if (art != null) AsyncImage(art, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
    }
}
/** A cover from the phone if it's there, else from the server. The small one stands in while a bigger one loads. */
private fun picture(ctx: android.content.Context, item: Item?, size: Int, way: String): ImageRequest? {
    val id = item?.imageId ?: return null; val key = "$id-${item.tag.orEmpty()}-"
    return ImageRequest.Builder(ctx).data(Downloads.cover(id) ?: Api.image(id, size, item.tag)).memoryCacheKey(key + size).diskCacheKey(key + size).placeholderMemoryCacheKey(key + 240).setParameter("way", way, null).build()
}
/** Grey stand-ins for rows that are on their way. They wait a moment, so quick pages never flash them. */
@Composable fun Ghosts(rows: Int = 8, art: Dp? = 48.dp) {
    var on by remember { mutableStateOf(false) }; LaunchedEffect(Unit) { kotlinx.coroutines.delay(180); on = true }
    if (!on) return Spacer(Modifier.fillMaxWidth().height(64.dp * rows))
    val pulse by androidx.compose.animation.core.rememberInfiniteTransition(label = "ghost").animateFloat(.45f, 1f, androidx.compose.animation.core.infiniteRepeatable(androidx.compose.animation.core.tween(800), androidx.compose.animation.core.RepeatMode.Reverse), label = "ghost")
    Column(Modifier.fillMaxWidth().graphicsLayer { alpha = pulse }.semantics(true) { contentDescription = "Loading" }) { repeat(rows) { n -> Row(Modifier.fillMaxWidth().height(if (art != null && art > 48.dp) art + 16.dp else 64.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        if (art != null) Box(Modifier.size(art).clip(RoundedCornerShape(4.dp)).background(L.high))
        Column(verticalArrangement = Arrangement.spacedBy(9.dp)) { Box(Modifier.fillMaxWidth(listOf(.62f, .48f, .7f, .55f)[n % 4]).height(12.dp).clip(CircleShape).background(L.high)); Box(Modifier.fillMaxWidth(listOf(.34f, .4f, .28f)[n % 3]).height(10.dp).clip(CircleShape).background(L.high)) } } } }
}
/** The same for a row of covers. */
@Composable fun GhostShelf(width: Dp = 146.dp) = Column(Modifier.padding(start = 16.dp, top = 30.dp)) { Box(Modifier.size(150.dp, 16.dp).clip(CircleShape).background(L.high)); Row(Modifier.padding(top = 14.dp).horizontalScroll(rememberScrollState(), false), Arrangement.spacedBy(14.dp)) { repeat(4) { Box(Modifier.size(width).clip(RoundedCornerShape(4.dp)).background(L.high)) } } }
@Composable fun LikedArt(modifier: Modifier, corner: Dp = 4.dp) = Box(modifier.clip(RoundedCornerShape(corner)).background(L.liked), Alignment.Center) { Icon(Ic.heartOn, null, Modifier.fillMaxSize(.42f), Color.White) }

private val tints = HashMap<String?, Color>()
/** The strongest colour in a cover, darkened so white text stays readable on it. */
@Composable fun coverTint(item: Item?): Color {
    L.hue?.let { return it }
    val ctx = LocalContext.current
    val grey = Color(0xFF2A2A2A); val id = item?.imageId
    var tint by remember { mutableStateOf(tints[id] ?: grey) }
    LaunchedEffect(id) {
        tints[id]?.let { tint = it; return@LaunchedEffect }
        val data = id?.let { Downloads.cover(it) ?: Api.image(it, 240, item.tag) }; val key = "$id-${item?.tag.orEmpty()}-240"
        val bmp = data?.let { (ctx.imageLoader.execute(ImageRequest.Builder(ctx).data(it).diskCacheKey(key).memoryCachePolicy(coil.request.CachePolicy.DISABLED).size(48).allowHardware(false).build()).drawable as? BitmapDrawable)?.bitmap }
        tint = if (bmp == null) Color(0xFF2A2A2A) else {
            var h = 0.0; var v = 0.0; var s = 0.0; var w = 0.0; val hsv = FloatArray(3)
            for (x in 0 until bmp.width step 2) for (y in 0 until bmp.height step 2) {
                android.graphics.Color.colorToHSV(bmp.getPixel(x, y), hsv); val k = (hsv[1] * hsv[2]).toDouble() + .001; val a = Math.toRadians(hsv[0].toDouble())
                h += cos(a) * k; v += sin(a) * k; s += hsv[1] * k; w += k
            }
            Color.hsv(((Math.toDegrees(atan2(v, h)) + 360) % 360).toFloat(), (s / w).toFloat().coerceIn(0f, .6f), .38f).also { if (id != null) tints[id] = it }
        }
    }
    return androidx.compose.animation.animateColorAsState(tint, label = "tint").value
}

fun clock(ms: Long): String { val s = max(0, ms / 1000); return if (s >= 3600) "%d:%02d:%02d".format(s / 3600, s / 60 % 60, s % 60) else "%d:%02d".format(s / 60, s % 60) }


@Composable fun SeekBar(color: Color = L.knob, sub: Color = L.sub) {
    var drag by remember { mutableStateOf<Float?>(null) }; val duration = Deck.duration
    val at = drag ?: songAt(); fun seek(x: Float) = Deck.seek((x * Deck.duration).toLong())
    val drawn = glide(at, drag == null)
    Slide("Position", clock((at * duration).toLong()), at, { drag ?: drawn.value }, color, ::seek, { drag?.let(::seek); drag = null }, { drag = null }) { drag = it }
    Row { Text(clock((at * duration).toLong()), Modifier.weight(1f), style = Small, color = sub); Text("-" + clock(duration - (at * duration).toLong()), style = Small, color = sub) }
}
/** A line with a knob to drag, for the place in the song and the volume. [drawn] is where the knob is, [set] a tap, and [moved] every step of a drag. */
@Composable private fun Slide(name: String, says: String, at: Float, drawn: () -> Float, color: Color, set: (Float) -> Unit, done: () -> Unit = {}, cancelled: () -> Unit = {}, moved: (Float) -> Unit) = Canvas(Modifier.fillMaxWidth().height(32.dp)
    .semantics { contentDescription = name; stateDescription = says; progressBarRangeInfo = ProgressBarRangeInfo(at, 0f..1f); setProgress { set(it); true } }
    .pointerInput(Unit) { detectTapGestures { set(it.x / size.width) } }
    .pointerInput(Unit) { detectHorizontalDragGestures({ moved((it.x / size.width).coerceIn(0f, 1f)) }, done, cancelled) { p, _ -> moved((p.position.x / size.width).coerceIn(0f, 1f)) } }) {
    val w = 4 * density; val x = size.width * drawn()
    drawLine(color.copy(alpha = .3f), Offset(0f, center.y), Offset(size.width, center.y), w, StrokeCap.Round)
    drawLine(color, Offset(0f, center.y), Offset(x, center.y), w, StrokeCap.Round); if (L.id == "haruki") blossom(Offset(x, center.y), 10 * density, color, L.miniAccent, .84f) else drawCircle(color, 6 * density, Offset(x, center.y))
}
/** The volume of the device you control. */
@Composable fun VolumeBar(d: Device) { val v = d.volume ?: return; fun set(x: Float) = Connect.volume(Math.round(x * 100))
    Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 4.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Icon(Ic.volume, null, Modifier.size(24.dp), L.sub)
        Box(Modifier.weight(1f)) { Slide("Volume of ${d.name}", "$v percent", v / 100f, { v / 100f }, L.accent, ::set, moved = ::set) }
        Text("$v", Modifier.widthIn(min = 28.dp).clearAndSetSemantics {}, style = Small, textAlign = TextAlign.End) } }
/** Glides along while the song simply plays on. After a jump it goes straight to the new place. */
@Composable private fun glide(at: Float, free: Boolean = true): State<Float> { val last = remember { floatArrayOf(at) }; val near = kotlin.math.abs(at - last[0]) * Deck.duration < 1500; SideEffect { last[0] = at }
    return animateFloatAsState(at, if (free && near && Deck.playing) tween(500, easing = LinearEasing) else snap(), label = "position") }
private fun songAt() = if (Deck.duration > 0) (Deck.position.toFloat() / Deck.duration).coerceIn(0f, 1f) else 0f
/** How far the song is. On its own, so the rest of the bar isn't redrawn twice a second while you scroll. */
@Composable fun MiniBar(modifier: Modifier, color: Color = Color.White) { val at = glide(songAt())
    Canvas(modifier.fillMaxWidth().height(2.dp)) { drawRect(color.copy(alpha = .28f)); drawRect(color, size = Size(size.width * at.value, size.height)) } }

@Composable fun IconBtn(icon: ImageVector, label: String, tint: Color = L.text, size: Dp = 24.dp, onClick: () -> Unit) =
    IconButton(onClick) { Icon(icon, label, Modifier.size(size), tint) }
/** Saves with one tap. Once it's saved the tick opens the playlists, where a song can go in or out of any of them. */
@Composable fun SaveBtn(i: Item, tint: Color = L.text, size: Dp = 28.dp, on: Color = L.accent) { val ui = LocalUi.current; val saved = ui.liked(i); val song = i.type == "Audio"
    IconBtn(if (saved) Ic.checkOn else Ic.addCircle, if (!saved) (if (song) "Add to Liked Songs" else "Save") else if (song) "In Liked Songs. Change playlists" else "Remove from saved", if (saved) on else tint, size) { if (saved && song) ui.cover("AddTo", songs = listOf(i)) else ui.like(i) } }
/** Shuffle, repeat or the sleep timer, with a dot under it while it's on. */
@Composable fun ShuffleBtn(on: Boolean, label: String, off: Color, size: Dp, icon: ImageVector = Ic.shuffle, onClick: () -> Unit) = Box(contentAlignment = Alignment.BottomCenter) { IconBtn(icon, label, if (on) L.accent else off, size, onClick); if (on) Box(Modifier.padding(bottom = 5.dp).size(4.dp).clip(CircleShape).background(L.accent)) }
/** Follows an artist, or stops following. */
@Composable fun FollowBtn(i: Item) { val ui = LocalUi.current; val on = ui.liked(i)
    Box(Modifier.heightIn(min = 34.dp).clip(CircleShape).border(1.dp, if (on) L.accent else L.line, CircleShape).semantics { contentDescription = if (on) "Following ${i.name}. Stop following" else "Follow ${i.name}" }.clickable(role = Role.Button) { ui.like(i) }.padding(horizontal = 16.dp, vertical = 7.dp), Alignment.Center) { Text(if (on) "Following" else "Follow", style = Strong.copy(fontSize = 14.sp), color = if (on) L.accent else L.text, maxLines = 1) } }
/** Back, in a see-through circle. */
@Composable fun BackBtn(photo: Boolean = false, icon: ImageVector = Ic.back, label: String = "Back", onClick: () -> Unit) = Box(Modifier.padding(start = 8.dp, top = 4.dp).size(44.dp).clip(CircleShape).background(if (photo) Color.Black.copy(alpha = .5f) else if (L.light) Color.White.copy(alpha = .6f) else Color.Black.copy(alpha = .32f)).clickable(role = Role.Button, onClick = onClick), Alignment.Center) { Icon(icon, label, Modifier.size(24.dp), if (photo) Color.White else L.text) }
/** The big play button of a page. While the page's music is on, it pauses and resumes it instead of starting over. `songs` are the ones on show, when the page is filtered. */
@Composable fun RoundPlay(d: Detail, songs: List<Item> = d.songs, start: () -> Unit) { val now = Deck.current
    val here = now != null && Deck.source == d.item.name && (!d.ready || now.manual || songs.any { it.id == now.id }); val on = here && (Deck.playing || Deck.buffering)
    Box(Modifier.size(48.dp).clip(CircleShape).background(L.accent).clickable(role = Role.Button) { if (here && !Deck.over()) Deck.toggle() else start() }, Alignment.Center) { Icon(if (on) Ic.pause else Ic.play, if (on) "Pause" else "Play", Modifier.size(28.dp), L.onAccent) } }
@Composable fun Pill(text: String, kind: String = "accent", modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val (bg, fg) = when (kind) { "accent" -> L.accent to L.onAccent; "solid" -> L.text to L.bg; else -> Color.Transparent to L.text }
    Box(modifier.heightIn(min = 50.dp).alpha(if (enabled) 1f else .5f).clip(CircleShape).background(bg).then(if (kind == "line") Modifier.border(1.dp, L.line, CircleShape) else Modifier).clickable(enabled, role = Role.Button, onClick = onClick).padding(horizontal = 28.dp, vertical = 12.dp), Alignment.Center) { Text(text, style = Strong, color = fg, maxLines = 1) }
}
@Composable fun Chip(text: String, on: Boolean = false, onClick: () -> Unit) { val bg by androidx.compose.animation.animateColorAsState(if (on) L.accent else L.high, label = "chip"); val ink by androidx.compose.animation.animateColorAsState(if (on) L.onAccent else L.text, label = "chip text")
    Box(Modifier.heightIn(min = 34.dp).clip(CircleShape).background(bg).semantics { selected = on }.clickable(role = Role.Button, onClick = onClick).padding(horizontal = 15.dp, vertical = 7.dp), Alignment.Center) { Text(text, style = Body.copy(fontSize = 14.sp), color = ink, maxLines = 1) } }
@Composable fun Chips(state: LazyListState = rememberLazyListState(), content: LazyListScope.() -> Unit) = LazyRow(state = state, contentPadding = PaddingValues(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), content = content)
/** The person's initial, which opens Settings. */
@Composable fun Avatar(size: Dp = 34.dp) = Box(Modifier.size(size).clip(CircleShape).background(L.accent), Alignment.Center) { Text(Store.userName.take(1).uppercase().ifEmpty { "K" }, style = Strong.copy(fontSize = (size.value * .44f).sp), color = L.onAccent) }

@Composable fun H2(text: String, top: Dp = 28.dp, size: TextUnit = 21.sp, more: (() -> Unit)? = null) = Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp, top = top, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
    L.trim?.let { t -> Canvas(Modifier.padding(end = 8.dp).size(17.dp)) { val r = this.size.minDimension / 2; drawCircle(t, r * .88f, style = Stroke(r * .14f)); drawPath(Path().apply { moveTo(center.x, center.y - r * .6f); lineTo(center.x + r * .4f, center.y); lineTo(center.x, center.y + r * .6f); lineTo(center.x - r * .4f, center.y); close() }, t) } }
    Text(text, Modifier.weight(1f).semantics { heading() }, style = Heading.copy(fontSize = size))
    if (more != null) Text("Show all", Modifier.clip(CircleShape).clickable(role = Role.Button, onClick = more).padding(8.dp), style = Small.copy(fontWeight = FontWeight.Bold))
}

@Composable fun DownloadedDot() = Box(Modifier.padding(end = 5.dp).size(14.dp).clip(CircleShape).background(L.good), Alignment.Center) { Icon(Ic.downArrow, "Downloaded", Modifier.size(10.dp), if (L.light) Color.White else Color(0xFF0B0B0B)) }

@OptIn(ExperimentalFoundationApi::class)
@Composable fun SongRow(item: Item, onClick: () -> Unit, number: Int? = null, art: Boolean = true, sub: String = item.artist, menu: () -> Unit = LocalUi.current.let { ui -> { ui.show(item) } }, tick: Boolean = true, trailing: (@Composable () -> Unit)? = null) {
    val now = Deck.current?.id == item.id
    Row(Modifier.fillMaxWidth().combinedClickable(onLongClick = menu, onClick = onClick).padding(start = 16.dp, end = 4.dp).heightIn(min = 64.dp), verticalAlignment = Alignment.CenterVertically) {
        if (number != null) Text("$number", Modifier.width(34.dp), style = Body.copy(fontSize = 15.sp), color = if (now) L.accent else L.sub)
        if (art) { Cover(item, Modifier.size(48.dp), 160); Spacer(Modifier.width(12.dp)) }
        Two(item.name, sub, if (now) L.accent else L.text, item.id in Downloads.songs, item.id in Asian.marked)
        if (trailing != null) return@Row trailing()
        if (tick && LocalUi.current.liked(item)) Icon(Ic.checkOn, "In Liked Songs", Modifier.padding(start = 8.dp).size(18.dp), L.accent)
        IconBtn(Ic.more, "More for ${item.name}", L.sub, onClick = menu)
    }
}
@Composable fun ExplicitBadge(color: Color = L.sub) = Text("E", Modifier.padding(end = 5.dp).border(1.dp, color, androidx.compose.foundation.shape.RoundedCornerShape(3.dp)).padding(horizontal = 4.dp).semantics { contentDescription = "Explicit" }, style = Small.copy(fontSize = 9.sp), color = color)
/** A player's line with the E in front of it when the song is marked. */
@Composable fun Marked(id: String, color: Color = L.sub, line: @Composable () -> Unit) = Row(verticalAlignment = Alignment.CenterVertically) { if (id in Asian.marked) ExplicitBadge(color); line() }
@Composable fun RowScope.Two(title: String, sub: String, color: Color = L.text, saved: Boolean = false, explicit: Boolean = false) = Column(Modifier.weight(1f).padding(vertical = 8.dp), Arrangement.spacedBy(2.dp)) {
    Text(title, style = Body, color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    Row(verticalAlignment = Alignment.CenterVertically) { if (saved) DownloadedDot(); if (explicit) ExplicitBadge(); Text(sub, style = Small, maxLines = 1, overflow = TextOverflow.Ellipsis) }
}
/** A row for anything that isn't a song: cover, two lines, and an optional end piece. */
@OptIn(ExperimentalFoundationApi::class)
@Composable fun Line(title: String, sub: String, art: @Composable () -> Unit, saved: Boolean = false, onLong: (() -> Unit)? = null, end: (@Composable () -> Unit)? = null, onClick: () -> Unit) =
    Row(Modifier.fillMaxWidth().combinedClickable(onLongClick = onLong, onClick = onClick).padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { art(); Two(title, sub, saved = saved); end?.invoke() }

@OptIn(ExperimentalFoundationApi::class)
@Composable fun Card(item: Item, width: Dp? = 146.dp) {
    val ui = LocalUi.current; val artist = item.type == "MusicArtist"
    Column((if (width != null) Modifier.width(width) else Modifier.fillMaxWidth()).combinedClickable(onLongClick = { ui.show(item) }) { ui.open(item) }, horizontalAlignment = if (artist) Alignment.CenterHorizontally else Alignment.Start) {
        Cover(item, Modifier.fillMaxWidth().aspectRatio(1f))
        val type = when (item.type) { "MusicAlbum" -> "Album"; "Mix" -> "Mix"; "Playlist", "Liked", "Saved" -> "Playlist"; else -> null }
        if (type != null) Text(type, Modifier.padding(top = 8.dp), style = Small, maxLines = 1)
        Text(item.name, Modifier.padding(top = if (type == null) 8.dp else 2.dp), style = Strong.copy(fontSize = 14.sp, lineHeight = 18.sp), maxLines = 2, overflow = TextOverflow.Ellipsis)
        val sub = when (item.type) { "Playlist", "Liked", "Saved" -> if (item.count > 0) tally(item.count) else ""; "MusicAlbum", "Mix" -> item.artist; else -> kind(item) }
        if (sub.isNotEmpty()) Text(sub, Modifier.padding(top = 2.dp), style = Small, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable fun Shelf(title: String, items: List<Item>, width: Dp = 146.dp, more: (() -> Unit)? = null) {
    if (items.isEmpty()) return
    H2(title, more = more)
    LazyRow(contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(20.dp)) { items(items, key = { it.id }) { Card(it, width) } }
}
@Composable fun Notice(text: String, action: String? = null, onClick: () -> Unit = {}) = Column(Modifier.fillMaxWidth().padding(40.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
    Text(text, style = Body, color = L.sub, textAlign = TextAlign.Center)
    if (action != null) Pill(action, "solid", onClick = onClick)
}
@Composable fun MenuRow(text: String, icon: ImageVector, sub: String? = null, color: Color = L.text, end: (@Composable () -> Unit)? = null, onClick: () -> Unit) = Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).padding(horizontal = 20.dp, vertical = 8.dp).heightIn(min = 36.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
    Icon(icon, null, Modifier.size(25.dp), if (color == L.text) L.sub else color)
    Column(Modifier.weight(1f)) { Text(text, style = Body, color = color); if (sub != null) Text(sub, style = Small) }; end?.invoke()
}
@Composable fun TopBar(title: String, icon: ImageVector = Ic.back, label: String = "Back", onBack: () -> Unit, end: (@Composable () -> Unit)? = null) = Box(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp)) {
    Text(title, Modifier.align(Alignment.Center).padding(horizontal = 60.dp).semantics { heading() }, style = Strong.copy(fontSize = 17.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
    IconBtn(icon, label, size = 27.dp, onClick = onBack); if (end != null) Box(Modifier.align(Alignment.CenterEnd)) { end() }
}

/** Drag-to-reorder for a list. Rows that can move have contentType "drag"; [move] swaps two of them by key. */
class Reorder(val list: LazyListState, val move: (Any, Any) -> Unit) {
    var key by mutableStateOf<Any?>(null); var dy by mutableFloatStateOf(0f)
    private fun row(k: Any?) = list.layoutInfo.visibleItemsInfo.firstOrNull { it.key == k }
    fun drag(by: Float) {
        dy += by; val me = row(key) ?: return; val mid = (me.offset + dy + me.size / 2).toInt()
        val over = list.layoutInfo.visibleItemsInfo.firstOrNull { it.contentType == "drag" && it.key != key && mid in it.offset until it.offset + it.size } ?: return
        list.requestScrollToItem(list.firstVisibleItemIndex, list.firstVisibleItemScrollOffset)
        dy -= over.offset - me.offset; move(me.key, over.key)
    }
    /** Pixels to scroll while a row is held near the top or bottom edge. */
    fun edge(): Float { val me = row(key) ?: return 0f; val v = list.layoutInfo; val top = me.offset + dy
        return if (top < v.viewportStartOffset + 40) -14f else if (top + me.size > v.viewportEndOffset - v.afterContentPadding - 40) 14f else 0f }
}
@Composable fun rememberReorder(list: LazyListState, move: (Any, Any) -> Unit): Reorder {
    val latest by rememberUpdatedState(move); val r = remember(list) { Reorder(list) { a, b -> latest(a, b) } }
    LaunchedEffect(r.key) { while (r.key != null) { val e = r.edge(); if (e != 0f) { val did = list.scrollBy(e); r.drag(did) }; withFrameNanos {} } }
    return r
}
@Composable fun Modifier.dragged(r: Reorder, key: Any) = if (r.key == key) zIndex(1f).graphicsLayer { translationY = r.dy; shadowElevation = 12f }.background(L.high) else this
@Composable fun Handle(r: Reorder, key: Any, name: String, up: () -> Unit, down: () -> Unit, done: () -> Unit = {}) {
    val end by rememberUpdatedState(done)
    Box(Modifier.size(48.dp).semantics { contentDescription = "Drag to move $name"; customActions = listOf(CustomAccessibilityAction("Move up") { up(); true }, CustomAccessibilityAction("Move down") { down(); true }) }
        .pointerInput(Unit) { awaitEachGesture { awaitFirstDown().consume() } } // Keeps a held handle from also opening the row's menu.
        .pointerInput(key) { detectDragGestures({ r.key = key; r.dy = 0f }, { r.key = null; r.dy = 0f; end() }, { r.key = null; r.dy = 0f; end() }) { p, d -> p.consume(); r.drag(d.y) } }, Alignment.Center) { Icon(Ic.drag, null, tint = L.sub) }
}

