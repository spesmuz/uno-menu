package uz.uno.airways.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.data.*

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CartSheet(dishes: List<Dish>, settings: Settings, st: MenuState, canCall: Boolean, table: String, onClose: () -> Unit) {
    val l = LocalLang.current
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val lines = st.lines(dishes)
    val sub = lines.sumOf { it.dish.price * it.qty }
    val service = Math.round(sub * settings.service / 100.0)
    var confirmClear by remember { mutableStateOf(false) }
    var dlv by remember { mutableStateOf(false) }
    val canDeliver = settings.deliveryOn && table.isBlank() && !Prefs.kiosk
    ModalBottomSheet(onDismissRequest = onClose, sheetState = sheet, containerColor = C.bg2, contentColor = C.text) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp).padding(bottom = 28.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(t("cartTitle"), fontSize = 24.sp, fontWeight = FontWeight.Black, color = C.text, modifier = Modifier.weight(1f))
                if (table.isNotBlank()) Text(t("tableL") + ": " + table, color = C.gold, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.height(12.dp))
            if (lines.isEmpty()) {
                Text(t("cartEmpty"), color = C.muted, fontSize = 16.sp, modifier = Modifier.padding(vertical = 30.dp).fillMaxWidth())
            }
            lines.forEach { ln ->
                Row(Modifier.fillMaxWidth().padding(vertical = 6.dp).clip(RoundedCornerShape(18.dp)).background(C.card).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    AsyncImage(Repo.media(ln.dish.imgId), null, Modifier.size(58.dp).clip(RoundedCornerShape(12.dp)), contentScale = ContentScale.Crop)
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(ln.dish.name(l), color = C.text, fontWeight = FontWeight.Bold, maxLines = 2)
                        Text(Repo.money(ln.dish.price * ln.qty, t("cur")), color = C.gold, fontWeight = FontWeight.ExtraBold, fontSize = 14.sp)
                    }
                    Stepper(ln.qty, onMinus = { st.add(ln.dish, -1) }, onPlus = { st.add(ln.dish, 1) })
                }
            }
            if (lines.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                GlassCard {
                    SumRow(t("subtotal"), Repo.money(sub, t("cur")))
                    if (!dlv && settings.service > 0) SumRow(t("service") + " ${settings.service}%", Repo.money(service, t("cur")))
                    if (dlv && settings.deliveryFee > 0) SumRow(t("dlvFee"), Repo.money(settings.deliveryFee, t("cur")))
                    HorizontalDivider(color = C.line, modifier = Modifier.padding(vertical = 8.dp))
                    SumRow(t("total"), Repo.money(if (dlv) sub + settings.deliveryFee else sub + service, t("cur")), big = true)
                }
                Spacer(Modifier.height(12.dp))
                if (canCall && !dlv) {
                    val c = st.calls["bill"]
                    GoldButton(when { c == null -> "🧾 " + t("askBill"); c.accepted != null -> "✅ " + t("waiterComing"); else -> "⏳ " + t("billSent") }, Modifier.fillMaxWidth()) {
                        st.send("bill", table, dishes, settings.service) { st.toast = I18n.t(l, it) }
                    }
                } else if (!dlv && table.isBlank()) {
                    Text(t("askWaiter"), color = C.muted, fontSize = 14.sp, modifier = Modifier.padding(vertical = 6.dp))
                }
                if (canDeliver && !dlv) {
                    Spacer(Modifier.height(8.dp)); GoldButton("🛵 " + t("dlvBtn"), Modifier.fillMaxWidth()) { dlv = true }
                }
                if (dlv) DeliveryForm(lines, settings, sub, onDone = { st.clear(); dlv = false; st.toast = I18n.t(l, "dlvOkT"); onClose() }, onBack = { dlv = false })
                Spacer(Modifier.height(10.dp))
                if (!confirmClear) GhostButton(t("clearAll"), Modifier.fillMaxWidth(), color = C.red) { confirmClear = true }
                else Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    GhostButton(t("no"), Modifier.weight(1f)) { confirmClear = false }
                    GoldButton(t("yes") + " · " + t("clearAll"), Modifier.weight(1f)) { st.clear(); confirmClear = false }
                }
            }
        }
    }
}

@Composable
private fun SumRow(k: String, v: String, big: Boolean = false) {
    Row(Modifier.fillMaxWidth().padding(vertical = 3.dp)) {
        Text(k, color = if (big) C.text else C.muted, fontWeight = if (big) FontWeight.ExtraBold else FontWeight.Medium, fontSize = if (big) 18.sp else 15.sp, modifier = Modifier.weight(1f))
        Text(v, color = if (big) C.gold else C.text, fontWeight = FontWeight.ExtraBold, fontSize = if (big) 20.sp else 15.sp)
    }
}

@Composable
private fun DeliveryForm(lines: List<CartLine>, settings: Settings, sub: Long, onDone: () -> Unit, onBack: () -> Unit) {
    val l = LocalLang.current
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf(Prefs.name) }
    var phone by remember { mutableStateOf(Prefs.phone) }
    var addr by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var pay by remember { mutableStateOf("cash") }
    var busy by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf("") }
    Spacer(Modifier.height(10.dp))
    GlassCard {
        Text(t("dlvTitle"), color = C.gold, fontWeight = FontWeight.ExtraBold, fontSize = 18.sp)
        if (settings.deliveryMin > 0 && sub < settings.deliveryMin)
            Text(I18n.t(l, "dlvMin").replace("%s", Repo.money(settings.deliveryMin, I18n.t(l, "cur"))), color = C.red, fontSize = 14.sp, modifier = Modifier.padding(top = 6.dp))
        Spacer(Modifier.height(8.dp))
        Field(name, { name = it }, t("dlvName")); Spacer(Modifier.height(8.dp))
        Field(phone, { phone = it }, t("dlvPhone"), phone = true); Spacer(Modifier.height(8.dp))
        Field(addr, { addr = it }, t("dlvAddr"), lines = 2); Spacer(Modifier.height(8.dp))
        Field(note, { note = it }, t("dlvNote")); Spacer(Modifier.height(10.dp))
        Text(t("dlvPay"), color = C.muted, fontSize = 13.sp, fontWeight = FontWeight.Bold)
        Row(Modifier.padding(top = 6.dp).clip(RoundedCornerShape(50)).border(1.dp, C.line, RoundedCornerShape(50)).padding(4.dp)) {
            UChip(t("dlvCash"), pay == "cash") { pay = "cash" }; UChip(t("dlvCard"), pay == "card") { pay = "card" }
        }
        if (err.isNotBlank()) Text(err, color = C.red, modifier = Modifier.padding(top = 8.dp))
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            GhostButton(t("back"), Modifier.weight(1f)) { onBack() }
            GoldButton(if (busy) t("dlvSending") else t("dlvSend"), Modifier.weight(1.4f), enabled = !busy && sub >= settings.deliveryMin) {
                val digits = phone.filter { it.isDigit() }
                err = when { name.trim().length < 2 -> I18n.t(l, "dlvErrName"); digits.length < 9 -> I18n.t(l, "dlvErrPhone"); addr.trim().length < 5 -> I18n.t(l, "dlvErrAddr"); else -> "" }
                if (err.isNotBlank()) return@GoldButton
                busy = true
                if (Prefs.name.isBlank()) Prefs.name = name.trim()
                if (Prefs.phone.filter { it.isDigit() }.length < 9) Prefs.phone = phone.trim()
                scope.launch {
                    val items = JSONArray().apply { lines.forEach { put(JSONObject().put("id", it.dish.id).put("qty", it.qty)) } }
                    val r = Net.rpc("uno_order_create", JSONObject().put("p_name", name.trim()).put("p_phone", phone.trim()).put("p_address", addr.trim())
                        .put("p_items", items).put("p_lat", JSONObject.NULL).put("p_lng", JSONObject.NULL).put("p_note", note).put("p_pay", pay)
                        .put("p_lang", l).put("p_source", "android"))
                    busy = false
                    if (r.ok) onDone()
                    else {
                        val m = r.message
                        err = I18n.t(l, when { m.contains("delivery_off") -> "dlvOff"; m.contains("too_many") -> "rvMany"; m.contains("min_sum") -> "dlvMin"; else -> "sendFail" })
                            .replace("%s", Repo.money(settings.deliveryMin, I18n.t(l, "cur")))
                    }
                }
            }
        }
    }
}
