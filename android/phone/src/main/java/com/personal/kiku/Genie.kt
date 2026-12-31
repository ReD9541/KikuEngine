package com.personal.kiku

import android.graphics.Bitmap
import android.graphics.Paint
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseInQuad
import androidx.compose.animation.core.EaseOutQuad
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.rememberGraphicsLayer

/** The lyrics page with its way in and out: poured out of its card on the player, and back into it, the way windows leave the Dock on a Mac. A picture of the page does the moving. */
@Composable fun LyricsOver(slot: Rect, leaving: Boolean, gone: () -> Unit) {
    val layer = rememberGraphicsLayer(); var pic by remember { mutableStateOf<Bitmap?>(null) }; val p = remember { Animatable(0f) }; var live by remember { mutableStateOf(slot.isEmpty) }
    LaunchedEffect(leaving) {
        if (!leaving) { if (live) return@LaunchedEffect
            repeat(5) { withFrameNanos {} } // The page needs a moment to put the words in and scroll to the right line.
            pic = layer.toImageBitmap().asAndroidBitmap(); p.animateTo(1f, tween(440, easing = EaseOutQuad)); live = true; pic = null
        } else { if (live && !slot.isEmpty) { pic = layer.toImageBitmap().asAndroidBitmap(); p.snapTo(1f); live = false }; if (pic != null) p.animateTo(0f, tween(360, easing = EaseInQuad)); gone() }
    }
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().drawWithContent { layer.record { this@drawWithContent.drawContent() }; if (live) drawLayer(layer) }) { LyricsScreen() }
        pic?.let { b -> val paint = remember { Paint(Paint.FILTER_BITMAP_FLAG) }; val verts = remember { FloatArray((COLS + 1) * (ROWS + 1) * 2) }
            Canvas(Modifier.fillMaxSize()) { bend(verts, p.value, size.width, size.height, slot); paint.alpha = (p.value / .12f * 255).toInt().coerceIn(0, 255); drawIntoCanvas { it.nativeCanvas.drawBitmapMesh(b, COLS, ROWS, verts, 0, null, 0, paint) } } }
    }
}
private const val COLS = 8; private const val ROWS = 60
/** Where every part of the page is. [p] is 0 inside the card and 1 when the page fills the screen. */
private fun bend(verts: FloatArray, p: Float, w: Float, h: Float, slot: Rect) {
    fun soft(x: Float): Float { val t = x.coerceIn(0f, 1f); return t * t * (3 - 2 * t) }
    val pinch = soft((1 - p) / .55f); val drop = soft((.8f - p) / .8f); var n = 0
    for (r in 0..ROWS) { val v = r / ROWS.toFloat(); val y = v * h + (slot.top + v * slot.height - v * h) * drop; val s = soft(y / slot.top.coerceAtLeast(1f)) * pinch; val left = slot.left * s; val right = w + (slot.right - w) * s
        for (c in 0..COLS) { verts[n++] = left + (right - left) * c / COLS; verts[n++] = y } }
}
