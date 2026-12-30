package uz.uno.airways.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.*
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import org.json.JSONObject
import uz.uno.airways.data.Prefs
import uz.uno.airways.data.Repo
import uz.uno.airways.data.Settings

/** Restaurant tablets: each time the screen is unlocked the waiter picks the zone and the table the guests sat at
 *  (switch and zones: admin panel → Restoran → «Hududlar va stollar»). Same rules as the web menu:
 *  the pick lasts 12 h, waiter / bill calls go out with "ZONE N" as the table. */
object TablePick {
    class Zone(val name: String, val tables: List<Int>)
    var open by mutableStateOf(false)
    var ver by mutableIntStateOf(0)
    var toast by mutableStateOf<String?>(null)
    private val STAFF = setOf("waiter", "att", "admin", "kassa", "cleaner", "chef", "buyer")
    private val DEFAULT = listOf("BUSINESS" to "1-24", "COMFORT" to "1-19", "BALKON" to "1-10", "KONFERENSIYA" to "1-5", "VIP" to "1-6")

    fun parse(spec: String): List<Int> {
        val out = LinkedHashSet<Int>()
        spec.split(Regex("[,\\s]+")).forEach { p ->
            val m = Regex("^(\\d{1,4})(?:-(\\d{1,4}))?$").find(p) ?: return@forEach
            var a = m.groupValues[1].toInt(); var b = m.groupValues[2].toIntOrNull() ?: a
            if (b < a) { val t = a; a = b; b = t }
            for (i in a..b) { if (out.size >= 300) break; out.add(i) }
        }
        return out.toList()
    }

    fun zones(s: Settings): List<Zone> {
        val a = s.raw.optJSONArray("zones")
        val list = if (a != null && a.length() > 0) (0 until a.length()).mapNotNull { a.optJSONObject(it) }.map { it.optString("name") to it.optString("tables") }
                   else DEFAULT
        return list.filter { it.first.isNotBlank() }.map { Zone(it.first, parse(it.second)) }
    }

    fun on(s: Settings) = s.raw.optBoolean("zonePick", false)

    /** "BUSINESS 5", or "" when nothing (valid) was picked */
    fun current(s: Settings): String {
        if (!on(s)) return ""
        return try {
            val o = JSONObject(Prefs.tablePick.ifBlank { return "" })
            if (System.currentTimeMillis() - o.optLong("at") > 12 * 3600_000L) { Prefs.tablePick = ""; return "" }
            val t = o.optString("t"); if (t.isBlank()) "" else (o.optString("zone").let { if (it.isBlank()) "" else "$it " } + t)
        } catch (_: Exception) { "" }
    }

    private fun canRun(s: Settings) = on(s) && Prefs.deviceMode !in STAFF && Repo.tabletMode

    /** the screen was unlocked: forget the last table and ask again */
    fun ask(s: Settings) {
        if (!canRun(s)) return
        Prefs.tablePick = ""; ver++
        open = true
    }

    fun pick(zone: String, t: Int) {
        Prefs.tablePick = JSONObject().put("zone", zone).put("t", t.toString()).put("at", System.currentTimeMillis()).toString()
        ver++
    }
}

@Composable
fun ZonePicker(settings: Settings) {
    val zones = remember(settings) { TablePick.zones(settings) }
    var zone by remember { mutableStateOf<TablePick.Zone?>(null) }
    var picked by remember { mutableStateOf<Int?>(null) }
    BackHandler { if (zone != null) zone = null else TablePick.open = false }
    LaunchedEffect(picked) {
        val z = zone; val p = picked ?: return@LaunchedEffect
        delay(380); TablePick.pick(z!!.name, p); TablePick.toast = "${z.name} · $p-stol"; TablePick.open = false
    }
    val gold = C.pGold
    val wide = LocalConfiguration.current.screenWidthDp >= 640
    Box(Modifier.fillMaxSize()
        .background(Brush.radialGradient(listOf(Color(0x73463416), Color(0xFF0A0B0D)), radius = 1400f))
        .background(Color(0xFF0A0B0D).copy(alpha = .55f))
        .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
        .systemBarsPadding().padding(horizontal = 16.dp, vertical = 18.dp),
        contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 760.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            val z = zone
            if (z == null) {
                Text("Mijoz qaysi zonaga o'tirdi?", color = C.pText, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = if (wide) 26.sp else 19.sp, textAlign = TextAlign.Center)
                Text("Zonani tanlang", color = C.pMuted, fontFamily = Manr, fontSize = 13.sp, modifier = Modifier.offset(y = (-6).dp))
                LazyVerticalGrid(GridCells.Fixed(if (wide) 3 else 2), Modifier.fillMaxWidth().weight(1f, fill = false),
                    horizontalArrangement = Arrangement.spacedBy(if (wide) 14.dp else 10.dp), verticalArrangement = Arrangement.spacedBy(if (wide) 14.dp else 10.dp)) {
                    itemsIndexed(zones) { i, it ->
                        Pop(i) {
                            Column(Modifier.fillMaxWidth().height(if (wide) 104.dp else 84.dp).clip(RoundedCornerShape(20.dp))
                                .background(Brush.verticalGradient(listOf(Color(0xFF24211A), Color(0xFF15161A))))
                                .border(1.dp, gold.copy(alpha = .28f), RoundedCornerShape(20.dp))
                                .clickable { Sfx.play("tick"); zone = it },
                                verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(it.name, color = C.pText, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = if (wide) 20.sp else 16.sp, maxLines = 1)
                                Text("${it.tables.size} ta stol", color = gold, fontFamily = Manr, fontWeight = FontWeight.SemiBold, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
                            }
                        }
                    }
                }
            } else {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("‹ Zonalar", Modifier.clip(RoundedCornerShape(12.dp)).background(Color(0xFF1A1B20)).border(1.dp, C.pLine, RoundedCornerShape(12.dp))
                        .clickable { zone = null; picked = null }.padding(horizontal = 14.dp, vertical = 10.dp), color = C.pText, fontFamily = Manr, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                    Text(z.name, color = C.pText, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = if (wide) 26.sp else 19.sp)
                }
                Text("Mijoz o'tirgan stol raqamini tanlang", color = C.pMuted, fontFamily = Manr, fontSize = 13.sp, modifier = Modifier.offset(y = (-6).dp))
                if (z.tables.isEmpty()) Text("Bu zonaga stol raqamlari kiritilmagan (admin panel).", color = C.pMuted, fontFamily = Manr, fontSize = 14.sp)
                LazyVerticalGrid(GridCells.Adaptive(if (wide) 72.dp else 58.dp), Modifier.fillMaxWidth().weight(1f, fill = false),
                    horizontalArrangement = Arrangement.spacedBy(if (wide) 12.dp else 10.dp), verticalArrangement = Arrangement.spacedBy(if (wide) 12.dp else 10.dp)) {
                    itemsIndexed(z.tables) { i, t ->
                        val on = picked == t
                        Pop(minOf(i, 24)) {
                            Box(Modifier.fillMaxWidth().height(if (wide) 70.dp else 58.dp).clip(RoundedCornerShape(16.dp))
                                .background(if (on) gold else Color(0xFF1A1B20))
                                .border(1.dp, if (on) gold else Color(0x1AFFFFFF), RoundedCornerShape(16.dp))
                                .clickable(enabled = picked == null) { Sfx.play("add"); picked = t }, contentAlignment = Alignment.Center) {
                                Text("$t", color = if (on) C.pDark else C.pText, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = if (wide) 26.sp else 22.sp)
                            }
                        }
                    }
                }
            }
            Text("O'tkazib yuborish", Modifier.clickable { TablePick.open = false }.padding(8.dp), color = C.pMuted, fontFamily = Manr, fontSize = 14.sp, textDecoration = TextDecoration.Underline)
        }
    }
}

/** the web's entrance: each button rises and fades in, one after another */
@Composable
private fun Pop(i: Int, content: @Composable () -> Unit) {
    val a = remember { Animatable(0f) }
    LaunchedEffect(Unit) { delay(i * 45L); a.animateTo(1f, tween(420, easing = CubicBezierEasing(.2f, .8f, .2f, 1f))) }
    Box(Modifier.graphicsLayer { alpha = a.value; translationY = (1 - a.value) * 18.dp.toPx() }) { content() }
}
