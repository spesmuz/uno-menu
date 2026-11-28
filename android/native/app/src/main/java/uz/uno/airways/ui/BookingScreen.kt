package uz.uno.airways.ui

import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.RemindReceiver
import uz.uno.airways.data.Net
import uz.uno.airways.data.Prefs
import java.text.SimpleDateFormat
import java.util.*

const val PHONE = "+998918816979"
const val PHONE_PRETTY = "+998 91 881 69 79"

private val ZONES = listOf("z.any", "z.family", "z.comfort", "z.business", "z.terrace", "z.vip", "z.conf")
private val OCCASIONS = listOf("o.visit", "o.bday", "o.wedding", "o.conf", "o.meeting")
private val TZ: TimeZone = TimeZone.getTimeZone("Asia/Tashkent")

fun locale(l: String): Locale = when (l) { "ru" -> Locale("ru"); "en" -> Locale.ENGLISH; else -> Locale("uz") }

@Composable
fun BookingScreen() {
    val l = LocalLang.current
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf(Prefs.name) }
    var phone by remember { mutableStateOf(Prefs.phone) }
    val days = remember { (0 until 30).map { Calendar.getInstance(TZ).apply { add(Calendar.DAY_OF_YEAR, it); set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0) }.timeInMillis } }
    var day by remember { mutableIntStateOf(0) }
    val slots = remember(day) {
        val now = System.currentTimeMillis() + 3600_000
        (20 until 48).map { days[day] + it * 30 * 60_000L }.filter { it > now }
    }
    var slot by remember(day) { mutableLongStateOf(0L) }
    LaunchedEffect(slots) { if (slot !in slots) slot = slots.firstOrNull() ?: 0L }
    var guests by remember { mutableIntStateOf(2) }
    var zone by remember { mutableIntStateOf(0) }
    var occ by remember { mutableIntStateOf(0) }
    var note by remember { mutableStateOf("") }
    var remind by remember { mutableStateOf(Prefs.remind) }
    var sending by remember { mutableStateOf(false) }
    var dialog by remember { mutableStateOf<Pair<String, String>?>(null) }
    var dialogOk by remember { mutableStateOf(true) }
    var mine by remember { mutableStateOf(Prefs.bookings) }
    val dayFmt = remember(l) { SimpleDateFormat("EEE\nd MMM", locale(l)).apply { timeZone = TZ } }
    val hm = remember { SimpleDateFormat("HH:mm", Locale.US).apply { timeZone = TZ } }
    val full = remember(l) { SimpleDateFormat("d MMMM, EEE · HH:mm", locale(l)).apply { timeZone = TZ } }

    fun call() { try { ctx.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$PHONE"))) } catch (_: Exception) {} }

    fun submit() {
        val nm = name.trim()
        val err = when { nm.length < 2 -> "book.err.name"; phone.count { it.isDigit() } < 9 -> "book.err.phone"; slot == 0L || slot < System.currentTimeMillis() -> "book.err.time"; else -> null }
        if (err != null) { dialogOk = true; dialog = I18n.t(l, "book.err.t") to I18n.t(l, err); return }
        sending = true
        Prefs.name = nm; Prefs.phone = phone.trim()
        val iso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssXXX", Locale.US).apply { timeZone = TZ }.format(Date(slot))
        val body = JSONObject().put("p_name", nm).put("p_phone", phone.trim()).put("p_at", iso).put("p_guests", guests).put("p_note", note).put("p_source", "android")
            .put("p_occasion", I18n.t("uz", OCCASIONS[occ]))
        if (zone > 0) body.put("p_zone", I18n.t("uz", ZONES[zone]))
        val at = slot; val g = guests; val z = ZONES[zone]; val o = OCCASIONS[occ]
        scope.launch {
            val r = Net.rpc("uno_booking_create", body)
            sending = false
            if (r.ok) {
                val id = r.obj()?.optInt("id") ?: 0
                val list = Prefs.bookings.apply { put(JSONObject().put("id", id).put("at", at).put("guests", g).put("zone", z).put("occasion", o)) }
                Prefs.bookings = list; mine = list
                if (remind) {
                    if (Build.VERSION.SDK_INT >= 33) (ctx as? android.app.Activity)?.requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 21)
                    val fire = at - 2 * 3600_000
                    if (fire > System.currentTimeMillis() + 60_000)
                        RemindReceiver.schedule(ctx, "b$id", fire, I18n.t(l, "remind.title"), I18n.t(l, "remind.body").replace("%@", hm.format(Date(at))).replace("%s", hm.format(Date(at))))
                }
                note = ""
                dialogOk = true; dialog = I18n.t(l, "book.ok.t") to I18n.t(l, "book.ok")
            } else {
                val m = r.message
                val k = when { m.contains("bad_phone") -> "book.err.phone"; m.contains("bad_name") -> "book.err.name"; m.contains("bad_time") -> "book.err.time"; m.contains("too_many") -> "book.err.many"; else -> "book.err" }
                dialogOk = false; dialog = I18n.t(l, "book.err.t") to I18n.t(l, k)
            }
        }
    }

    Column(Modifier.fillMaxSize().background(C.bg).statusBarsPadding().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp).padding(bottom = 30.dp)) {
        Text(t("book.title"), color = C.text, fontSize = 30.sp, fontWeight = FontWeight.Black, modifier = Modifier.padding(top = 16.dp))
        SectionTitle(t("book.guest"))
        GlassCard {
            Field(name, { name = it }, t("book.name")); Spacer(Modifier.height(10.dp))
            Field(phone, { phone = it }, t("book.phone"), phone = true)
        }
        SectionTitle(t("book.when"))
        GlassCard(pad = 12) {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                items(days.indices.toList()) { i ->
                    val sel = i == day
                    Box(Modifier.clip(RoundedCornerShape(16.dp)).background(if (sel) C.gold else Color(0x14FFFFFF)).border(1.dp, if (sel) C.gold else C.line, RoundedCornerShape(16.dp))
                        .clickableNoRipple { day = i }.padding(horizontal = 14.dp, vertical = 10.dp), contentAlignment = Alignment.Center) {
                        Text(dayFmt.format(Date(days[i])).replaceFirstChar { it.uppercase() }, color = if (sel) C.ink else C.text, fontWeight = FontWeight.Bold, fontSize = 14.sp, lineHeight = 18.sp,
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    }
                }
            }
            Spacer(Modifier.height(10.dp))
            if (slots.isEmpty()) Text(t("book.err.time"), color = C.muted)
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                items(slots) { s -> UChip(hm.format(Date(s)), s == slot) { slot = s } }
            }
            Spacer(Modifier.height(12.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(t("book.guests"), color = C.text, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                Stepper(guests, onMinus = { guests = (guests - 1).coerceAtLeast(1) }, onPlus = { guests = (guests + 1).coerceAtMost(350) })
            }
        }
        SectionTitle(t("book.zone"))
        FlowChips(ZONES.map { I18n.t(l, it) }, zone) { zone = it }
        SectionTitle(t("book.occasion"))
        FlowChips(OCCASIONS.map { I18n.t(l, it) }, occ) { occ = it }
        Spacer(Modifier.height(12.dp))
        Field(note, { note = it }, t("book.note"))
        Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(t("book.remind"), color = C.text, modifier = Modifier.weight(1f))
            Switch(remind, { remind = it; Prefs.remind = it }, colors = SwitchDefaults.colors(checkedTrackColor = C.gold, checkedThumbColor = C.ink))
        }
        GoldButton(if (sending) "…" else "✓ " + t("book.send"), Modifier.fillMaxWidth(), enabled = !sending) { submit() }
        SectionTitle(t("book.call"))
        GlassCard {
            Row(Modifier.fillMaxWidth().clickableNoRipple { call() }, verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.Phone, null, tint = C.gold); Spacer(Modifier.width(12.dp))
                Column { Text(PHONE_PRETTY, color = C.gold, fontWeight = FontWeight.ExtraBold, fontSize = 18.sp); Text(t("book.call24"), color = C.muted, fontSize = 13.sp) }
            }
        }
        val upcoming = (0 until mine.length()).mapNotNull { mine.optJSONObject(it) }.filter { it.optLong("at") > System.currentTimeMillis() - 3 * 3600_000 }.sortedBy { it.optLong("at") }
        if (upcoming.isNotEmpty()) {
            SectionTitle(t("book.mine"))
            upcoming.forEach { b ->
                GlassCard(Modifier.padding(bottom = 8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(full.format(Date(b.optLong("at"))), color = C.text, fontWeight = FontWeight.ExtraBold)
                            Text("${b.optInt("guests")} ${t("book.people")} · ${I18n.t(l, b.optString("zone"))} · ${I18n.t(l, b.optString("occasion"))}", color = C.muted, fontSize = 13.sp)
                        }
                        IconButton(onClick = {
                            val keep = JSONArray(); for (i in 0 until mine.length()) mine.optJSONObject(i)?.let { if (it.optInt("id") != b.optInt("id") || it.optLong("at") != b.optLong("at")) keep.put(it) }
                            Prefs.bookings = keep; mine = keep; RemindReceiver.cancel(ctx, "b" + b.optInt("id"))
                        }) { Icon(Icons.Default.DeleteOutline, null, tint = C.muted) }
                    }
                }
            }
        }
    }
    dialog?.let { (title, text) ->
        AlertDialog(onDismissRequest = { dialog = null }, containerColor = C.card, title = { Text(title, color = C.text) }, text = { Text(text, color = C.text.copy(alpha = .85f)) },
            confirmButton = { TextButton({ dialog = null }) { Text(t("ok"), color = C.gold) } },
            dismissButton = if (dialogOk) null else ({ TextButton({ dialog = null; call() }) { Text(t("callNow"), color = C.gold) } }))
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun FlowChips(items: List<String>, selected: Int, onPick: (Int) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        items.forEachIndexed { i, s ->
            Box(Modifier.clip(RoundedCornerShape(50)).background(if (i == selected) C.gold else Color(0x14FFFFFF)).border(1.dp, if (i == selected) C.gold else C.line, RoundedCornerShape(50))
                .clickableNoRipple { onPick(i) }.padding(horizontal = 16.dp, vertical = 10.dp)) {
                Text(s, color = if (i == selected) C.ink else C.text, fontWeight = FontWeight.Bold, fontSize = 14.sp)
            }
        }
    }
}

@Composable
fun Modifier.clickableNoRipple(onClick: () -> Unit): Modifier =
    this.then(Modifier.clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null, onClick = onClick))
