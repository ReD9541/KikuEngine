package com.personal.kiku.tv

import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import com.personal.kiku.Act
import com.personal.kiku.Item
import kotlinx.coroutines.CoroutineScope

/** A page of the music section. [kind] is "Player", "About" or "Detail". */
data class Place(val kind: String, val item: Item? = null)
val PLAYER = Place("Player")

/**
 * What a TV app lends its music section, so it looks and answers the remote like the rest of that app.
 * What there is to see and do is decided here in the engine; how a button or a card looks is up to the app.
 */
interface Kit {
    val scope: CoroutineScope
    fun say(text: String)
    fun go(p: Place)
    fun back()
    /** The app's own menu, for holding OK on something. */
    fun menu(title: String, detail: String, image: String?, acts: List<Act>)
    /** What the app itself adds to a menu, such as deleting from the server. */
    fun extra(i: Item): List<Act>

    val ink: Color; val sub: Color; val accent: Color; val high: Color
    /** The song or option that is on. */
    val chosen: Color; val onChosen: Color
    val radius: Dp
    val big: TextStyle; val head: TextStyle; val text: TextStyle; val label: TextStyle; val small: TextStyle
    /** Whether the page this is on is the one you see. */
    @Composable fun showing(): Boolean

    /** Anything the remote can land on. [hold] is for holding OK. */
    @Composable fun Press(onClick: () -> Unit, modifier: Modifier, shape: Shape, color: Color, focus: FocusRequester?, hold: (() -> Unit)?, content: @Composable BoxScope.(Boolean) -> Unit)
    @Composable fun Pill(text: String, icon: ImageVector?, main: Boolean, on: Boolean, modifier: Modifier, focus: FocusRequester?, onClick: () -> Unit)
    /** [says] is for screen readers. */
    @Composable fun Round(icon: ImageVector, says: String, size: Dp, main: Boolean, on: Boolean, tint: Color, focus: FocusRequester?, onClick: () -> Unit)
    /** A square picture with a name under it. */
    @Composable fun Card(title: String, sub: String?, image: String?, width: Dp, hold: () -> Unit, onClick: () -> Unit)
    @Composable fun Heading(text: String, note: String?, modifier: Modifier)
    @Composable fun Panel(modifier: Modifier, content: @Composable ColumnScope.() -> Unit)
    @Composable fun Seek(at: Long, long: Long, modifier: Modifier, by: (Long) -> Unit)
    /** Moves while [playing]. */
    @Composable fun Bars(playing: Boolean)
    @Composable fun Wait()
    @Composable fun Note(text: String)
    @Composable fun Failed(text: String, retry: () -> Unit)

    @Composable fun Choose(title: String, options: List<Pair<String, () -> Unit>>, at: Int, close: () -> Unit)
    @Composable fun Type(title: String, note: String, start: String, action: String, close: () -> Unit, done: (String) -> Unit)
    @Composable fun Sure(title: String, body: String, yes: String, close: () -> Unit, done: () -> Unit)

    /** For a whole page: keeps the highlight on it, starting at [first]. */
    @Composable fun page(first: FocusRequester?): Modifier
    /** For the top of a page: landing on it scrolls all the way up. */
    @Composable fun top(): Modifier
    /** For a row of cards: ◀ ▶ stop at its ends, and coming back returns to the card you left. */
    fun cards(): Modifier
    /** For a row of buttons: ◀ ▶ stop at its ends. */
    fun buttons(): Modifier
    /** Lets a row run past the page's side space. */
    fun wide(side: Dp): Modifier
    @Composable fun appear(): Modifier
}
