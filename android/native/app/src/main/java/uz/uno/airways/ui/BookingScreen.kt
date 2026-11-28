package uz.uno.airways.ui

import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.RemindReceiver
import uz.uno.airways.data.*
import java.text.SimpleDateFormat
import java.util.*

const val PHONE = "+998918816979"
const val PHONE_PRETTY = "+998 91 881 69 79"
val ZONES = listOf("z.any", "z.family", "z.comfort", "z.business", "z.terrace", "z.vip", "z.conf")
val OCCASIONS = listOf("o.visit", "o.bday", "o.wedding", "o.conf", "o.meeting")
private val BQ_T = listOf("bq.t.wed", "bq.t.bday", "bq.t.corp", "bq.t.conf", "bq.t.other")
const val SOURCE = "Android ilovasi"

fun locale(l: String): Locale = when (l) { "ru" -> Locale("ru"); "en" -> Locale.ENGLISH; else -> Locale("uz") }

/** next round half hour, at least an hour from now (defDate) */
private fun defDate(): Long {
    val c = Calendar.getInstance(); c.add(Calendar.HOUR_OF_DAY, 1)
    val m = c.get(Calendar.MINUTE)
    if (m in 1..30) c.set(Calendar.MINUTE, 30) else if (m > 30) { c.add(Calendar.HOUR_OF_DAY, 1); c.set(Calendar.MINUTE, 0) }
    c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0); return c.timeInMillis
}

/** Bron tab: table booking or a wedding / banquet request (renderBook / banqHTML) */
@Composable
fun BookingScreen(dishes: List<Dish>) {
    val l = LocalLang.current
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var mode by remember { mutableIntStateOf(AppNav.bookMode) }
    LaunchedEffect(AppNav.bookMode) { mode = AppNav.bookMode }
    var name by remember { mutableStateOf(Prefs.name) }
    var phone by remember { mutableStateOf(Prefs.phone.ifBlank { "+998 " }) }
    var at by remember { mutableLongStateOf(AppNav.bookPreAt ?: defDate()) }
    var guests by remember { mutableIntStateOf(2) }
    var zone by remember { mutableIntStateOf(0) }
    var occ by remember { mutableIntStateOf(AppNav.bookPreOcc ?: 0) }
    LaunchedEffect(AppNav.bookPreAt, AppNav.bookPreOcc) {
        AppNav.bookPreAt?.let { at = it }; AppNav.bookPreOcc?.let { occ = it }; AppNav.bookPreAt = null; AppNav.bookPreOcc = null
    }
    var note by remember { mutableStateOf("") }
    var rem by remember { mutableStateOf(Prefs.remind) }
    var pre by remember { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var mine by remember { mutableStateOf(Prefs.bookings) }
    // banquet
    val tomorrow = remember { Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, 1) }.timeInMillis }
    var bqDate by remember { mutableLongStateOf(tomorrow) }
    var bqGuests by remember { mutableStateOf("50") }
    var bqType by remember { mutableIntStateOf(0) }
    var bqHall by remember { mutableIntStateOf(0) }
    var bqNote by remember { mutableStateOf("") }
    LaunchedEffect(mode) { if (mode == 1 && !Extra.loaded) Extra.load() }

    val dt = remember(l) { SimpleDateFormat("dd.MM.yyyy, HH:mm", locale(l)) }
    val dOnly = remember(l) { SimpleDateFormat("dd.MM.yyyy", locale(l)) }
    val hm = remember { SimpleDateFormat("HH:mm", Locale.US) }
    val lines = Cart.items.mapNotNull { (id, q) -> dishes.find { it.id == id }?.let { CartLine(it, q) } }.filter { it.qty > 0 }

    fun pickDateTime() {
        val c = Calendar.getInstance().apply { timeInMillis = at }
        DatePickerDialog(ctx, { _, y, m, d ->
            TimePickerDialog(ctx, { _, h, mi -> c.set(y, m, d, h, mi, 0); c.set(Calendar.MILLISECOND, 0); at = c.timeInMillis }, c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE), true).show()
        }, c.get(Calendar.YEAR), c.get(Calendar.MONTH), c.get(Calendar.DAY_OF_MONTH)).apply { datePicker.minDate = System.currentTimeMillis() - 1000 }.show()
    }
    fun call() { try { ctx.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$PHONE")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {} }
    fun errKey(m: String) = when { m.contains("bad_phone") -> "book.err.phone"; m.contains("bad_name") -> "book.err.name"; m.contains("bad_time") -> "book.err.time"; m.contains("too_many") -> "book.err.many"; else -> "book.err" }

    fun sendTable() {
        val nm = name.trim(); val ph = phone.trim()
        val err = when { nm.length < 2 -> "book.err.name"; ph.count { it.isDigit() } < 9 -> "book.err.phone"; at <= System.currentTimeMillis() -> "book.err.time"; else -> null }
        if (err != null) { msg = false to tr(l, err); return }
        busy = true; msg = null
        Prefs.name = nm; Prefs.phone = ph; Prefs.remind = rem
        var n2 = note.trim()
        val usePre = pre && lines.isNotEmpty()
        if (usePre) n2 = (n2 + "\n🍽 Oldindan buyurtma: " + lines.joinToString(", ") { it.dish.name("uz") + " ×" + it.qty } + " — jami " + num(lines.sumOf { it.dish.price * it.qty }) + " so'm").trim()
        val iso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(at))
        val body = JSONObject().put("p_name", nm).put("p_phone", ph).put("p_at", iso).put("p_guests", guests)
            .put("p_zone", if (zone == 0) JSONObject.NULL else tr("uz", ZONES[zone])).put("p_occasion", tr("uz", OCCASIONS[occ])).put("p_note", n2.take(1400)).put("p_source", SOURCE)
        val when0 = at; val g0 = guests; val z0 = ZONES[zone]; val o0 = OCCASIONS[occ]
        scope.launch {
            val r = Net.rpc("uno_booking_create", body)
            busy = false
            if (!r.ok) { msg = false to tr(l, errKey(r.message)); return@launch }
            val id = r.obj()?.optLong("id")?.takeIf { it > 0 } ?: System.currentTimeMillis()
            if (rem) {
                if (Build.VERSION.SDK_INT >= 33) (ctx as? android.app.Activity)?.requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 21)
                val fire = when0 - 2 * 3600_000
                if (fire > System.currentTimeMillis() + 60_000) RemindReceiver.schedule(ctx, "b$id", fire, tr(l, "remind.title"), tr(l, "remind.body").replace("%@", hm.format(Date(when0))))
            }
            // ask how the visit went: the next day at 12:00 (at least 3 h after the booking)
            if (Repo.settings.value.grow.optBoolean("rateOn", true)) {
                val rd = Calendar.getInstance().apply { timeInMillis = when0; add(Calendar.DAY_OF_YEAR, 1); set(Calendar.HOUR_OF_DAY, 12); set(Calendar.MINUTE, 0) }.timeInMillis
                val at2 = maxOf(rd, when0 + 3 * 3600_000)
                if (at2 > System.currentTimeMillis() + 60_000) RemindReceiver.schedule(ctx, "r$id", at2, tr(l, "rt.push.t"), tr(l, "rt.push.b"))
            }
            if (usePre) Cart.clear()
            val list = Prefs.bookings.apply { put(JSONObject().put("id", id).put("at", when0).put("guests", g0).put("zone", z0).put("occasion", o0)) }
            val keep = JSONArray(); val from = maxOf(0, list.length() - 30); for (i in from until list.length()) keep.put(list.get(i))
            Prefs.bookings = keep; mine = keep
            note = ""
            msg = true to (tr(l, "book.ok.t") + " " + tr(l, "book.ok"))
        }
    }

    fun sendBanq() {
        val nm = name.trim(); val ph = phone.trim(); val gN = bqGuests.toIntOrNull() ?: 0
        val atB = Calendar.getInstance().apply { timeInMillis = bqDate; set(Calendar.HOUR_OF_DAY, 18); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0) }.timeInMillis
        var err = when { nm.length < 2 -> "book.err.name"; ph.count { it.isDigit() } < 9 -> "book.err.phone"; atB <= System.currentTimeMillis() -> "book.err.time"; else -> null }
        if (err == null && (gN < 1 || gN > 350)) err = "book.err"
        if (err != null) { msg = false to tr(l, err); return }
        busy = true; msg = null; Prefs.name = nm; Prefs.phone = ph
        val hall = Extra.halls.getOrNull(bqHall - 1)
        val ds = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(bqDate))
        val iso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(atB))
        val body = JSONObject().put("p_name", nm).put("p_phone", ph).put("p_at", iso).put("p_guests", gN).put("p_zone", hall?.name("uz")?.take(40) ?: "Banket")
            .put("p_occasion", tr("uz", BQ_T[bqType])).put("p_note", ("💍 BANKET ARIZASI (sana: $ds)" + if (bqNote.isNotBlank()) ". " + bqNote.trim() else "").take(500)).put("p_source", SOURCE)
        scope.launch {
            val r = Net.rpc("uno_booking_create", body)
            busy = false
            msg = if (r.ok) true to tr(l, "bq.ok") else false to tr(l, errKey(r.message))
        }
    }

    WPage {
        WH1(t("book.title"))
        WSeg(listOf(t("seg.table"), "💍 " + t("seg.banq")), mode) { mode = it; AppNav.bookMode = it; msg = null }
        WH2(t("book.guest"))
        WCard { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            WField(t("book.name"), name, { name = it })
            WField(t("book.phone"), phone, { phone = it }, kb = KeyboardType.Phone)
        } }
        if (mode == 0) {
            WH2(t("book.when"))
            WCard { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { WLabel(t("book.date")); WPickBox(dt.format(Date(at)), icon = Ic.cal) { pickDateTime() } }
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    WLabel(t("book.guests"))
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        StepBtn("−") { guests = (guests - 1).coerceAtLeast(1) }
                        Box(Modifier.weight(1f).height(46.dp).clip(RoundedCornerShape(13.dp)).background(C.wField).border(1.dp, C.wLine, RoundedCornerShape(13.dp)), contentAlignment = Alignment.Center) {
                            Text("$guests", color = C.pGold, fontWeight = FontWeight.ExtraBold, fontSize = 20.wp(), fontFamily = Manr)
                        }
                        StepBtn("+") { guests = (guests + 1).coerceAtMost(350) }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    WSelect(t("book.zone"), ZONES.map { tr(l, it) }, zone, { zone = it }, Modifier.weight(1f))
                    WSelect(t("book.occasion"), OCCASIONS.map { tr(l, it) }, occ, { occ = it }, Modifier.weight(1f))
                }
                WField(t("book.note"), note, { note = it }, lines = 2)
                if (lines.isEmpty()) {
                    WBtn(t("pre.pick"), Modifier.padding(top = 4.dp), ghost = true, small = true) { AppNav.tab = 0 }
                    WHint(t("pre.hint"), Modifier.padding(top = 0.dp))
                } else {
                    Column(Modifier.padding(top = 4.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Color(0x14FFC94D)).border(1.dp, Color(0x47FFC94D), RoundedCornerShape(14.dp)).padding(12.dp)) {
                        Row(verticalAlignment = Alignment.Bottom) {
                            Text("🍽 " + t("pre.title"), Modifier.weight(1f), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.wp(), fontFamily = Manr)
                            Text(t("pre.n").replace("%@", lines.sumOf { it.qty }.toString()) + " · " + fmtL(lines.sumOf { it.dish.price * it.qty }, l), color = Color.White.copy(alpha = .7f), fontSize = 13.wp(), fontFamily = Manr)
                        }
                        Text(lines.joinToString(", ") { it.dish.name(l) + " × " + it.qty }, Modifier.padding(top = 6.dp), color = Color.White.copy(alpha = .88f), fontSize = 14.wp(), lineHeight = 20.wp(), fontFamily = Manr)
                        WToggle(t("pre.add"), pre) { pre = it }
                    }
                }
                WToggle("🔔 " + t("book.remind"), rem) { rem = it; Prefs.remind = it }
            } }
            msg?.let { WMsg(it.first, it.second) }
            WBtn(if (busy) "…" else "✓ " + t("book.send"), enabled = !busy) { sendTable() }
            WH2(t("book.call"))
            WBtn(PHONE_PRETTY, ghost = true, icon = Ic.phone) { call() }
            WHint(t("book.call24"))
            val up = (0 until mine.length()).mapNotNull { mine.optJSONObject(it) }.filter { it.optLong("at") > System.currentTimeMillis() - 3 * 3600_000 }.sortedBy { it.optLong("at") }
            if (up.isNotEmpty()) {
                WH2(t("book.mine"))
                WCard(pad = 0.dp) {
                    up.forEachIndexed { i, b ->
                        WRow(null, SimpleDateFormat("d MMM, HH:mm", locale(l)).format(Date(b.optLong("at"))),
                            "${b.optInt("guests")} ${t("book.people")} · ${tr(l, b.optString("zone"))} · ${tr(l, b.optString("occasion"))}", i == 0, trailing = {
                                Box(Modifier.size(34.dp).clip(CircleShape).background(Color(0x12FFFFFF)).clickable {
                                    val id = b.optLong("id"); RemindReceiver.cancel(ctx, "b$id"); RemindReceiver.cancel(ctx, "r$id")
                                    val keep = JSONArray(); for (k in 0 until mine.length()) mine.optJSONObject(k)?.let { if (it.optLong("id") != id) keep.put(it) }
                                    Prefs.bookings = keep; mine = keep
                                }, contentAlignment = Alignment.Center) { Text("×", color = Color.White.copy(alpha = .7f), fontSize = 18.wp()) }
                            })
                    }
                }
            }
        } else {
            WH2(t("bq.title"))
            WCard { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        WLabel(t("bq.date"))
                        WPickBox(dOnly.format(Date(bqDate)), icon = Ic.cal) {
                            val c = Calendar.getInstance().apply { timeInMillis = bqDate }
                            DatePickerDialog(ctx, { _, y, m, d -> c.set(y, m, d); bqDate = c.timeInMillis }, c.get(Calendar.YEAR), c.get(Calendar.MONTH), c.get(Calendar.DAY_OF_MONTH))
                                .apply { datePicker.minDate = tomorrow - 3600_000 }.show()
                        }
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) { WLabel(t("bq.guests")); WInput(bqGuests, { bqGuests = it.filter { c -> c.isDigit() }.take(3) }, kb = KeyboardType.Number) }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    WSelect(t("bq.type"), BQ_T.map { tr(l, it) }, bqType, { bqType = it }, Modifier.weight(1f))
                    WSelect(t("bq.hall"), listOf(t("bq.any")) + Extra.halls.map { it.name(l) + if (it.cap > 0) " · ${it.cap}" else "" }, bqHall, { bqHall = it }, Modifier.weight(1f))
                }
                WField(t("book.note"), bqNote, { bqNote = it }, lines = 3)
            } }
            WHint(t("bq.hint"), Modifier.offset(y = (-4).dp))
            msg?.let { WMsg(it.first, it.second) }
            WBtn(if (busy) "…" else "💍 " + t("bq.send"), enabled = !busy) { sendBanq() }
        }
    }
}

@Composable
private fun StepBtn(s: String, onClick: () -> Unit) {
    Box(Modifier.size(46.dp).clip(RoundedCornerShape(13.dp)).background(Color(0x12FFFFFF)).border(1.dp, C.wLine, RoundedCornerShape(13.dp)).clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        Text(s, color = C.pGold, fontWeight = FontWeight.ExtraBold, fontSize = 22.wp(), textAlign = TextAlign.Center)
    }
}
