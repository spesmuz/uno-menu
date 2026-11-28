package uz.uno.airways.ui

import android.app.DatePickerDialog
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import uz.uno.airways.data.*
import java.io.ByteArrayOutputStream
import java.text.SimpleDateFormat
import java.util.*
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

private fun ready(n: String, p: String) = n.trim().length >= 2 && p.count { it.isDigit() } >= 9
private fun pfKey(n: String, p: String) = n.trim() + "|" + p.filter { it.isDigit() }
private fun ph9(p: String) = p.filter { it.isDigit() }.takeLast(9)
private fun initials(n: String) = n.trim().split(Regex("\\s+")).take(2).mapNotNull { it.firstOrNull()?.toString() }.joinToString("").uppercase().ifBlank { "?" }

/** news shown on the Profil tab (and the dot on its tab button when there is something new) */
object NewsStore {
    var items by mutableStateOf<List<News>>(emptyList()); private set
    var loading by mutableStateOf(true); private set
    var failed by mutableStateOf(false); private set
    val key get() = items.firstOrNull()?.let { it.id + "|" + it.at } ?: ""
    val unseen get() = key.isNotEmpty() && Prefs.newsSeen != key
    suspend fun load(lang: String) {
        val r = Net.get(Net.docsUrl("path=like.news/*"))
        val a = r.arr()
        if (r.ok && a != null) {
            items = (0 until a.length()).mapNotNull { i ->
                val row = a.optJSONObject(i) ?: return@mapNotNull null
                val d = row.optJSONObject("data") ?: return@mapNotNull null
                if (d.optBoolean("hidden")) return@mapNotNull null
                val at = d.optString("at")
                val ms = try { SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.parse(at.take(19))?.time ?: 0L } catch (_: Exception) { 0L }
                News(row.optString("path"), d.loc("title", lang), d.loc("text", lang), d.optString("imgId"), ms)
            }.sortedByDescending { it.at }
            failed = false
        } else failed = items.isEmpty()
        loading = false
    }
}

/** Profil tab (renderProfile + growHTML + bgiftHTML) */
@Composable
fun ProfileScreen() {
    val l = LocalLang.current
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings by Repo.settings.collectAsState()
    val grow = settings.grow
    var name by remember { mutableStateOf(Prefs.name) }
    var phone by remember { mutableStateOf(Prefs.phone.ifBlank { "+998 " }) }
    var saved by remember { mutableStateOf(Prefs.savedKey.ifBlank { if (Prefs.custSynced && ready(Prefs.name, Prefs.phone)) pfKey(Prefs.name, Prefs.phone) else "" }) }
    var bday by remember { mutableStateOf(if (Prefs.bdayLocked) Prefs.bday else "") }
    var bdayInput by remember { mutableStateOf("") }
    var savedMsg by remember { mutableStateOf(false) }
    var photo by remember { mutableStateOf(Prefs.photo) }
    var bonus by remember { mutableStateOf<JSONObject?>(null) }
    var txOpen by remember { mutableStateOf(false) }
    var ref by remember { mutableStateOf("") }
    var refMsg by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var refSet by remember { mutableStateOf(Prefs.refSet) }
    var giftCode by remember { mutableStateOf("") }
    var giftRes by remember { mutableStateOf<JSONObject?>(null) }
    var bg by remember { mutableStateOf<JSONObject?>(null) }
    var bgOpened by remember { mutableStateOf(Prefs.giftOpened) }
    var fireworks by remember { mutableStateOf(false) }
    val isReady = ready(Prefs.name, Prefs.phone)

    suspend fun syncCustomer(withPhoto: Boolean): Boolean {
        if (!ready(Prefs.name, Prefs.phone)) return false
        val a = JSONObject().put("p_device", Prefs.device).put("p_name", Prefs.name).put("p_phone", Prefs.phone).put("p_platform", "android").put("p_lang", l)
        if (withPhoto) a.put("p_photo", Prefs.photo)
        val r = Net.rpc("uno_customer_save", a); if (r.ok) Prefs.custSynced = true; return r.ok
    }
    suspend fun syncBday() {
        if (!ready(Prefs.name, Prefs.phone)) return
        val r = Net.rpc("uno_my_birthday", JSONObject().put("p_device", Prefs.device)); if (!r.ok) return
        val v = r.body.trim().trim('"')
        if (v.length == 10) { bday = v; Prefs.bday = v; Prefs.bdayLocked = true } else if (r.body.trim() == "null") { bday = ""; Prefs.bday = ""; Prefs.bdayLocked = false }
    }
    suspend fun loadBonus() { if (!grow.optBoolean("bonusOn") || !ready(Prefs.name, Prefs.phone)) return; val r = Net.rpc("uno_bonus_me", JSONObject().put("p_device", Prefs.device)); if (r.ok) bonus = r.obj() }
    suspend fun loadGift() { if (!grow.optBoolean("bdayOn") || !ready(Prefs.name, Prefs.phone)) { bg = null; return }; val r = Net.rpc("uno_bday_gift", JSONObject().put("p_device", Prefs.device).put("p_lang", l)); if (r.ok) bg = r.obj() }

    LaunchedEffect(l) { NewsStore.load(l); Prefs.newsSeen = NewsStore.key }
    LaunchedEffect(isReady, grow.toString()) { if (!Prefs.custSynced) syncCustomer(true); syncBday(); loadBonus(); loadGift() }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) scope.launch {
            val d = squarePhoto(ctx, uri) ?: return@launch
            Prefs.photo = d; photo = d
            if (ready(name, phone)) { Prefs.name = name.trim(); Prefs.phone = phone.trim() }
            syncCustomer(true)
        }
    }
    val dirty = pfKey(name, phone) != saved || (bdayInput.isNotBlank() && bday.isBlank())

    Box {
        WPage {
            WH1(t("tab.profile"))
            WH2(t("pf.me"))
            WCard {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Box(Modifier.size(78.dp).clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { picker.launch("image/*") }) {
                        Box(Modifier.matchParentSize().clip(CircleShape).background(Brush.linearGradient(listOf(C.pGold.copy(alpha = .35f), C.pGold.copy(alpha = .12f))))
                            .border(1.5.dp, C.pGold.copy(alpha = .6f), CircleShape), contentAlignment = Alignment.Center) {
                            val bmp = remember(photo) { decodeDataUrl(photo) }
                            if (bmp != null) Image(bmp.asImageBitmap(), null, Modifier.fillMaxSize().clip(CircleShape), contentScale = ContentScale.Crop)
                            else Text(initials(name), color = C.pGold, fontWeight = FontWeight.ExtraBold, fontSize = 24.wp(), fontFamily = Manr)
                        }
                        Box(Modifier.align(Alignment.BottomEnd).offset(2.dp, 2.dp).size(26.dp).clip(CircleShape).background(C.pGold).border(1.5.dp, Color(0x66000000), CircleShape), contentAlignment = Alignment.Center) {
                            Text("📷", fontSize = 12.sp)
                        }
                    }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        WInput(name, { name = it }, ph = t("pf.name"))
                        WInput(phone, { phone = it }, ph = t("book.phone"), kb = KeyboardType.Phone)
                    }
                }
                Spacer(Modifier.height(12.dp))
                if (bday.isNotBlank()) {
                    WLabel("🎂 " + t("pf.bday"))
                    Row(Modifier.padding(top = 6.dp).fillMaxWidth().heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).background(Color(0x38000000)).border(1.dp, Color(0x1FFFFFFF), RoundedCornerShape(12.dp))
                        .padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(longDay(bday, l), Modifier.weight(1f), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.wp(), fontFamily = Manr)
                        Text("🔒", Modifier.graphicsLayer { alpha = .6f })
                    }
                    WHint(t("pf.bdayLocked"), Modifier.padding(top = 4.dp).offset(x = (-6).dp))
                } else {
                    WLabel("🎂 " + t("pf.bday"))
                    WPickBox(if (bdayInput.isBlank()) "dd.mm.yyyy" else dmy(bdayInput), Modifier.padding(top = 6.dp), icon = Ic.cal) {
                        val c = Calendar.getInstance(); c.add(Calendar.YEAR, -25)
                        DatePickerDialog(ctx, { _, y, m, d -> bdayInput = String.format(Locale.US, "%04d-%02d-%02d", y, m + 1, d) }, c.get(Calendar.YEAR), c.get(Calendar.MONTH), c.get(Calendar.DAY_OF_MONTH))
                            .apply { datePicker.maxDate = System.currentTimeMillis() }.show()
                    }
                    WHint((if (grow.optBoolean("bdayOn")) t("pf.bdayHint") + " " else "") + t("pf.bdayOnce"), Modifier.padding(top = 4.dp).offset(x = (-6).dp))
                }
                if (photo.isNotBlank()) Text(t("pf.photoDel"), Modifier.padding(top = 10.dp).clickable { Prefs.photo = ""; photo = ""; scope.launch { syncCustomer(true) } },
                    color = Color(0xE6FFA096), fontSize = 13.wp(), fontFamily = Manr)
                if (savedMsg || dirty) WBtn(if (savedMsg) "✓ " + t("pf.saved") else t("pf.save"), Modifier.padding(top = 12.dp)) {
                    if (savedMsg) return@WBtn
                    if (!ready(name, phone)) return@WBtn
                    val n = name.trim(); val p = phone.trim(); name = n; phone = p
                    Prefs.name = n; Prefs.phone = p; Prefs.savedKey = pfKey(n, p); saved = Prefs.savedKey
                    val bd = if (bday.isBlank()) bdayInput else ""
                    savedMsg = true
                    scope.launch {
                        if (syncCustomer(true)) {
                            if (bd.isNotBlank()) {
                                val r = Net.rpc("uno_customer_extra", JSONObject().put("p_device", Prefs.device).put("p_birthday", bd))
                                r.obj()?.optString("birthday")?.takeIf { it.length == 10 }?.let { bday = it; Prefs.bday = it; Prefs.bdayLocked = true }
                                bdayInput = ""
                            }
                            bonus = null; loadBonus(); syncBday(); delay(600); loadGift()
                        }
                    }
                    scope.launch { delay(2000); savedMsg = false }
                }
            }
            WHint(t("pf.hint"))
            Row(verticalAlignment = Alignment.CenterVertically) {
                WH2(t("pf.news"), Modifier.weight(1f))
                Box(Modifier.padding(top = 10.dp, end = 6.dp).size(34.dp).clip(CircleShape).background(Color(0x14FFFFFF)).border(1.dp, C.wLine, CircleShape)
                    .clickable { scope.launch { NewsStore.load(l); Prefs.newsSeen = NewsStore.key } }, contentAlignment = Alignment.Center) {
                    Text("↻", color = C.pGold, fontSize = 16.wp())
                }
            }
            if (NewsStore.items.isEmpty()) WCard { Text(if (NewsStore.failed) t("offline.text") else t("pf.noNews"), Modifier.fillMaxWidth(), color = Color.White.copy(alpha = .6f), textAlign = TextAlign.Center, fontSize = 15.wp(), fontFamily = Manr) }
            NewsStore.items.forEach { n -> NewsCard(n.img, n.title, n.text, bottom = if (n.at > 0) "📅 " + SimpleDateFormat("d MMMM yyyy", locale(l)).format(Date(n.at)) else "") }

            /* bonuses (UNO Miles), invite a friend, gift certificate */
            if (grow.optBoolean("bonusOn")) {
                WH2("💳 " + t("bn.title"))
                if (!isReady) WCard { Text(t("bn.need"), color = Color.White.copy(alpha = .75f), fontSize = 15.wp(), fontFamily = Manr) }
                else {
                    val b = bonus ?: JSONObject()
                    MilesPass(b, grow, Prefs.name, Prefs.phone, l)
                    val pct = b.optInt("pct").takeIf { it > 0 } ?: grow.optInt("bonusPct", 5)
                    Text(t("bn.how").replace("%@", pct.toString()), Modifier.padding(horizontal = 2.dp), color = Color.White.copy(alpha = .75f), fontSize = 14.wp(), lineHeight = 20.wp(), fontFamily = Manr)
                    val tx = b.optJSONArray("tx")
                    if (tx != null && tx.length() > 0) WCard(pad = 0.dp) {
                        (0 until minOf(tx.length(), if (txOpen) 10 else 1)).mapNotNull { tx.optJSONObject(it) }.forEachIndexed { i, x ->
                            val amt = x.optDouble("amount", 0.0).toLong()
                            val at = try { SimpleDateFormat("d MMM", locale(l)).format(SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(x.optString("at").take(10))!!) } catch (_: Exception) { "" }
                            WRow(null, t(when (x.optString("kind")) { "spend" -> "bn.spend"; "ref" -> "bn.ref"; else -> "bn.earn" }), at, i == 0, trailing = {
                                Text((if (amt > 0) "+" else "") + fmtL(amt, l), color = if (amt < 0) Color(0xFFFF9A8A) else C.green, fontWeight = FontWeight.Bold, fontSize = 15.wp(), fontFamily = Manr)
                            })
                        }
                        if (tx.length() > 1) Column {
                            Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0x14FFFFFF)))
                            Text(if (txOpen) "▴ " + t("bn.less") else "▾ " + t("bn.all") + " (${tx.length()})", Modifier.fillMaxWidth().clickable { txOpen = !txOpen }.padding(12.dp),
                                color = C.pGold, fontWeight = FontWeight.Bold, fontSize = 14.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
                        }
                    }
                }
                val rb = (bonus?.optDouble("ref", 0.0)?.toLong()?.takeIf { it > 0 } ?: grow.optDouble("refBonus", 0.0).toLong())
                if (rb > 0 && isReady) {
                    WH2("🤝 " + t("rf.title"))
                    WCard {
                        Text(t("rf.how").replace("%@", fmtL(rb, l)), Modifier.padding(bottom = 10.dp), color = Color.White.copy(alpha = .82f), fontSize = 15.wp(), lineHeight = 22.wp(), fontFamily = Manr)
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color(0x12FFFFFF)).drawBehind {
                            drawRoundRect(Color(0x80FFC94D), style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 6f))), cornerRadius = CornerRadius(12.dp.toPx()))
                        }.padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(t("rf.code"), Modifier.weight(1f), color = Color.White.copy(alpha = .65f), fontSize = 13.wp(), fontFamily = Manr)
                            Text(ph9(Prefs.phone), color = C.miles, fontWeight = FontWeight.ExtraBold, fontSize = 20.wp(), fontFamily = FontFamily.Monospace, letterSpacing = 1.5.sp)
                        }
                        val tx = t("rf.text")
                        WBtn(t("rf.share"), Modifier.padding(top = 12.dp), small = true, icon = Ic.share) {
                            try { ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, tx.replace("%@", ph9(Prefs.phone)) + " " + uz.uno.airways.BuildConfig.SITE_URL), "UNO Airways")) } catch (_: Exception) {}
                        }
                        if (!refSet) Column(Modifier.padding(top = 14.dp)) {
                            Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0x14FFFFFF)))
                            Text(t("rf.enter"), Modifier.padding(top = 12.dp, bottom = 6.dp), color = Color.White.copy(alpha = .65f), fontSize = 13.wp(), fontFamily = Manr)
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                WInput(ref, { ref = it }, Modifier.weight(1f), ph = t("rf.ph"), kb = KeyboardType.Number)
                                WBtn(t("rf.apply"), Modifier.width(IntrinsicSize.Max).widthIn(min = 90.dp), small = true) {
                                    if (ph9(ref).length < 9) { refMsg = false to tr(l, "rf.bad"); return@WBtn }
                                    scope.launch {
                                        val r = Net.rpc("uno_customer_extra", JSONObject().put("p_device", Prefs.device).put("p_ref", ref))
                                        refMsg = if (r.ok) { Prefs.refSet = true; refSet = true; true to tr(l, "rf.ok") } else false to tr(l, if (r.message.contains("self_ref")) "rf.self" else "rf.bad")
                                    }
                                }
                            }
                        }
                        refMsg?.let { Spacer(Modifier.height(10.dp)); WMsg(it.first, it.second) }
                    }
                }
            }
            if (grow.optBoolean("giftOn")) {
                WH2("🎁 " + t("gf.title"))
                WCard {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        WInput(giftCode, { giftCode = it.uppercase() }, Modifier.weight(1f), ph = t("gf.ph"))
                        WBtn(t("gf.check"), Modifier.width(IntrinsicSize.Max).widthIn(min = 100.dp), small = true) {
                            if (giftCode.count { it.isLetterOrDigit() } < 6) { giftRes = JSONObject().put("ok", false); return@WBtn }
                            scope.launch { val r = Net.rpc("uno_gift_check", JSONObject().put("p_code", giftCode.trim())); giftRes = if (r.ok) r.obj() ?: JSONObject().put("ok", false) else JSONObject().put("ok", false) }
                        }
                    }
                    giftRes?.let { r ->
                        Spacer(Modifier.height(10.dp))
                        if (!r.optBoolean("ok")) WMsg(false, t("gf.bad"))
                        else {
                            val code = r.optString("code").let { c -> if (c.length == 11) c.substring(0, 3) + "-" + c.substring(3, 7) + "-" + c.substring(7) else c }
                            val exp = r.optBoolean("expired")
                            WMsg(!exp, code + (r.optString("name").takeIf { it.isNotBlank() }?.let { " · $it" } ?: "") + "\n" + t("gf.left").replace("%@", fmtL(r.optDouble("balance", 0.0).toLong(), l)) + " · " +
                                if (exp) t("gf.exp") else t("gf.until").replace("%@", r.optString("expires").split("-").reversed().joinToString(".")))
                        }
                    }
                    WHint(t("gf.how"), Modifier.padding(top = 8.dp).offset(x = (-6).dp))
                }
            }
            /* birthday gift: closes the page */
            if (grow.optBoolean("bdayOn") && bg?.optBoolean("on", true) != false) {
                GiftCard(bg, bday, bgOpened, Prefs.name, grow, l, onBook = { AppNav.bookMode = 0; AppNav.bookPreOcc = 1; AppNav.tab = 1 }) {
                    val d = bg ?: return@GiftCard
                    fireworks = true
                    scope.launch { delay(1100); val today = d.optString("today"); Prefs.giftOpened = today; bgOpened = today; delay(3600); fireworks = false }
                }
            }
        }
        if (fireworks) Fireworks(Modifier.fillMaxSize())
    }
}

fun longDay(iso: String, l: String): String = try {
    SimpleDateFormat("d MMMM yyyy", locale(l)).format(SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(iso)!!)
} catch (_: Exception) { dmy(iso) }

private fun decodeDataUrl(s: String): Bitmap? = try {
    if (s.isBlank()) null else { val b = Base64.decode(s.substringAfter(","), Base64.DEFAULT); BitmapFactory.decodeByteArray(b, 0, b.size) }
} catch (_: Exception) { null }

/** 360×360 JPEG data URL, like the web's squarePhoto */
private fun squarePhoto(ctx: android.content.Context, uri: android.net.Uri): String? = try {
    val src = ctx.contentResolver.openInputStream(uri).use { BitmapFactory.decodeStream(it) }
    val s = minOf(src.width, src.height)
    val sq = Bitmap.createBitmap(src, (src.width - s) / 2, (src.height - s) / 2, s, s)
    val out = Bitmap.createScaledBitmap(sq, 360, 360, true)
    val bos = ByteArrayOutputStream(); out.compress(Bitmap.CompressFormat.JPEG, 72, bos)
    "data:image/jpeg;base64," + Base64.encodeToString(bos.toByteArray(), Base64.NO_WRAP)
} catch (_: Exception) { null }

/* ---- UNO Miles boarding pass (milesHTML) ---- */
@Composable
private fun MilesPass(d: JSONObject, g: JSONObject, name: String, phone: String, l: String) {
    val tier = d.optString("tier", "economy").ifBlank { "economy" }
    val v = d.optInt("visits")
    val tB = d.optInt("tierB").takeIf { it > 0 } ?: g.optInt("tierB", 5)
    val tF = d.optInt("tierF").takeIf { it > 0 } ?: g.optInt("tierF", 15)
    val pE = d.optInt("pctE").takeIf { it > 0 } ?: g.optInt("bonusPct", 5)
    val pB = d.optInt("pctB").takeIf { it > 0 } ?: g.optInt("pctB", 7)
    val pF = d.optInt("pctF").takeIf { it > 0 } ?: g.optInt("pctF", 10)
    val pct = when (tier) { "first" -> pF; "business" -> pB; else -> pE }
    val next = when (tier) { "economy" -> "business" to tB; "business" -> "first" to tF; else -> null }
    val prev = when (tier) { "first" -> tF; "business" -> tB; else -> 0 }
    val prog = if (next != null) (100f * (v - prev) / maxOf(1, next.second - prev)).coerceIn(4f, 100f) else 100f
    val (c1, c2, bd) = when (tier) { "business" -> Triple(Color(0xFF3A2A12), Color(0xFF16120A), Color(0x73FFC94D)); "first" -> Triple(Color(0xFF2B1640), Color(0xFF0E0718), Color(0x73DCB4FF)); else -> Triple(Color(0xFF1B2A5A), Color(0xFF0D1430), Color(0x24FFFFFF)) }
    Column {
        Box(Modifier.fillMaxWidth().shadow(15.dp, RoundedCornerShape(20.dp), ambientColor = Color.Black.copy(alpha = .35f)).clip(RoundedCornerShape(20.dp))
            .background(Brush.linearGradient(listOf(c1, c2), start = Offset.Zero, end = Offset.Infinite)).border(1.dp, bd, RoundedCornerShape(20.dp))
            .drawBehind {   // the boarding-pass notches
                drawCircle(Color(0xFF070B18), 11.dp.toPx(), Offset(0f, size.height * .58f + 11.dp.toPx()))
                drawCircle(Color(0xFF070B18), 11.dp.toPx(), Offset(size.width, size.height * .58f + 11.dp.toPx()))
            }.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 12.dp)) {
            Column {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("✈ " + t("ms.title"), Modifier.weight(1f), color = Color.White.copy(alpha = .7f), fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, fontSize = 12.wp(), letterSpacing = 2.sp)
                    Text(t("ms.$tier").uppercase(), color = if (tier == "first") Color(0xFFE2C7FF) else C.miles, fontWeight = FontWeight.ExtraBold, fontSize = 14.wp(), letterSpacing = 2.sp, fontFamily = Manr)
                }
                Row(Modifier.padding(top = 14.dp, bottom = 10.dp)) {
                    Column(Modifier.weight(1f)) { Sm(t("ms.pass")); Text(name.ifBlank { "—" }.uppercase(), color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 17.wp(), fontFamily = Manr) }
                    Column(horizontalAlignment = Alignment.End) { Sm(t("ms.bonus")); Text(fmtL(d.optDouble("balance", 0.0).toLong(), l), color = C.miles, fontWeight = FontWeight.ExtraBold, fontSize = 22.wp(), fontFamily = Manr) }
                }
                Box(Modifier.fillMaxWidth().height(1.dp).drawBehind { drawLine(Color(0x38FFFFFF), Offset.Zero, Offset(size.width, 0f), 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6f, 5f))) })
                Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                    Column { Sm(t("ms.visits")); Big("$v") }
                    Column(horizontalAlignment = Alignment.CenterHorizontally) { Sm(t("ms.cash")); Big("$pct%") }
                    Column(horizontalAlignment = Alignment.End) { Sm(t("ms.class")); Big(when (tier) { "first" -> "F"; "business" -> "J"; else -> "Y" }) }
                }
                Box(Modifier.padding(top = 12.dp).fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)).background(Color(0x1FFFFFFF))) {
                    Box(Modifier.fillMaxWidth(prog / 100f).fillMaxHeight().background(Brush.horizontalGradient(listOf(C.pGold, C.miles))))
                }
                Text(if (next != null) t("ms.next").replace("%1", t("ms." + next.first)).replace("%2", maxOf(0, next.second - v).toString()) else t("ms.top"),
                    Modifier.padding(top = 6.dp), color = Color.White.copy(alpha = .7f), fontSize = 12.wp(), fontFamily = Manr)
                Row(Modifier.padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Canvas(Modifier.weight(1f).height(26.dp).graphicsLayer { alpha = .75f }) {
                        var x = 0f; val u = 1.dp.toPx(); var k = 0
                        while (x < size.width) { val w = if (k % 3 == 0) 2 * u else u; drawRect(Color.White.copy(alpha = .85f), Offset(x, 0f), Size(w, size.height)); x += w + if (k % 2 == 0) 2 * u else 3 * u; k++ }
                    }
                    Text(ph9(phone), color = Color.White.copy(alpha = .75f), fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold, fontSize = 12.wp(), letterSpacing = 1.5.sp)
                }
            }
        }
        WHint(t("ms.rules").replace("%1", "$pE").replace("%2", "$pB").replace("%3", "$tB").replace("%4", "$pF").replace("%5", "$tF"), Modifier.padding(top = 8.dp))
    }
}
@Composable private fun Sm(s: String) = Text(s, color = Color.White.copy(alpha = .6f), fontSize = 11.wp(), fontWeight = FontWeight.Bold, letterSpacing = 1.sp, fontFamily = Manr)
@Composable private fun Big(s: String) = Text(s, color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 18.wp(), fontFamily = Manr)

/* ---- birthday gift (bgiftInner): shiny box, opens with fireworks only on the birthday ---- */
@Composable
private fun GiftCard(d: JSONObject?, bday: String, opened: String, guest: String, g: JSONObject, l: String, onBook: () -> Unit, onOpen: () -> Unit) {
    val today = d?.optString("today").orEmpty()
    val isOpen = d?.optBoolean("open") == true
    val revealed = isOpen && opened == today && today.isNotBlank()
    var shake by remember { mutableIntStateOf(0) }
    var lidOff by remember { mutableStateOf(false) }
    val shakeX = remember { Animatable(0f) }
    LaunchedEffect(shake) { if (shake > 0) { shakeX.animateTo(0f, keyframes { durationMillis = 550; -8f at 110; 8f at 220; -5f at 330; 5f at 440 }) } }
    Column(Modifier.fillMaxWidth().padding(bottom = 14.dp).shadow(15.dp, RoundedCornerShape(22.dp), ambientColor = Color(0x59FF466E), spotColor = Color(0x59FF466E))
        .clip(RoundedCornerShape(22.dp))
        .border(1.dp, Color(0x66FFFFFF), RoundedCornerShape(22.dp)).drawBehind {
            drawRect(Brush.radialGradient(0f to Color(0xFFFFB03A), .48f to Color(0xFFFF4F6D), 1f to Color(0xFF7B2FF7), center = Offset(size.width / 2, 0f), radius = maxOf(size.width, size.height) * 1.1f))
            // confetti dots (.bgc::before)
            val step = 46.dp.toPx(); var y = 0f
            while (y < size.height) { var x = 0f; while (x < size.width) { drawCircle(Color(0x66FFFFFF), 2.dp.toPx(), Offset(x, y)); drawCircle(Color(0x8CFFE08A), 2.dp.toPx(), Offset(x + 20.dp.toPx(), y + 30.dp.toPx())); x += step }; y += step }
        }.padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        if (revealed) {
            Text("🎉", fontSize = 46.sp)
            Text(t("bg.happy") + (guest.trim().split(" ").firstOrNull()?.takeIf { it.isNotBlank() }?.let { ", $it" } ?: "") + "!", Modifier.padding(top = 6.dp), color = Color.White,
                fontWeight = FontWeight.ExtraBold, fontSize = 21.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
            Text(d?.optString("text").orEmpty().ifBlank { g.loc("bdayText", l).ifBlank { t("bd.def") } }, Modifier.padding(top = 10.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp))
                .background(Color(0xF2FFFFFF)).padding(12.dp), color = Color(0xFFB5124F), fontWeight = FontWeight.ExtraBold, fontSize = 18.wp(), lineHeight = 24.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
            Chip(t("bg.today") + ": " + dmy(today) + " · 🎂 " + dmy(d?.optString("birthday").orEmpty()))
            Text(t("bg.show"), Modifier.padding(top = 4.dp), color = Color.White.copy(alpha = .95f), fontSize = 14.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
            Box(Modifier.padding(top = 12.dp).fillMaxWidth().height(44.dp).clip(RoundedCornerShape(15.dp)).background(Color.White).clickable(onClick = onBook), contentAlignment = Alignment.Center) {
                Text("🥂 " + t("bd.book"), color = Color(0xFFC2185B), fontWeight = FontWeight.ExtraBold, fontSize = 15.wp(), fontFamily = Manr)
            }
        } else {
            Text(t("bg.title"), color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 21.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
            Box(Modifier.padding(top = 4.dp, bottom = 6.dp).size(156.dp, 150.dp).graphicsLayer { translationX = shakeX.value * density }
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { if (isOpen) { lidOff = true; onOpen() } else shake++ }) {
                GiftBox(ready = isOpen, lidOff = lidOff)
            }
            val has = d?.optBoolean("has") ?: bday.isNotBlank()
            when {
                !has -> Text(t("bg.need"), color = Color.White.copy(alpha = .95f), fontSize = 14.wp(), lineHeight = 20.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
                isOpen -> Text(t("bg.tap"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
                else -> {
                    Text(t("bg.lock"), color = Color.White.copy(alpha = .95f), fontSize = 14.wp(), textAlign = TextAlign.Center, fontFamily = Manr)
                    val days = d?.optInt("days") ?: 0
                    if (days > 0) Chip("⏳ " + t("bg.days").replace("%@", days.toString()))
                }
            }
        }
    }
}

@Composable
private fun Chip(s: String) {
    Text(s, Modifier.padding(top = 8.dp).clip(RoundedCornerShape(50)).background(Color(0x40000000)).padding(horizontal = 14.dp, vertical = 6.dp), color = C.wGold1, fontWeight = FontWeight.ExtraBold, fontSize = 14.wp(), fontFamily = Manr)
}

@Composable
private fun GiftBox(ready: Boolean, lidOff: Boolean) {
    val inf = rememberInfiniteTransition(label = "gift")
    val glow by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(1200, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "g")
    val bob by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(1200, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "b")
    val shine by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(3200, easing = LinearEasing)), label = "s")
    val wig by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(1800, easing = LinearEasing)), label = "w")
    val tw by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(900, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "t")
    val lid by animateFloatAsState(if (lidOff) 1f else 0f, tween(700, easing = FastOutSlowInEasing), label = "lid")
    val rot = if (!ready) 0f else when { wig < .6f -> 0f; wig < .66f -> -7f * (wig - .6f) / .06f; wig < .74f -> -7f + 14f * (wig - .66f) / .08f; wig < .82f -> 7f - 12f * (wig - .74f) / .08f; wig < .9f -> -5f + 9f * (wig - .82f) / .08f; else -> 4f * (1f - (wig - .9f) / .1f) }
    Canvas(Modifier.fillMaxSize()) {
        val u = size.width / 156f
        // glow
        val gs = if (lidOff) 1.7f else .92f + .13f * glow
        drawCircle(Brush.radialGradient(0f to Color(0xF2FFF0AA), .42f to Color(0x59FFD25A), .68f to Color.Transparent, center = center, radius = 84f * u * gs), radius = 84f * u * gs, alpha = if (lidOff) 1f else .6f + .4f * glow)
        // sparkles
        listOf(Offset(14f, 38f) to 16f, Offset(144f, 26f) to 12f, Offset(138f, 112f) to 16f, Offset(24f, 128f) to 11f).forEachIndexed { i, (p, s) ->
            val a = ((tw + i * .27f) % 1f); drawCircle(Color(0xFFFFF7C2), s * u * .22f * (.6f + .55f * a), Offset(p.x * u, p.y * u), alpha = .2f + .8f * a)
        }
        val by = -6f * u * bob
        rotate(rot, Offset(78f * u, 136f * u)) {
            // base
            val bx = 33f * u; val bt = 68f * u + by; val bw = 90f * u; val bh = 68f * u
            drawRoundRect(Brush.linearGradient(listOf(Color(0xFFFF3B6B), Color(0xFFB5124F)), Offset(bx, bt), Offset(bx + bw, bt + bh)), Offset(bx, bt), Size(bw, bh), CornerRadius(10f * u))
            // shine
            val sx = bx + (-0.7f + 2f * ((shine - .55f).coerceAtLeast(0f) / .3f).coerceAtMost(1f)) * bw
            clipRect(left = bx, top = bt, right = bx + bw, bottom = bt + bh) { drawRect(Brush.horizontalGradient(listOf(Color.Transparent, Color(0xA6FFFFFF), Color.Transparent), sx, sx + bw * .34f), Offset(sx, bt), Size(bw * .34f, bh)) }
            drawRect(Brush.verticalGradient(listOf(Color(0xFFFFF3B0), Color(0xFFF5B400))), Offset(78f * u - 9f * u, bt), Size(18f * u, bh))
            // lid
            val lx = 28f * u + 34f * u * lid; val ly = 52f * u + by - 78f * u * lid
            rotate(38f * lid, Offset(lx + 15f * u, ly + 24f * u)) {
                drawRoundRect(Brush.linearGradient(listOf(Color(0xFFFF6A92), Color(0xFFD81B60))), Offset(lx, ly), Size(100f * u, 24f * u), CornerRadius(7f * u), alpha = 1f - lid)
                drawRect(Brush.verticalGradient(listOf(Color(0xFFFFF3B0), Color(0xFFF5B400))), Offset(lx + 50f * u - 9f * u, ly), Size(18f * u, 24f * u), alpha = 1f - lid)
                // bow
                val bowC = Color(0xFFFFD54A)
                rotate(-24f, Offset(lx + 37f * u, ly - 8f * u)) { drawOval(bowC, Offset(lx + 24f * u, ly - 17f * u), Size(26f * u, 18f * u), style = Stroke(6f * u), alpha = 1f - lid) }
                rotate(24f, Offset(lx + 63f * u, ly - 8f * u)) { drawOval(bowC, Offset(lx + 50f * u, ly - 17f * u), Size(26f * u, 18f * u), style = Stroke(6f * u), alpha = 1f - lid) }
            }
        }
    }
}

/** fireworks over the screen (the web's canvas: 9 bursts of 54 sparks) */
@Composable
fun Fireworks(modifier: Modifier) {
    val cols = listOf(Color(0xFFFFD54A), Color(0xFFFF4F6D), Color(0xFF7CF5FF), Color(0xFFB388FF), Color(0xFF69F0AE), Color(0xFFFF9A3C))
    val bursts = remember { List(9) { Triple(.15f + Random.nextFloat() * .7f, .12f + Random.nextFloat() * .38f, cols[Random.nextInt(cols.size)]) } }
    val time = remember { Animatable(0f) }
    LaunchedEffect(Unit) { time.animateTo(4800f, tween(4800, easing = LinearEasing)) }
    Canvas(modifier) {
        bursts.forEachIndexed { bi, (bx, by, col) ->
            val t = (time.value - bi * 320f) / 1300f
            if (t <= 0f || t >= 1.4f) return@forEachIndexed
            val life = (1f - t / 1.4f).coerceIn(0f, 1f)
            for (i in 0 until 54) {
                val a = (i / 54f) * 6.2832f
                val sp = (2.2f + ((i * 37 + bi * 11) % 34) / 10f) * density * 18f
                val ease = 1f - Math.pow(0.982, (t * 80).toDouble()).toFloat()
                val px = bx * size.width + cos(a) * sp * ease
                val py = by * size.height + sin(a) * sp * ease + t * t * 120f * density
                drawCircle(if (i % 4 == 0) Color.White else col, 2.3f * density, Offset(px, py), alpha = life)
            }
        }
    }
}
