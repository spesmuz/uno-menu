package uz.uno.airways.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.data.Net
import uz.uno.airways.data.Prefs
import uz.uno.airways.data.Repo

/** "How was your visit?" — once after a booked visit (2 h – 4 days later), as in the web app.
 *  4–5 stars invite a Google/Yandex/2GIS review, lower marks go to the management only. */
fun rateCandidate(): JSONObject? {
    if (!Repo.settings.value.grow.optBoolean("rateOn", true)) return null
    val now = System.currentTimeMillis(); val list = Prefs.bookings
    return (0 until list.length()).mapNotNull { list.optJSONObject(it) }
        .filter { !it.optBoolean("rated") && !it.optBoolean("banq") && it.optLong("at") < now - 2 * 3600_000 && it.optLong("at") > now - 4 * 86400_000 }
        .maxByOrNull { it.optLong("at") }
}

private fun markRated(id: Long) {
    val list = Prefs.bookings; val out = JSONArray()
    for (i in 0 until list.length()) list.optJSONObject(i)?.let { if (it.optLong("id") == id) it.put("rated", true); out.put(it) }
    Prefs.bookings = out
}

@Composable
fun RateVisit(b: JSONObject, onClose: () -> Unit) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val g = Repo.settings.collectAsState().value.grow
    var stars by remember { mutableIntStateOf(0) }
    var step by remember { mutableIntStateOf(0) }
    var note by remember { mutableStateOf("") }
    val id = b.optLong("id")
    fun send(c: String) {
        scope.launch { Net.rpc("uno_feedback_add", JSONObject().put("p_device", Prefs.device).put("p_stars", stars).put("p_comment", c.ifBlank { null } ?: JSONObject.NULL)
            .put("p_name", Prefs.name.ifBlank { null } ?: JSONObject.NULL).put("p_phone", Prefs.phone.ifBlank { null } ?: JSONObject.NULL).put("p_booking", if (id in 1 until 1_000_000_000_000) id else JSONObject.NULL)) }
    }
    fun close(mark: Boolean) { if (mark) markRated(id); onClose() }
    fun open(u: String) { try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {} }
    Box(Modifier.fillMaxSize().background(Color(0x9E030610)).clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { close(true) }.padding(16.dp),
        contentAlignment = Alignment.BottomCenter) {
        Column(Modifier.widthIn(max = 460.dp).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Brush.verticalGradient(listOf(Color(0xFF141B33), Color(0xFF0B1022))))
            .border(1.dp, Color(0x1FFFFFFF), RoundedCornerShape(22.dp)).clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {}
            .padding(start = 18.dp, end = 18.dp, top = 22.dp, bottom = 14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            val title: @Composable (String) -> Unit = { Text(it, color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 20.wp(), textAlign = TextAlign.Center, fontFamily = Manr) }
            val p: @Composable (String) -> Unit = { Text(it, Modifier.padding(top = 8.dp, bottom = 12.dp), color = Color.White.copy(alpha = .78f), fontSize = 15.wp(), lineHeight = 22.wp(), textAlign = TextAlign.Center, fontFamily = Manr) }
            val row: @Composable () -> Unit = {
                Row(Modifier.padding(top = 10.dp, bottom = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (i in 1..5) Text("★", Modifier.clickable { stars = i; if (step == 0) { step = 1; markRated(id); if (i >= 4) send("") } }.padding(2.dp),
                        color = if (i <= stars) C.wGold else Color(0x38FFFFFF), fontSize = 40.sp)
                }
            }
            val later: @Composable (String, Boolean) -> Unit = { s, mark -> Text(s, Modifier.padding(top = 10.dp).clickable { close(mark) }.padding(8.dp), color = Color.White.copy(alpha = .55f), fontWeight = FontWeight.SemiBold, fontSize = 14.wp(), fontFamily = Manr) }
            when {
                step == 0 -> { title(t("rt.title")); p(t("rt.sub")); row(); later(t("rt.later"), false) }
                step == 1 && stars >= 4 -> {
                    title(t("rt.thanks")); row(); p(t("rt.ask"))
                    val gl = g.optString("reviewG").ifBlank { "https://www.google.com/maps/search/?api=1&query=" + Uri.encode("UNO Airways Restaurante, $ADDRESS") }
                    WBtn("⭐ " + t("rt.google")) { open(gl); close(true) }
                    g.optString("reviewY").takeIf { it.isNotBlank() }?.let { u -> WBtn(t("rt.yandex"), Modifier.padding(top = 10.dp), ghost = true) { open(u); close(true) } }
                    g.optString("review2gis").takeIf { it.isNotBlank() }?.let { u -> WBtn(t("rt.gis"), Modifier.padding(top = 10.dp), ghost = true) { open(u); close(true) } }
                    later(t("rt.close"), true)
                }
                step == 1 -> {
                    title(t("rt.title")); row(); p(t("rt.bad"))
                    WInput(note, { note = it }, lines = 4)
                    WBtn(t("rt.send"), Modifier.padding(top = 12.dp)) { send(note.trim()); step = 2 }
                    later(t("rt.close"), true)
                }
                else -> { title(t("rt.thanks")); p(t("rt.sent")); WBtn(t("rt.close")) { close(true) } }
            }
        }
    }
}
