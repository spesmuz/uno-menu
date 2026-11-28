package uz.uno.airways.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * The web menu draws everything on a fixed "stage" (430 px wide on phones, 1180 on landscape tablets, 820 on portrait tablets)
 * and scales it to the screen. The native menu does the same: every size below is in stage px, multiplied by [u] (dp per px),
 * so cards, fonts and gaps keep exactly the old proportions on every device.
 */
data class Geo(
    val kind: Kind, val u: Float, val fontU: Float,
    val baseW: Float, val maxW: Float, val extra: Float,
    val xs: FloatArray, val sc: FloatArray, val slot: Float,
) {
    enum class Kind { PHONE, PHONE_L, PORT, LAND }
    val phone get() = kind == Kind.PHONE || kind == Kind.PHONE_L
    val portrait get() = kind == Kind.PHONE || kind == Kind.PORT
    val px: Float.() -> Dp get() = { (this * u).dp }

    companion object {
        val OP = floatArrayOf(1f, 1f, .8f, 0f, 0f)
        val BR = floatArrayOf(1f, .55f, .36f, .3f, .3f)
        val RY = floatArrayOf(0f, 38f, 52f, 60f, 60f)

        /** same rules as fit() in index.html */
        fun of(wDp: Float, hDp: Float, fontScale: Float): Geo {
            val portrait = hDp > wDp * 1.05f
            val phone = minOf(wDp, hDp) < 560f
            val (kind, W) = when {
                phone && portrait -> Kind.PHONE to 430f
                phone -> Kind.PHONE_L to maxOf(700f, minOf(1180f, 430f * wDp / hDp))
                portrait -> Kind.PORT to 820f
                else -> Kind.LAND to 1180f
            }
            val (minH, maxH) = when (kind) { Kind.PHONE -> 680f to 1100f; Kind.PHONE_L -> 430f to 430f; Kind.PORT -> 1000f to 1900f; Kind.LAND -> 720f to 1500f }
            val H = (W * hDp / wDp).coerceIn(minH, maxH)
            val s = minOf(wDp / W, hDp / H)
            return when (kind) {
                Kind.PHONE -> Geo(kind, s, s / fontScale, 372f, 384f, 162f, floatArrayOf(0f, 292f, 392f, 452f, 492f), floatArrayOf(1f, .74f, .58f, .48f, .42f), 292f)
                Kind.PORT -> Geo(kind, s, s / fontScale, 600f, 750f, 150f, floatArrayOf(0f, 425f, 600f, 720f, 820f), floatArrayOf(1f, .6f, .48f, .4f, .36f), 420f)
                else -> Geo(kind, s, s / fontScale, 500f, 640f, 150f, floatArrayOf(0f, 355f, 550f, 690f, 790f), floatArrayOf(1f, .62f, .51f, .43f, .38f), 360f)
            }
        }

        fun lerpA(arr: FloatArray, a: Float): Float {
            val last = arr.size - 1
            val x = a.coerceIn(0f, last.toFloat())
            val i = minOf(x.toInt(), last - 1)
            val t = x - i
            return arr[i] + (arr[i + 1] - arr[i]) * t
        }
    }
}

val LocalGeo = staticCompositionLocalOf { Geo.of(412f, 900f, 1f) }

/** stage px -> dp */
@Composable fun Number.u(): Dp = (toFloat() * LocalGeo.current.u).dp
/** stage px -> sp (ignores the phone's font size setting, like the scaled web stage) */
@Composable fun Number.fu(): TextUnit = (toFloat() * LocalGeo.current.fontU).sp
/** CSS px on the pages (Bron / UNO / Profil): 1 px = 1 dp, text not scaled by the phone setting either */
@Composable fun Number.wp(): TextUnit { val d = LocalDensity.current; return (toFloat() / d.fontScale).sp }
