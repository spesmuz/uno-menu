package uz.uno.airways.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

/** The web menu's own SVG icons (24×24), so every button looks the same as in the old app. */
object Ic {
    private fun circle(cx: Float, cy: Float, r: Float) = "M${cx - r},${cy}a$r,$r 0 1,0 ${2 * r},0a$r,$r 0 1,0 ${-2 * r},0z"
    private fun rect(x: Float, y: Float, w: Float, h: Float, r: Float) =
        "M${x + r},${y}h${w - 2 * r}a$r,$r 0 0 1 $r,$r v${h - 2 * r}a$r,$r 0 0 1 ${-r},$r h${-(w - 2 * r)}a$r,$r 0 0 1 ${-r},${-r} v${-(h - 2 * r)}a$r,$r 0 0 1 $r,${-r}z"

    private fun icon(name: String, stroke: Float, vararg d: String, fill: Boolean = false, fills: Set<Int> = emptySet()): ImageVector {
        val b = ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f)
        d.forEachIndexed { i, p ->
            if (fill || i in fills) b.addPath(addPathNodes(p), fill = SolidColor(Color.White))
            else b.addPath(addPathNodes(p), stroke = SolidColor(Color.White), strokeLineWidth = stroke, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round)
        }
        return b.build()
    }

    val search = icon("search", 1.8f, circle(11f, 11f, 7f), "m20 20-3.5-3.5")
    val bell = icon("bell", 1.8f, "M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9", "M10.3 21a1.94 1.94 0 0 0 3.4 0")
    val cart = icon("cart", 1.8f, circle(9f, 20f, 1.4f), circle(18f, 20f, 1.4f), "M2.5 3h2.6l2.4 12.2a1.6 1.6 0 0 0 1.6 1.3h8.7a1.6 1.6 0 0 0 1.6-1.2L21 7H6")
    val chevL = icon("chevL", 2f, "m15 6-6 6 6 6")
    val chevR = icon("chevR", 2f, "m9 6 6 6-6 6")
    val plus = icon("plus", 2.6f, "M12 5v14M5 12h14")
    val minus = icon("minus", 2.6f, "M5 12h14")
    val x = icon("x", 2.2f, "M6 6l12 12M18 6 6 18")
    val check = icon("check", 2.2f, "m5 12 5 5 9-10")
    val trash = icon("trash", 2f, "M3 6h18", "M8 6V4h8v2", "M19 6l-1 14H6L5 6", "M10 11v6M14 11v6")
    val flame = icon("flame", 2f, "M12 22c4 0 7-3 7-7 0-4-3-6-4-10-2 2-3 4-3 6-1-1-2-2-2-4-3 3-5 5-5 8 0 4 3 7 7 7z")
    val info = icon("info", 2f, circle(12f, 12f, 9f), "M12 11v5", "M12 8h.01")
    val sound = icon("sound", 2f, "M11 5 6 9H2v6h4l5 4V5z", "M15.5 8.5a5 5 0 0 1 0 7", "M19 5a10 10 0 0 1 0 14")
    val receipt = icon("receipt", 1.9f, "M5 3h14v18l-3-2-2 2-2-2-2 2-2-2-3 2z", "M9 8h6M9 12h6")
    val scooter = icon("scooter", 2f, circle(6f, 17f, 2.5f), circle(18f, 17f, 2.5f), "M8.5 17h7M14 6h3l2 7M4 13h7l2-4h-3M17 13h-4")
    val pin = icon("pin", 2f, "M12 21s-7-6.1-7-11.5A7 7 0 0 1 19 9.5C19 14.9 12 21 12 21z", circle(12f, 9.5f, 2.5f))
    val back = icon("back", 2.2f, "M15 6l-6 6 6 6")
    val sparkle = icon("sparkle", 0f, "M12 2.5l1.9 5.3 5.3 1.9-5.3 1.9L12 16.9l-1.9-5.3-5.3-1.9 5.3-1.9z", "M19 14.5l.9 2.3 2.3.9-2.3.9-.9 2.3-.9-2.3-2.3-.9 2.3-.9z", fill = true)
    val star = icon("star", 0f, "M12 2.6l2.85 6.03 6.62.8-4.88 4.55 1.27 6.55L12 17.3l-5.86 3.23 1.27-6.55L2.53 9.43l6.62-.8z", fill = true)
    // bottom tab bar + pages
    val tMenu = icon("tMenu", 2f, "M3 2v7c0 1.1.9 2 2 2h4a2 2 0 0 0 2-2V2", "M7 2v20", "M21 15V2a5 5 0 0 0-5 5v6c0 1.1.9 2 2 2h3Zm0 0v7")
    val tBook = icon("tBook", 2f, rect(3f, 4f, 18f, 17f, 3f), "M8 2v4M16 2v4M3 9h18M12 13v5M9.5 15.5h5")
    val tPlane = icon("tPlane", 0f, "M21 15.5v-2l-8-5V3.5a1.5 1.5 0 0 0-3 0V8.5l-8 5v2l8-2.5V18l-2 1.5V21l3.5-1 3.5 1v-1.5L13 18v-5z", fill = true)
    val tUser = icon("tUser", 2f, circle(12f, 12f, 9.5f), circle(12f, 10f, 3.2f), "M6 18.5c1.5-2.4 3.6-3.5 6-3.5s4.5 1.1 6 3.5")
    val phone = icon("phone", 0f, "M6.6 10.8a15.1 15.1 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25 11.4 11.4 0 0 0 3.6.57 1 1 0 0 1 1 1V20a1 1 0 0 1-1 1A17 17 0 0 1 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.25.2 2.45.57 3.57a1 1 0 0 1-.25 1z", fill = true)
    val map = icon("map", 2f, "M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z", circle(12f, 9.5f, 2.5f))
    val cam = icon("cam", 2f, rect(3f, 3f, 18f, 18f, 5f), circle(12f, 12f, 4f), circle(17.5f, 6.5f, 1f), fills = setOf(2))
    val share = icon("share", 2f, "M12 3v12M8 7l4-4 4 4M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-7")
    val music = icon("music", 2f, "M9 18V5l12-2v13", circle(6f, 18f, 3f), circle(18f, 16f, 3f))
    val seats = icon("seats", 2f, circle(9f, 8f, 3f), circle(17f, 9f, 2.5f), "M3 20c0-3.3 2.7-6 6-6s6 2.7 6 6M15 14.5c3 0 6 2 6 5.5")
    val gift = icon("gift", 2f, rect(3f, 8f, 18f, 4f, 1f), "M5 12v9h14v-9M12 8v13M12 8S10.5 3 8 3.5 7.5 8 12 8zm0 0s1.5-5 4-4.5S16.5 8 12 8z")
    val down = icon("down", 2.2f, "m6 9 6 6 6-6")
    val cal = icon("cal", 2f, rect(3f, 4f, 18f, 17f, 3f), "M8 2v4M16 2v4M3 9h18")
}
