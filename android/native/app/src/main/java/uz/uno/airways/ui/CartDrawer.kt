package uz.uno.airways.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Looper
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.data.*

/** the order drawer from the right (renderCart): items, totals, bill / delivery */
@Composable
fun CartDrawer(dishes: List<Dish>, settings: Settings, st: MenuState, table: String, canCall: Boolean, kiosk: Boolean, insB: androidx.compose.ui.unit.Dp, onClose: () -> Unit) {
    val g = LocalGeo.current
    val l = LocalLang.current
    val lines = st.lines(dishes)
    val sub = lines.sumOf { it.dish.price * it.qty }
    val pct = settings.service
    val svc = Math.round(sub * pct / 100.0)
    val dlvAvail = settings.deliveryOn && table.isBlank() && !kiosk
    var dlvForm by remember { mutableStateOf(false) }
    var done by remember { mutableStateOf<JSONObject?>(null) }
    val w = when { g.phone -> 400; g.portrait -> 460; else -> 420 }
    Box(Modifier.fillMaxSize().zIndex(500f).background(Color(0x8C000000))
        .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onClose)) {
        Column(Modifier.align(Alignment.CenterEnd).fillMaxHeight().widthIn(max = w.u()).fillMaxWidth().background(C.panel)
            .drawBehind { drawLine(C.line, Offset(0f, 0f), Offset(0f, size.height), 1.dp.toPx()) }
            .pointerInput(Unit) { detectTapGestures { } }
            .padding(start = (if (g.phone) 18 else 28).u(), end = (if (g.phone) 18 else 28).u(), top = (if (g.phone) 20 else 28).u(), bottom = (if (g.phone) 18 else 24).u() + insB),
            verticalArrangement = Arrangement.spacedBy((if (g.phone) 12 else 18).u())) {
            when {
                done != null -> DoneView(done!!) { done = null; onClose() }
                dlvForm && lines.isNotEmpty() && dlvAvail -> DeliveryForm(lines, settings, sub, onBack = { dlvForm = false }, onClose = onClose) { res -> st.clear(); dlvForm = false; done = res }
                else -> {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(t("order").uppercase(), Modifier.weight(1f), color = C.text, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = 22.fu())
                        IconBtn(Ic.x, 44, onClick = onClose)
                    }
                    if (lines.isNotEmpty()) Box(Modifier.fillMaxWidth().offset(y = (-6).u()), contentAlignment = Alignment.CenterEnd) {
                        Row(Modifier.height(38.u()).clip(RoundedCornerShape(19.u())).border(1.dp, Color(0x59FF7878), RoundedCornerShape(19.u())).clickable { st.clear() }
                            .padding(horizontal = 14.u()), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Ic.trash, null, tint = C.red, modifier = Modifier.size(15.u())); Spacer(Modifier.width(7.u()))
                            Text(t("clearAll"), color = C.red, fontWeight = FontWeight.Bold, fontSize = 13.fu(), fontFamily = Manr)
                        }
                    }
                    if (lines.isEmpty()) Text(t("cartEmpty"), Modifier.fillMaxWidth().padding(vertical = 40.u()), color = C.muted, textAlign = TextAlign.Center, fontSize = 15.fu(), fontFamily = Manr)
                    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
                        lines.forEach { ln ->
                            Row(Modifier.fillMaxWidth().drawBehind { drawLine(Color(0x14FFFFFF), Offset(0f, size.height), Offset(size.width, size.height), 1.dp.toPx()) }
                                .padding(vertical = 14.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.u())) {
                                Box(Modifier.size(44.u()).clip(CircleShape).background(C.cardTop)) { if (ln.dish.imgId.isNotBlank()) AsyncImage(Repo.media(ln.dish.imgId), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop) }
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.u())) {
                                    Text(ln.dish.name(l), color = C.text, fontWeight = FontWeight.Bold, fontSize = 14.fu(), fontFamily = Manr)
                                    Text(fmtL(ln.dish.price * ln.qty, l) + if (ln.dish.kcal > 0) " · " + num(ln.dish.kcal.toLong() * ln.qty) + " " + t("kcal") else "", color = C.muted, fontSize = 12.fu(), fontFamily = Manr)
                                }
                                Stepper(ln.qty, 30, onMinus = { st.change(ln.dish, -1) }, onPlus = { st.change(ln.dish, 1) })
                            }
                        }
                    }
                    if (lines.isNotEmpty()) {
                        val kc = lines.sumOf { (it.dish.kcal * it.qty).toLong() }
                        val miss = lines.any { it.dish.kcal <= 0 }
                        if (kc > 0) Row(verticalAlignment = Alignment.Bottom) {
                            Icon(Ic.flame, null, tint = C.muted, modifier = Modifier.size(13.u()).align(Alignment.CenterVertically)); Spacer(Modifier.width(6.u()))
                            Text(t("totalKcal") + if (miss) " (" + t("partKcal") + ")" else "", Modifier.weight(1f), color = C.muted, fontSize = 14.fu(), fontFamily = Manr)
                            Text(num(kc) + " " + t("kcal"), color = C.text, fontWeight = FontWeight.Bold, fontSize = 18.fu(), fontFamily = Manr)
                        }
                        if (pct > 0) { SumRow(t("subtotal"), fmtL(sub, l)); SumRow(t("service") + " $pct%", fmtL(svc, l)) }
                        Row(verticalAlignment = Alignment.Bottom) {
                            Text(t("total"), Modifier.weight(1f), color = C.muted, fontSize = 15.fu(), fontFamily = Manr)
                            Text(fmtL(sub + svc, l), color = C.gold, fontWeight = FontWeight.Bold, fontSize = 26.fu(), fontFamily = Manr)
                        }
                    }
                    when {
                        lines.isNotEmpty() && dlvAvail -> GoldBtn(Ic.scooter, t("dlvBtn")) { dlvForm = true }
                        canCall -> { val pend = st.calls["bill"] != null; GoldBtn(Ic.receipt, t(if (pend) "billSent" else "askBill"), enabled = !pend) { st.send("bill", table, dishes, settings.service, l) } }
                        lines.isNotEmpty() -> Row(Modifier.fillMaxWidth().heightIn(min = 56.u()).clip(RoundedCornerShape(16.u())).background(C.gold.copy(alpha = .08f))
                            .border(1.dp, C.gold.copy(alpha = .35f), RoundedCornerShape(16.u())).padding(horizontal = 16.u(), vertical = 12.u()),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                            Icon(Ic.check, null, tint = C.gold, modifier = Modifier.size(20.u())); Spacer(Modifier.width(10.u()))
                            Text(t("askWaiter"), color = C.gold, fontWeight = FontWeight.SemiBold, fontSize = 15.fu(), textAlign = TextAlign.Center, fontFamily = Manr)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SumRow(k: String, v: String) {
    Row(verticalAlignment = Alignment.Bottom) {
        Text(k, Modifier.weight(1f), color = C.muted, fontSize = 14.fu(), fontFamily = Manr)
        Text(v, color = C.text, fontWeight = FontWeight.SemiBold, fontSize = 14.fu(), fontFamily = Manr)
    }
}

@Composable
fun GoldBtn(icon: ImageVector?, text: String, enabled: Boolean = true, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().height(56.u()).clip(RoundedCornerShape(28.u())).background(C.gold.copy(alpha = if (enabled) 1f else .5f)).clickable(enabled = enabled, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
        if (icon != null) { Icon(icon, null, tint = C.dark, modifier = Modifier.size(20.u())); Spacer(Modifier.width(10.u())) }
        Text(text, color = C.dark, fontWeight = FontWeight.ExtraBold, fontSize = 16.fu(), fontFamily = Manr)
    }
}

@Composable
private fun ColumnScope.DoneView(o: JSONObject, onOk: () -> Unit) {
    val l = LocalLang.current
    Column(Modifier.weight(1f).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.u(), Alignment.CenterVertically)) {
        Box(Modifier.size(84.u()).clip(CircleShape).border(2.dp, C.gold, CircleShape), contentAlignment = Alignment.Center) { Icon(Ic.check, null, tint = C.gold, modifier = Modifier.size(18.u())) }
        val id = o.optLong("id")
        Text(t("dlvOkT") + if (id > 0) " #$id" else "", color = C.text, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = 22.fu())
        Text(t("dlvOk"), Modifier.widthIn(max = 300.u()), color = C.muted, textAlign = TextAlign.Center, fontSize = 15.fu(), lineHeight = 22.fu(), fontFamily = Manr)
        val tot = o.optDouble("total", 0.0).toLong()
        if (tot > 0) Text(fmtL(tot, l), color = C.gold, fontWeight = FontWeight.Bold, fontSize = 22.fu(), fontFamily = Manr)
        Box(Modifier.widthIn(min = 220.u())) { GoldBtn(null, t("ok"), onClick = onOk) }
    }
}

@Composable
private fun ColumnScope.DeliveryForm(lines: List<CartLine>, settings: Settings, sub: Long, onBack: () -> Unit, onClose: () -> Unit, onDone: (JSONObject) -> Unit) {
    val l = LocalLang.current
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val full = Prefs.name.trim().length >= 2 && Prefs.phone.count { it.isDigit() } >= 9
    var editMe by remember { mutableStateOf(!full) }
    var name by remember { mutableStateOf(Prefs.name) }
    var phone by remember { mutableStateOf(Prefs.phone.ifBlank { "+998 " }) }
    var addr by remember { mutableStateOf(Prefs.dlvAddr) }
    var note by remember { mutableStateOf("") }
    var pay by remember { mutableStateOf("cash") }
    var lat by remember { mutableStateOf<Double?>(null) }
    var lng by remember { mutableStateOf<Double?>(null) }
    var locMsg by remember { mutableStateOf("") }
    var locWait by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf("") }
    val fee = settings.deliveryFee
    val low = sub < settings.deliveryMin
    fun locate() {
        locWait = true; locMsg = ""
        oneFix(ctx) { loc -> locWait = false; if (loc != null) { lat = Math.round(loc.latitude * 1e6) / 1e6; lng = Math.round(loc.longitude * 1e6) / 1e6 } else locMsg = tr(l, "dlvLocNo") }
    }
    val perm = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { r ->
        if (r.values.any { it }) locate() else { locWait = false; locMsg = tr(l, "dlvLocDenied") }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.u())) {
        IconBtn(Ic.back, 44, onClick = onBack)
        Text(t("dlvTitle").uppercase(), Modifier.weight(1f), color = C.text, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = 20.fu())
        IconBtn(Ic.x, 44, onClick = onClose)
    }
    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(bottom = 6.u()), verticalArrangement = Arrangement.spacedBy(10.u())) {
        val dn = settings.delivery.optString("note")
        if (dn.isNotBlank()) Text(dn, color = C.muted, fontSize = 13.fu(), lineHeight = 19.fu(), fontFamily = Manr)
        if (!editMe) {
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.u())).background(Color(0x0AFFFFFF)).border(1.dp, C.line, RoundedCornerShape(14.u())).padding(horizontal = 14.u(), vertical = 12.u()),
                verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(name, color = C.text, fontWeight = FontWeight.Bold, fontSize = 16.fu(), fontFamily = Manr)
                    Text(phone, color = C.muted, fontSize = 13.fu(), fontFamily = Manr)
                }
                Text(t("dlvChange"), Modifier.clickable { editMe = true }, color = C.gold, fontWeight = FontWeight.ExtraBold, fontSize = 13.fu(), fontFamily = Manr)
            }
        } else {
            DlvField(t("dlvName"), name, { name = it.take(60) })
            DlvField(t("dlvPhone"), phone, { phone = it.take(20) }, phone = true)
        }
        DlvField(t("dlvAddr"), addr, { addr = it.take(300) }, ph = t("dlvAddrPh"), lines = 2)
        val on = lat != null
        Row(Modifier.fillMaxWidth().height(44.u()).clip(RoundedCornerShape(14.u())).drawBehind {
            drawRoundRect(if (on) C.gold else C.line, style = Stroke(1.5.dp.toPx(), pathEffect = if (on) null else PathEffect.dashPathEffect(floatArrayOf(10f, 8f))),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(14.dp.toPx()))
        }.clickable {
            if (androidx.core.content.ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
                androidx.core.content.ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) locate()
            else { locWait = true; perm.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)) }
        }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            Icon(Ic.pin, null, tint = if (on) C.gold else C.text, modifier = Modifier.size(18.u())); Spacer(Modifier.width(8.u()))
            Text(t(if (locWait) "dlvLocWait" else if (on) "dlvLocOk" else "dlvLoc"), color = if (on) C.gold else C.text, fontWeight = FontWeight.Bold, fontSize = 14.fu(), fontFamily = Manr)
        }
        if (locMsg.isNotBlank()) Text(locMsg, color = Color(0xFFFF9A9A), fontSize = 13.fu(), fontFamily = Manr)
        DlvField(t("dlvNote"), note, { note = it.take(200) }, ph = t("dlvNotePh"))
        Column(verticalArrangement = Arrangement.spacedBy(6.u())) {
            DlvLabel(t("dlvPay"))
            Row(horizontalArrangement = Arrangement.spacedBy(8.u())) {
                listOf("cash" to "dlvCash", "card" to "dlvCard").forEach { (v, k) ->
                    val sel = pay == v
                    Box(Modifier.weight(1f).height(44.u()).clip(RoundedCornerShape(14.u())).background(if (sel) C.gold.copy(alpha = .14f) else Color(0x0AFFFFFF))
                        .border(1.dp, if (sel) C.gold else C.line, RoundedCornerShape(14.u())).clickable { pay = v }, contentAlignment = Alignment.Center) {
                        Text(t(k), color = if (sel) C.gold else C.text, fontWeight = FontWeight.Bold, fontSize = 14.fu(), fontFamily = Manr)
                    }
                }
            }
        }
    }
    SumRow(t("subtotal"), fmtL(sub, l))
    SumRow(t("dlvFee"), if (fee > 0) fmtL(fee, l) else t("dlvFree"))
    Row(verticalAlignment = Alignment.Bottom) {
        Text(t("total"), Modifier.weight(1f), color = C.muted, fontSize = 15.fu(), fontFamily = Manr)
        Text(fmtL(sub + fee, l), color = C.gold, fontWeight = FontWeight.Bold, fontSize = 24.fu(), fontFamily = Manr)
    }
    if (low) Text(t("dlvMin").replace("%s", fmtL(settings.deliveryMin, l)), color = Color(0xFFFF9A9A), fontSize = 13.fu(), fontFamily = Manr)
    if (err.isNotBlank()) Text(err, color = Color(0xFFFF9A9A), fontSize = 13.fu(), fontFamily = Manr)
    GoldBtn(null, t(if (busy) "dlvSending" else "dlvSend"), enabled = !low && !busy) {
        val digits = phone.count { it.isDigit() }
        err = when { name.trim().length < 2 -> tr(l, "dlvErrName"); digits < 9 -> tr(l, "dlvErrPhone"); addr.trim().length < 5 && lat == null -> tr(l, "dlvErrAddr"); else -> "" }
        if (err.isNotBlank()) return@GoldBtn
        busy = true; Prefs.dlvAddr = addr.trim()
        scope.launch {
            val items = JSONArray().apply { lines.forEach { put(JSONObject().put("id", it.dish.id).put("qty", it.qty)) } }
            val r = Net.rpc("uno_order_create", JSONObject().put("p_name", name.trim()).put("p_phone", phone.trim()).put("p_address", addr.trim()).put("p_items", items)
                .put("p_lat", lat ?: JSONObject.NULL).put("p_lng", lng ?: JSONObject.NULL).put("p_note", note).put("p_pay", pay).put("p_lang", l).put("p_source", "android"))
            busy = false
            if (r.ok) { Sfx.play("select"); onDone(r.obj() ?: JSONObject()) }
            else {
                val m = r.message
                err = when {
                    m.contains("delivery_off") -> tr(l, "dlvOff")
                    m.contains("min_sum") -> tr(l, "dlvMin").replace("%s", fmtL(settings.deliveryMin, l))
                    m.contains("too_many") -> tr(l, "rvMany")
                    m.contains("PGRST202") || m.contains("does not exist") -> tr(l, "dlvSetup")
                    else -> tr(l, "sendFail")
                }
            }
        }
    }
}

@Composable private fun DlvLabel(text: String) = Text(text.uppercase(), color = C.muted, fontWeight = FontWeight.Bold, fontSize = 12.fu(), letterSpacing = .06.em, fontFamily = Manr)

@Composable
private fun DlvField(label: String, v: String, onV: (String) -> Unit, ph: String = "", lines: Int = 1, phone: Boolean = false) {
    Column(verticalArrangement = Arrangement.spacedBy(6.u())) {
        DlvLabel(label)
        Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.u())).background(Color(0x0DFFFFFF)).border(1.dp, C.line, RoundedCornerShape(14.u())).padding(horizontal = 14.u(), vertical = 12.u())) {
            if (v.isEmpty() && ph.isNotEmpty()) Text(ph, color = C.muted, fontSize = 16.fu(), fontFamily = Manr)
            BasicTextField(v, onV, singleLine = lines == 1, minLines = lines, textStyle = TextStyle(color = C.text, fontSize = 16.fu(), fontWeight = FontWeight.Medium, fontFamily = Manr),
                keyboardOptions = if (phone) KeyboardOptions(keyboardType = KeyboardType.Phone) else KeyboardOptions.Default, cursorBrush = SolidColor(C.gold), modifier = Modifier.fillMaxWidth())
        }
    }
}

/** one GPS / network fix (25 s limit), like the web's getCurrentPosition */
@SuppressLint("MissingPermission")
fun oneFix(ctx: Context, done: (Location?) -> Unit) {
    val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    var finished = false
    val handler = android.os.Handler(Looper.getMainLooper())
    val listeners = ArrayList<LocationListener>()
    fun finish(loc: Location?) { if (finished) return; finished = true; listeners.forEach { try { lm.removeUpdates(it) } catch (_: Exception) {} }; done(loc) }
    try {
        val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER).filter { try { lm.isProviderEnabled(it) } catch (_: Exception) { false } }
        val last = providers.mapNotNull { try { lm.getLastKnownLocation(it) } catch (_: Exception) { null } }.maxByOrNull { it.time }
        if (last != null && System.currentTimeMillis() - last.time < 60_000) { finish(last); return }
        if (providers.isEmpty()) { finish(last); return }
        providers.forEach { p ->
            val ls = LocationListener { loc -> finish(loc) }
            listeners += ls
            lm.requestLocationUpdates(p, 0L, 0f, ls, Looper.getMainLooper())
        }
        handler.postDelayed({ finish(last) }, 25_000)
    } catch (_: Exception) { finish(null) }
}
