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

/** one menu theme (admin → Restoran → Menyu mavzusi; settings/main.theme), colours taken from index.html html.th-* */
class Pal(
    val id: String, val ink: Color, val panel: Color, val chip: Color, val chipLine: Color,
    val cardTop: Color, val cardBot: Color, val cardLine: Color, val cardLineOn: Color, val media1: Color, val media2: Color,
    val line: Color, val gold: Color, val gold2: Color, val text: Color, val muted: Color, val tabText: Color, val desc: Color, val dark: Color,
    val onTop: Color, val onBot: Color, val onText: Color, val addTop: Color, val addBot: Color, val addText: Color,
    val price: Color, val badgeBg: Color, val detailBg: Color, val glow: Color, val mono: Boolean = false,
)

object Th {
    val CLASSIC = Pal("classic", ink = Color(0xFF0E0F12), panel = Color(0xFF17181C), chip = Color(0xFF1A1C21), chipLine = Color(0x1AFFFFFF),
        cardTop = Color(0xFF2A2C33), cardBot = Color(0xFF1B1D22), cardLine = Color(0x14FFFFFF), cardLineOn = Color(0x80E8B04B), media1 = Color(0xFF34363E), media2 = Color(0xFF1F2126),
        line = Color(0x1AFFFFFF), gold = Color(0xFFE8B04B), gold2 = Color(0xFFF3C873), text = Color(0xFFF3EFE7), muted = Color(0xFFA39E94), tabText = Color(0xFFC9C3B8),
        desc = Color(0xFFBDB7AC), dark = Color(0xFF17130A), onTop = Color(0xFFE8B04B), onBot = Color(0xFFE8B04B), onText = Color(0xFF17130A),
        addTop = Color(0xFFE8B04B), addBot = Color(0xFFE8B04B), addText = Color(0xFF17130A), price = Color(0xFFE8B04B), badgeBg = Color(0xB80E0F12),
        detailBg = Color(0xFF0A0908), glow = Color(0xFFE8B04B))
    /* Aurora: glass over a night sea with the northern lights */
    val AURORA = Pal("aurora", ink = Color(0xFF010208), panel = Color(0xF0141A3C), chip = Color(0x29FFFFFF), chipLine = Color(0x80FFFFFF),
        cardTop = Color(0x3DFFFFFF), cardBot = Color(0x1F121646), cardLine = Color(0x9EFFFFFF), cardLineOn = Color(0xCCFFFFFF), media1 = Color(0x38FFFFFF), media2 = Color(0x08FFFFFF),
        line = Color(0x6BFFFFFF), gold = Color(0xFFFFE3D6), gold2 = Color(0xFFFFFFFF), text = Color(0xFFFFFFFF), muted = Color(0xD1FFFFFF), tabText = Color(0xEBFFFFFF),
        desc = Color(0xFFFFFFFF), dark = Color(0xFF22183A), onTop = Color(0xF2FFFFFF), onBot = Color(0xA6FFFFFF), onText = Color(0xFF22183A),
        addTop = Color(0xE6FFB49B), addBot = Color(0xCCF46C4A), addText = Color(0xFFFFFFFF), price = Color(0xFFFFFFFF), badgeBg = Color(0x8C0E1030),
        detailBg = Color(0xF20B1030), glow = Color(0xFFFF8C6E))
    /* Boarding pass: glass tickets above the night earth, departures-board tabs */
    val BOARDING = Pal("boarding", ink = Color(0xFF050B1E), panel = Color(0xF2081028), chip = Color(0x24FFFFFF), chipLine = Color(0x47FFFFFF),
        cardTop = Color(0x592A3C70), cardBot = Color(0x4D0C183A), cardLine = Color(0x6BFFFFFF), cardLineOn = Color(0x9EFFFFFF), media1 = Color(0x29FFFFFF), media2 = Color(0x08FFFFFF),
        line = Color(0x2EFFFFFF), gold = Color(0xFFFFC94D), gold2 = Color(0xFFFFE08A), text = Color(0xFFF2F6FF), muted = Color(0xFFA9B8D6), tabText = Color(0xFFFFD872),
        desc = Color(0xD9EBF2FF), dark = Color(0xFF120C00), onTop = Color(0xFFFFDB5C), onBot = Color(0xFFFFC530), onText = Color(0xFF120C00),
        addTop = Color(0xFFFFD866), addBot = Color(0xFFFFBE2E), addText = Color(0xFF140D00), price = Color(0xFFFFC94D), badgeBg = Color(0x8C030816),
        detailBg = Color(0xF5030714), glow = Color(0xFF5A96FF), mono = true)
    /* Liquid glass: black & white flowing chrome */
    val LIQUID = Pal("liquid", ink = Color(0xFF060606), panel = Color(0xF0101216), chip = Color(0x1FFFFFFF), chipLine = Color(0x80FFFFFF),
        cardTop = Color(0x38FFFFFF), cardBot = Color(0x7308090C), cardLine = Color(0x73FFFFFF), cardLineOn = Color(0xB3FFFFFF), media1 = Color(0x38FFFFFF), media2 = Color(0x08FFFFFF),
        line = Color(0x4DFFFFFF), gold = Color(0xFF9BDCFF), gold2 = Color(0xFFE6F6FF), text = Color(0xFFFFFFFF), muted = Color(0xC7FFFFFF), tabText = Color(0xEBFFFFFF),
        desc = Color(0xFFFFFFFF), dark = Color(0xFF0A0C10), onTop = Color(0xF2FFFFFF), onBot = Color(0xA6FFFFFF), onText = Color(0xFF0A0C10),
        addTop = Color(0xFFE6F6FF), addBot = Color(0xFF6FC3F5), addText = Color(0xFF06121C), price = Color(0xFF9BDCFF), badgeBg = Color(0x99000000),
        detailBg = Color(0xF2060708), glow = Color(0xFF96D2FF))
    /* New Year: a snowy night in a pine forest — emerald velvet cards with gold edges, red buttons, frosted glass chips, a garland of lights */
    val YANGIYIL = Pal("yangiyil", ink = Color(0xFF04110C), panel = Color(0xF20B2A1C), chip = Color(0xB3082016), chipLine = Color(0x66F6E9D0),
        cardTop = Color(0xFF1D5A3A), cardBot = Color(0xFF0C3020), cardLine = Color(0x99F3C55B), cardLineOn = Color(0xFFF3C55B), media1 = Color(0xFF0E2B1D), media2 = Color(0xFF061710),
        line = Color(0x33FFF6E6), gold = Color(0xFFF3C55B), gold2 = Color(0xFFFFE19A), text = Color(0xFFFFF8EC), muted = Color(0xFFD8C9A8), tabText = Color(0xFFF6E9D0),
        desc = Color(0xE0FFF6E6), dark = Color(0xFF1E0B08), onTop = Color(0xFFE8414C), onBot = Color(0xFFB71C29), onText = Color(0xFFFFF8EC),
        addTop = Color(0xFFE8414C), addBot = Color(0xFFA3141F), addText = Color(0xFFFFF8EC), price = Color(0xFFF3C55B), badgeBg = Color(0xB3061710),
        detailBg = Color(0xFF07180F), glow = Color(0xFFFFB347))
    private val ALL = listOf(CLASSIC, AURORA, BOARDING, LIQUID, YANGIYIL).associateBy { it.id }

    var p by mutableStateOf(ALL[Prefs.theme] ?: CLASSIC); private set
    /** set by the screenshot test only: wins over the admin's choice */
    var force: String? = null
    fun set(id: String) { val n = ALL[force ?: id] ?: CLASSIC; if (n.id != p.id) { p = n; if (force == null) Prefs.theme = n.id } }
}

/** colours: the menu's follow the chosen theme, the pages (Bron / UNO / Profil) keep their own navy look */
object C {
    val ink get() = Th.p.ink
    val panel get() = Th.p.panel
    val chip get() = Th.p.chip
    val chipLine get() = Th.p.chipLine
    val cardTop get() = Th.p.cardTop
    val cardBot get() = Th.p.cardBot
    val line get() = Th.p.line
    val gold get() = Th.p.gold
    val gold2 get() = Th.p.gold2
    val text get() = Th.p.text
    val muted get() = Th.p.muted
    val tabText get() = Th.p.tabText
    val desc get() = Th.p.desc
    val dark get() = Th.p.dark
    val detailBg get() = Th.p.detailBg
    val price get() = Th.p.price
    /** the classic gold, for the pages */
    private val xmas get() = Th.p.id == "yangiyil"
    val pGold get() = if (xmas) Color(0xFFF3C55B) else Color(0xFFE8B04B)
    val pText = Color(0xFFF3EFE7)
    val pMuted = Color(0xFFA39E94)
    val pDark = Color(0xFF17130A)
    val pLine = Color(0x1AFFFFFF)
    val red = Color(0xFFFF9C9C)
    val green = Color(0xFF7CE0A6)
    // pages (Bron / UNO / Profil)
    /* New Year: the pages turn into a snowy pine night too */
    val pageTop get() = if (xmas) Color(0xFF030C09) else Color(0xFF02040C)
    val pageMid get() = if (xmas) Color(0xFF0A2618) else Color(0xFF06102A)
    val pageBot get() = if (xmas) Color(0xFF0E3322) else Color(0xFF081634)
    val glowA get() = if (xmas) Color(0x38E8414C) else Color(0x2E4F6EFF)
    val glowB get() = if (xmas) Color(0x2EF3C55B) else Color(0x1AFFAA5A)
    val barTop get() = if (xmas) Color(0xF7123A26) else Color(0xF7181E34)
    val barBot get() = if (xmas) Color(0xFA071A10) else Color(0xFA090C1A)
    val wGold = Color(0xFFFFC94D)
    val wGold1 = Color(0xFFFFE08A)
    val wDark = Color(0xFF1A1306)
    val wField get() = if (xmas) Color(0x8C02100A) else Color(0x8C020814)       // rgba(2,8,20,.55)
    val wLine get() = if (xmas) Color(0x38F6E9D0) else Color(0x29FFFFFF)        // rgba(255,255,255,.16)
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

/** names, tabs and prices: monospace on the boarding-pass theme */
val NameFont: FontFamily get() = if (Th.p.mono) FontFamily.Monospace else Mont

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
