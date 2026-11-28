package uz.uno.airways.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import uz.uno.airways.R
import uz.uno.airways.data.Prefs

/** colours of the web menu's "classic" theme (index.html :root) */
object C {
    val ink = Color(0xFF0E0F12)          // --ink: page background
    val panel = Color(0xFF17181C)        // --panel: cart drawer
    val card = Color(0xFF1E2026)
    val chip = Color(0xFF1A1C21)         // tabs, icon buttons, cart button, facts
    val cardTop = Color(0xFF2A2C33)      // dish card gradient
    val cardBot = Color(0xFF1B1D22)
    val line = Color(0x1AFFFFFF)         // --line rgba(255,255,255,.10)
    val gold = Color(0xFFE8B04B)
    val gold2 = Color(0xFFF3C873)
    val text = Color(0xFFF3EFE7)
    val muted = Color(0xFFA39E94)
    val tabText = Color(0xFFC9C3B8)
    val desc = Color(0xFFBDB7AC)
    val dark = Color(0xFF17130A)         // text on gold
    val detailBg = Color(0xFF0A0908)
    val red = Color(0xFFFF9C9C)
    val green = Color(0xFF7CE0A6)
    // pages (Bron / UNO / Profil)
    val pageTop = Color(0xFF02040C)
    val pageMid = Color(0xFF06102A)
    val pageBot = Color(0xFF081634)
    val wGold = Color(0xFFFFC94D)
    val wGold1 = Color(0xFFFFE08A)
    val wDark = Color(0xFF1A1306)
    val wField = Color(0x8C020814)       // rgba(2,8,20,.55)
    val wLine = Color(0x29FFFFFF)        // rgba(255,255,255,.16)
    val miles = Color(0xFFFFD27A)
}

/* the web menu's fonts: Montserrat for names/headings, Manrope for everything else (OFL; static weights cut from the variable fonts) */
val Mont = FontFamily(
    Font(R.font.montserrat_500, FontWeight.Medium), Font(R.font.montserrat_600, FontWeight.SemiBold), Font(R.font.montserrat_700, FontWeight.Bold),
    Font(R.font.montserrat_800, FontWeight.ExtraBold), Font(R.font.montserrat_900, FontWeight.Black),
)
val Manr = FontFamily(
    Font(R.font.manrope_400, FontWeight.Normal), Font(R.font.manrope_500, FontWeight.Medium), Font(R.font.manrope_600, FontWeight.SemiBold),
    Font(R.font.manrope_700, FontWeight.Bold), Font(R.font.manrope_800, FontWeight.ExtraBold),
)

val LocalLang = staticCompositionLocalOf { "uz" }

class LangState { var lang by mutableStateOf(Prefs.lang); fun set(l: String) { lang = l; Prefs.lang = l } }

@Composable
fun t(k: String): String = I18n.t(LocalLang.current, k)
fun tr(lang: String, k: String): String = I18n.t(lang, k)

@Composable
fun UnoTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(primary = C.gold, onPrimary = C.dark, background = C.ink, onBackground = C.text, surface = C.panel, onSurface = C.text),
        typography = androidx.compose.material3.Typography().let { ty ->
            androidx.compose.material3.Typography(
                bodyLarge = ty.bodyLarge.copy(fontFamily = Manr), bodyMedium = ty.bodyMedium.copy(fontFamily = Manr), bodySmall = ty.bodySmall.copy(fontFamily = Manr),
                labelLarge = ty.labelLarge.copy(fontFamily = Manr), labelMedium = ty.labelMedium.copy(fontFamily = Manr), titleMedium = ty.titleMedium.copy(fontFamily = Manr),
            )
        },
        content = content,
    )
}

/** 1 234 567 (thin groups, like the web's num()) */
fun num(n: Long): String = n.toString().reversed().chunked(3).joinToString(" ").reversed().replace("- ", "-")
fun fmtL(n: Long, lang: String) = num(n) + " " + tr(lang, "cur")
/** header cart: 1 800 000 -> "1,8 mln so'm" */
fun fmtShort(n: Long, lang: String): String {
    if (n < 1_000_000) return fmtL(n, lang)
    val v = Math.round(n / 1e5) / 10.0
    var s = if (v % 1.0 != 0.0) String.format(java.util.Locale.US, "%.1f", v) else v.toLong().toString()
    if (lang != "en") s = s.replace(".", ",")
    return s + " " + (mapOf("uz" to "mln", "ru" to "млн", "en" to "M")[lang] ?: "mln") + " " + tr(lang, "cur")
}
fun dmy(iso: String): String { val p = iso.take(10).split("-"); return if (p.size == 3) "${p[2]}.${p[1]}.${p[0]}" else iso }
