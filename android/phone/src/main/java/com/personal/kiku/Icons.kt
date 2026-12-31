package com.personal.kiku

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

/** Kiku's own icons, the same drawings as in the iPhone app: [line] is drawn with a pen of [pen] on a 24 grid, [solid] is filled in. Corners are cut square unless [soft]. */
object Ic {
    private fun draw(name: String, pen: Float, line: String, solid: String = "", soft: Boolean = false) = ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).apply {
        if (solid != "") addPath(addPathNodes(solid), PathFillType.EvenOdd, fill = SolidColor(Color.Black))
        if (line != "") addPath(addPathNodes(line), stroke = SolidColor(Color.Black), strokeLineWidth = pen, strokeLineCap = if (soft) StrokeCap.Round else StrokeCap.Butt, strokeLineJoin = if (soft) StrokeJoin.Round else StrokeJoin.Miter, strokeLineMiter = 8f)
    }.build()

    val home = draw("home", 2f, "M4 9.5 12 4.2l8 5.3V20h-5.5v-6h-5v6H4z")
    val homeOn = draw("homeOn", 2f, "M4 9.5 12 4.2l8 5.3V20h-5.5v-6h-5v6H4z", "M4 9.5 12 4.2l8 5.3V20h-5.5v-6h-5v6H4z")
    val search = draw("search", 2f, "M3.7 10.5a6.8 6.8 0 1 0 13.6 0a6.8 6.8 0 1 0 -13.6 0zM15.3 15.3 21 21")
    val searchOn = draw("searchOn", 3.2f, "M4.2 10.5a6.3 6.3 0 1 0 12.6 0a6.3 6.3 0 1 0 -12.6 0zM15 15 21 21")
    val library = draw("library", 2f, "M4 3.5v17M9 3.5v17M13.7 5.2l3.6-1 4 14.8-3.6 1z")
    val libraryOn = draw("libraryOn", 3f, "M4 3v18M9.2 3v18M13.7 5.2l3.6-1 4 14.8-3.6 1z", "M13.7 5.2l3.6-1 4 14.8-3.6 1z")
    val plus = draw("plus", 2f, "M12 3.5v17M3.5 12h17")
    val back = draw("back", 2.2f, "M15.5 4.5 8 12l7.5 7.5")
    val chevron = draw("chevron", 2f, "M9 5.5 15.5 12 9 18.5")
    val down = draw("down", 2.2f, "M4.5 8.5 12 16l7.5-7.5")
    val more = draw("more", 0f, "", "M2.8 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0zM10 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0zM17.2 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0z")
    val heart = draw("heart", 2f, "M12 20.4 4.5 12.7a4.8 4.8 0 0 1 0-6.7 4.7 4.7 0 0 1 6.7 0l.8.8.8-.8a4.7 4.7 0 0 1 6.7 0 4.8 4.8 0 0 1 0 6.7z", soft = true)
    val heartOn = draw("heartOn", 2f, "M12 20.4 4.5 12.7a4.8 4.8 0 0 1 0-6.7 4.7 4.7 0 0 1 6.7 0l.8.8.8-.8a4.7 4.7 0 0 1 6.7 0 4.8 4.8 0 0 1 0 6.7z", "M12 20.4 4.5 12.7a4.8 4.8 0 0 1 0-6.7 4.7 4.7 0 0 1 6.7 0l.8.8.8-.8a4.7 4.7 0 0 1 6.7 0 4.8 4.8 0 0 1 0 6.7z", soft = true)
    val addCircle = draw("addCircle", 2f, "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0zM12 7.2v9.6M7.2 12h9.6")
    val minusCircle = draw("minusCircle", 2f, "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0zM7.2 12h9.6")
    val download = draw("download", 2f, "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0zM12 6.5v9.5M7.8 12.2 12 16.4l4.2-4.2")
    val downloadOn = draw("downloadOn", 0f, "", "M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0zM11 6.2H13V13.4L15.5 10.9L16.9 12.3L12 17.2L7.1 12.3L8.5 10.9L11 13.4z")
    val checkOn = draw("checkOn", 0f, "", "M2 12a10 10 0 1 0 20 0a10 10 0 1 0 -20 0zM10.4 17L5.8 12.4L7.2 11L10.4 14.2L16.8 7.8L18.2 9.2z")
    val check = draw("check", 2.4f, "M4 12.5l5.5 5.5L20 7.5")
    val checkBold = draw("checkBold", 3.6f, "M4 12.5l5.5 5.5L20 7.5")
    val shuffle = draw("shuffle", 2f, "M2.5 7h4.3l8.7 10H20.5M2.5 17h4.3l2.7-3.1M12.8 10.1 15.5 7H20.5M17.5 3.7 20.8 7l-3.3 3.3M17.5 13.7 20.8 17l-3.3 3.3")
    val play = draw("play", 1.4f, "M7.5 4.6v14.8L19.8 12z", "M7.5 4.6v14.8L19.8 12z", soft = true)
    val pause = draw("pause", 0f, "", "M5.8 4h4.4v16H5.8zM13.8 4h4.4v16h-4.4z")
    val next = draw("next", 0f, "", "M4.5 4v16L16.5 12.9V20h3V4h-3v7.1z")
    val previous = draw("previous", 0f, "", "M19.5 4v16L7.5 12.9V20h-3V4h3v7.1z")
    val repeat = draw("repeat", 2f, "M4 12.5V9a3 3 0 0 1 3-3h12M15.8 2.8 19 6l-3.2 3.2M20 11.5V15a3 3 0 0 1-3 3H5M8.2 14.8 5 18l3.2 3.2")
    val repeatOne = draw("repeatOne", 2f, "M4 12.5V9a3 3 0 0 1 3-3h12M15.8 2.8 19 6l-3.2 3.2M20 11.5V15a3 3 0 0 1-3 3H5M8.2 14.8 5 18l3.2 3.2M10.5 10.6l2-1.2v5.8")
    val queue = draw("queue", 2f, "M4 5h16v5.5H4zM3 15h18M3 20h18")
    val timer = draw("timer", 2f, "M4.3 13.5a7.7 7.7 0 1 0 15.4 0a7.7 7.7 0 1 0 -15.4 0zM12 14.5V9.5M8.8 2.8h6.4")
    val lock = draw("lock", 2f, "M5 10.5h14V20H5zM8 10.5V7.5a4 4 0 0 1 8 0v3")
    val volume = draw("volume", 2f, "M12.5 4.6v14.8L3.5 14.2V9.8zM16 8.2a4.6 4.6 0 0 1 0 7.6M18.3 4.8a9 9 0 0 1 0 14.4")
    val bars = draw("bars", 0f, "", "M3.5 10h4v11h-4zM10 3h4v18h-4zM16.5 13h4v8h-4z")
    val saver = draw("saver", 0f, "", "M4.5 13h3.5v4.5H4.5zM10.25 9h3.5v8.5h-3.5zM16 4h3.5v13.5H16zM3 19.5h18v2H3z")
    val info = draw("info", 2f, "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0zM12 11v6", "M10.7 8a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0z")
    val account = draw("account", 2f, "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0zM9 10a3 3 0 1 0 6 0a3 3 0 1 0 -6 0zM6 18.5c1-3 3.3-4 6-4s5 1 6 4")
    val hidden = draw("hidden", 2f, "M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12zM9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0zM4.5 20.5 19.5 3.5")
    val cast = draw("cast", 2f, "M14 4h7v16h-7zM11 16.5H3V6h8M5.5 20H11", "M15.8 14.8a1.7 1.7 0 1 0 3.4 0a1.7 1.7 0 1 0 -3.4 0zM16.5 8.3a1 1 0 1 0 2 0a1 1 0 1 0 -2 0z")
    val phone = draw("phone", 2f, "M6.5 2.5h11v19h-11zM10 17.8h4")
    val headphones = draw("headphones", 2f, "M4 14.5V12a8 8 0 0 1 16 0v2.5", "M3 13.5h4.6V21H3zM16.4 13.5H21V21h-4.6z")
    val speaker = draw("speaker", 2f, "M5 2.5h14v19H5zM8.8 14.5a3.2 3.2 0 1 0 6.4 0a3.2 3.2 0 1 0 -6.4 0z", "M10.6 7a1.4 1.4 0 1 0 2.8 0a1.4 1.4 0 1 0 -2.8 0z")
    val grid = draw("grid", 2f, "M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z")
    val list = draw("list", 2f, "M8.5 5.5H21M8.5 12H21M8.5 18.5H21", "M3 4.3h2.4v2.4h-2.4zM3 10.8h2.4v2.4h-2.4zM3 17.3h2.4v2.4h-2.4z")
    val sort = draw("sort", 2f, "M7.5 4v15M3.5 15.5l4 4 4-4M16.5 20V5M12.5 8.5l4-4 4 4")
    val close = draw("close", 2f, "M5 5l14 14M19 5 5 19")
    val drag = draw("drag", 2f, "M3.5 6.5h17M3.5 12h17M3.5 17.5h17")
    val up = draw("up", 3.2f, "M12 21V5M4.8 12 12 4.8l7.2 7.2")
    val downArrow = draw("downArrow", 3.2f, "M12 3v16M4.8 12 12 19.2l7.2-7.2")
    val album = draw("album", 2f, "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0zM9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0z")
    val person = draw("person", 2f, "M8 7.5a4 4 0 1 0 8 0a4 4 0 1 0 -8 0zM4 20.5v-.5a5 5 0 0 1 5-5h6a5 5 0 0 1 5 5v.5z")
    val mix = draw("mix", 2f, "M8 8a5.7 5.7 0 0 0 0 8M16 8a5.7 5.7 0 0 1 0 8M4.9 4.9a10 10 0 0 0 0 14.2M19.1 4.9a10 10 0 0 1 0 14.2", "M9.8 12a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0 -4.4 0z")
    val note = draw("note", 2f, "M9 18V5.3l11-2.2V16M3.4 18a2.8 2.8 0 1 0 5.6 0a2.8 2.8 0 1 0 -5.6 0zM14.4 16a2.8 2.8 0 1 0 5.6 0a2.8 2.8 0 1 0 -5.6 0z")
    val trash = draw("trash", 2f, "M3.5 6.5h17M8.5 6.5V3.5h7v3M6 6.5 7 20.5h10l1-14M10.2 10v7M13.8 10v7")
    val offline = draw("offline", 2f, "M3.5 3l17.5 17.5M8.3 15.6a5.2 5.2 0 0 1 6.4-.7M4.9 12a10 10 0 0 1 5.3-2.9M14.8 9.3a10 10 0 0 1 4.3 2.7M1.8 8.6a14.5 14.5 0 0 1 4.3-2.8M10.3 4.5a14.5 14.5 0 0 1 11.9 4.1", "M10.5 19a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0 -3 0z")
}
