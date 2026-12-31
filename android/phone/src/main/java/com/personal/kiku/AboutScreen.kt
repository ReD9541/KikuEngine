package com.personal.kiku

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.IOException

@Composable private fun about(id: String): About? = key(id) { produceState<About?>(null) { value = About.kept(id); value = try { About.of(id) } catch (e: CancellationException) { throw e } catch (_: Exception) { null } }.value }

/** An artist as your library knows them, with whether you follow them. */
@Composable fun artist(id: String): Item? = key(id) { produceState<Item?>(null) { try { value = withContext(Pages.Only()) { Api.item(id) } } catch (e: CancellationException) { throw e } catch (_: Exception) {}; try { value = Api.item(id) } catch (e: CancellationException) { throw e } catch (_: Exception) {} }.value }
/** How often you've played an artist. */
@Composable private fun plays(id: String): String? = key(id) { produceState<String?>(null) { value = runCatching { Pages.keptOr { Api.items("Audio", "PlayCount,SortName", true, 500, artist = id) } }.getOrNull()?.let { l -> val n = l.sumOf { it.plays }; "${tally(l.size)} in your library" + if (n > 0) " • played $n ${if (n == 1) "time" else "times"}" else "" } }.value }

/** The artist's photo and the start of their story, on the player and the artist page. Tapping it opens the whole story. */
@Composable fun AboutCard(id: String, called: String, title: String) { val ui = LocalUi.current; val known = artist(id); val name = known?.name ?: called; val about = about(id); val who = Item(id, name, "Hero", imageId = id)
    Column(Modifier.padding(16.dp, 14.dp, 16.dp, 8.dp).fillMaxWidth().panel().clickable { if (about != null) ui.cover("About", who) else ui.openArtist(Item(id, name, "Audio", name, id, lead = name)) }) {
        Box(Modifier.fillMaxWidth().aspectRatio(1.5f)) { Cover(who, Modifier.fillMaxSize(), 1000, 0.dp); Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = .55f), .5f to Color.Transparent))); Text(title, Modifier.padding(16.dp), style = Strong, color = Color.White) }
        Column(Modifier.padding(16.dp, 14.dp, 16.dp, 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) { Column(Modifier.weight(1f).padding(end = 12.dp)) { Text(name, style = Heading.copy(fontSize = 20.sp), maxLines = 2, overflow = TextOverflow.Ellipsis); Text(plays(id) ?: " ", Modifier.padding(top = 3.dp), style = Small, maxLines = 2) }; FollowBtn(known ?: Item(id, name, "MusicArtist", imageId = id)) }
            if (about != null) { Text(about.words.replace("\n\n", " "), Modifier.padding(top = 12.dp), style = Small.copy(fontSize = 14.sp, lineHeight = 20.sp), maxLines = 3, overflow = TextOverflow.Ellipsis); Text("Show more", Modifier.padding(top = 4.dp), style = Strong.copy(fontSize = 14.sp)) } } }
}
@Composable fun AboutScreen(who: Item) { val ui = LocalUi.current; val about = about(who.id)
    Column(Modifier.fillMaxSize().systemBarsPadding()) { Box(Modifier.pullDown { ui.back() }) { TopBar(who.name, Ic.down, "Close", { ui.back() }) }
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp).padding(bottom = 30.dp), Arrangement.spacedBy(18.dp)) {
            Cover(who, Modifier.fillMaxWidth().height(340.dp), 1000, 8.dp)
            if (about != null) { SelectionContainer { Text(about.words, style = Body.copy(lineHeight = 25.sp)) }; about.source?.let { Text(it, style = Small) } }
            Pill("Go to artist", "line") { ui.openArtist(Item(who.id, who.name, "Audio", who.name, who.id, lead = who.name)) } } } }
