package uz.uno.airways.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import uz.uno.airways.data.*
import java.text.SimpleDateFormat
import java.util.*
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

private data class Gift(val on: Boolean, val has: Boolean, val open: Boolean, val days: Int, val birthday: String, val today: String, val text: String, val name: String)

private fun key(n: String, p: String) = n.trim() + "|" + p.filter { it.isDigit() }
private fun ready(n: String, p: String) = n.trim().length >= 2 && p.count { it.isDigit() } >= 9

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProfileScreen() {
    val l = LocalLang.current
    val scope = rememberCoroutineScope()
    val settings by Repo.settings.collectAsState()
    var name by remember { mutableStateOf(Prefs.name) }
    var phone by remember { mutableStateOf(Prefs.phone) }
    var savedKey by remember { mutableStateOf(Prefs.savedKey) }
    var bday by remember { mutableStateOf(Prefs.bday) }
    var bdayLocked by remember { mutableStateOf(Prefs.bdayLocked) }
    var bdayInput by remember { mutableStateOf("") }
    var pickDate by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf(false) }
    var news by remember { mutableStateOf<List<News>>(emptyList()) }
    var newsLoading by remember { mutableStateOf(true) }
    var newsFailed by remember { mutableStateOf(false) }
    var newsOpen by remember { mutableStateOf(false) }
    var bonus by remember { mutableStateOf<JSONObject?>(null) }
    var txOpen by remember { mutableStateOf(false) }
    var gift by remember { mutableStateOf<Gift?>(null) }
    var giftOpened by remember { mutableStateOf(Prefs.giftOpened) }
    var fireworks by remember { mutableStateOf(false) }
    val isReady = ready(Prefs.name, Prefs.phone)

    suspend fun loadNews() {
        val r = Net.get(Net.docsUrl("path=like.news/*"))
        val a = r.arr()
        if (r.ok && a != null) {
            val list = (0 until a.length()).mapNotNull { i ->
                val row = a.optJSONObject(i) ?: return@mapNotNull null
                val d = row.optJSONObject("data") ?: return@mapNotNull null
                if (d.optBoolean("hidden")) return@mapNotNull null
                val at = d.optString("at")
                val ms = try { SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.parse(at.take(19))?.time ?: 0L } catch (_: Exception) { 0L }
                News(row.optString("path"), d.loc("title", l), d.loc("text", l), d.optString("imgId"), ms)
            }.sortedByDescending { it.at }
            news = list; newsFailed = false
            list.firstOrNull()?.let { Prefs.newsSeen = it.id + "@" + it.at }
        } else newsFailed = news.isEmpty()
        newsLoading = false
    }
    suspend fun loadBday() {
        if (!isReady) return
        val r = Net.rpc("uno_my_birthday", JSONObject().put("p_device", Prefs.device))
        if (!r.ok) return
        val v = r.body.trim().trim('"')
        if (v.length == 10) { bday = v; bdayLocked = true; Prefs.bday = v; Prefs.bdayLocked = true }
        else if (r.body.trim() == "null" && bdayLocked) { bday = ""; bdayLocked = false; Prefs.bday = ""; Prefs.bdayLocked = false }
    }
    suspend fun loadGift() {
        if (!isReady) return
        val r = Net.rpc("uno_bday_gift", JSONObject().put("p_device", Prefs.device).put("p_lang", l))
        val j = r.obj() ?: return
        if (r.ok) gift = Gift(j.optBoolean("on"), j.optBoolean("has"), j.optBoolean("open"), j.optInt("days"), j.optString("birthday"), j.optString("today"), j.optString("text"), j.optString("name"))
    }
    suspend fun loadBonus() {
        if (!isReady || !settings.bonusOn) return
        val r = Net.rpc("uno_bonus_me", JSONObject().put("p_device", Prefs.device))
        if (r.ok) bonus = r.obj()
    }
    LaunchedEffect(l) { loadNews() }
    LaunchedEffect(isReady, settings.bonusOn) { loadBday(); loadGift(); loadBonus() }
    /* news poll while the tab is open: a new post appears without leaving the tab */
    LaunchedEffect(Unit) { while (true) { delay(90_000); loadNews() } }

    val dirty = key(name, phone) != savedKey || (!bdayLocked && bdayInput.isNotBlank())

    fun save() {
        val n = name.trim(); val p = phone.trim()
        if (!ready(n, p)) return
        Prefs.name = n; Prefs.phone = p; name = n; phone = p
        Prefs.savedKey = key(n, p); savedKey = Prefs.savedKey
        val b = if (bdayLocked) "" else bdayInput
        scope.launch {
            val r = Net.rpc("uno_customer_save", JSONObject().put("p_device", Prefs.device).put("p_name", n).put("p_phone", p).put("p_platform", "android").put("p_lang", l))
            if (r.ok) Prefs.custSynced = true
            if (b.isNotBlank()) {
                val x = Net.rpc("uno_customer_extra", JSONObject().put("p_device", Prefs.device).put("p_birthday", b))
                val s = x.obj()?.optString("birthday").orEmpty()
                if (x.ok && s.length == 10) { bday = s; bdayLocked = true; Prefs.bday = s; Prefs.bdayLocked = true; bdayInput = "" } else loadBday()
            } else loadBday()
            loadGift(); loadBonus()
        }
        saved = true
        scope.launch { delay(2000); saved = false }
    }

    Box(Modifier.fillMaxSize().background(C.bg)) {
        Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp).padding(bottom = 30.dp)) {
            Text(t("tab.profile"), color = C.text, fontSize = 30.sp, fontWeight = FontWeight.Black, modifier = Modifier.padding(top = 16.dp))

            /* 1 · my details (always first) */
            SectionTitle(t("pf.me"))
            GlassCard {
                Field(name, { name = it }, t("pf.name")); Spacer(Modifier.height(10.dp))
                Field(phone, { phone = it }, t("pf.phone"), phone = true); Spacer(Modifier.height(12.dp))
                Text("🎂 " + t("pf.bday"), color = C.muted, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                if (bdayLocked && bday.isNotBlank()) {
                    Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Default.Lock, null, tint = C.gold, modifier = Modifier.size(18.dp)); Spacer(Modifier.width(8.dp))
                        Text(longDay(bday, l), color = C.text, fontWeight = FontWeight.ExtraBold, fontSize = 17.sp)
                    }
                    Text(t("pf.bdayLocked"), color = C.muted, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
                } else {
                    GhostButton(if (bdayInput.isBlank()) t("pf.bdayAdd") else longDay(bdayInput, l), Modifier.fillMaxWidth().padding(top = 6.dp), color = C.gold) { pickDate = true }
                    Text((if (settings.bdayOn) t("pf.bdayHint") + " " else "") + t("pf.bdayOnce"), color = C.muted, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
                }
                Text(t("pf.hint"), color = C.muted, fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp))
                if (saved) Text("✓ " + t("pf.saved"), color = C.green, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 10.dp))
                else if (dirty) GoldButton(t("pf.save"), Modifier.fillMaxWidth().padding(top = 12.dp), enabled = ready(name, phone)) { save() }
            }

            /* 2 · news: the newest one open, the rest behind a tap */
            Row(verticalAlignment = Alignment.CenterVertically) {
                SectionTitle(t("pf.news"), Modifier.weight(1f))
                IconButton({ newsLoading = true; scope.launch { loadNews() } }) { Icon(Icons.Default.Refresh, null, tint = C.muted) }
            }
            if (news.isEmpty()) GlassCard {
                Box(Modifier.fillMaxWidth().padding(10.dp), contentAlignment = Alignment.Center) {
                    if (newsLoading) CircularProgressIndicator(color = C.gold) else Text(if (newsFailed) t("offline.text") else t("pf.noNews"), color = C.muted, textAlign = TextAlign.Center)
                }
            }
            news.firstOrNull()?.let { NewsCard(it, l) }
            if (news.size > 1) {
                AnimatedVisibility(newsOpen) { Column { news.drop(1).forEach { NewsCard(it, l) } } }
                TextButton({ newsOpen = !newsOpen }, Modifier.fillMaxWidth()) {
                    Text(if (newsOpen) "▴ " + t("bn.less") else "▾ " + I18n.t(l, "news.more").replace("%d", (news.size - 1).toString()), color = C.gold, fontWeight = FontWeight.Bold)
                }
            }

            /* 3 · bonus */
            if (settings.bonusOn && isReady) bonus?.let { b ->
                SectionTitle("💳 " + t("bn.title"))
                BonusCard(b, txOpen, l) { txOpen = !txOpen }
            }

            /* 4 · birthday gift */
            if (settings.bdayOn) gift?.let { g ->
                SectionTitle("🎁 " + t("bg.title").replace(" 🎁", ""))
                GiftCard(g, opened = giftOpened == g.today && g.open, guest = name, lang = l) {
                    fireworks = true
                    scope.launch { delay(1000); giftOpened = g.today; Prefs.giftOpened = g.today; delay(3300); fireworks = false }
                }
            } ?: run {
                if (settings.bdayOn && !isReady) { SectionTitle("🎁"); GlassCard { Text(t("bg.need"), color = C.muted) } }
            }
        }
        if (fireworks) Fireworks(Modifier.fillMaxSize())
    }

    if (pickDate) {
        val st = rememberDatePickerState(selectableDates = object : SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis <= System.currentTimeMillis()
        })
        DatePickerDialog(onDismissRequest = { pickDate = false },
            confirmButton = { TextButton({ st.selectedDateMillis?.let { bdayInput = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(it)) }; pickDate = false }) { Text(t("ok"), color = C.gold) } },
            dismissButton = { TextButton({ pickDate = false }) { Text(t("close"), color = C.muted) } }) {
            DatePicker(st, showModeToggle = true)
        }
    }
}

fun longDay(iso: String, l: String): String = try {
    val d = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(iso)!!
    SimpleDateFormat("d MMMM yyyy", locale(l)).format(d)
} catch (_: Exception) { dmy(iso) }

@Composable
private fun NewsCard(n: News, l: String) {
    GlassCard(Modifier.padding(bottom = 10.dp), pad = 0) {
        if (n.img.isNotBlank()) AsyncImage(Repo.media(n.img), null, Modifier.fillMaxWidth().heightIn(max = 260.dp).clip(RoundedCornerShape(topStart = 22.dp, topEnd = 22.dp)), contentScale = ContentScale.Crop)
        Column(Modifier.padding(16.dp)) {
            if (n.at > 0) Text(SimpleDateFormat("d MMMM", locale(l)).format(Date(n.at)), color = C.gold, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            if (n.title.isNotBlank()) Text(n.title, color = C.text, fontWeight = FontWeight.ExtraBold, fontSize = 18.sp, modifier = Modifier.padding(top = 4.dp))
            if (n.text.isNotBlank()) Text(n.text, color = C.text.copy(alpha = .82f), fontSize = 15.sp, lineHeight = 22.sp, modifier = Modifier.padding(top = 6.dp))
        }
    }
}

@Composable
private fun BonusCard(b: JSONObject, open: Boolean, l: String, onToggle: () -> Unit) {
    val tier = b.optString("tier", "economy")
    val bal = b.optDouble("balance", 0.0).toLong()
    val visits = b.optInt("visits")
    val pct = when (tier) { "first" -> b.optInt("pctF", 10); "business" -> b.optInt("pctB", 7); else -> b.optInt("pctE", b.optInt("pct", 5)) }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp))
        .background(Brush.linearGradient(when (tier) { "first" -> listOf(Color(0xFF3A2A0C), Color(0xFF1A1206)); "business" -> listOf(Color(0xFF13233A), Color(0xFF0B1220)); else -> listOf(C.card2, C.card) }))
        .border(1.dp, C.gold.copy(alpha = .4f), RoundedCornerShape(22.dp)).padding(18.dp)) {
        Row { Text("✈ UNO MILES", color = C.gold, fontWeight = FontWeight.ExtraBold, letterSpacing = 2.sp, modifier = Modifier.weight(1f)); Text(tier.uppercase(), color = C.text, fontWeight = FontWeight.Black) }
        Text(Repo.money(bal, I18n.t(l, "cur")), color = C.gold, fontSize = 30.sp, fontWeight = FontWeight.Black, modifier = Modifier.padding(top = 10.dp))
        Row(Modifier.padding(top = 8.dp)) {
            Text(I18n.t(l, "bn.visits") + ": $visits", color = C.text, modifier = Modifier.weight(1f)); Text("$pct%", color = C.text, fontWeight = FontWeight.Bold)
        }
        val tx = b.optJSONArray("tx")
        if (tx != null && tx.length() > 0) {
            HorizontalDivider(color = C.line, modifier = Modifier.padding(vertical = 10.dp))
            (0 until minOf(tx.length(), if (open) 10 else 1)).mapNotNull { tx.optJSONObject(it) }.forEach { x ->
                val amt = x.optDouble("amount", 0.0).toLong()
                Row(Modifier.padding(vertical = 4.dp)) {
                    Text(I18n.t(l, when (x.optString("kind")) { "spend" -> "bn.spend"; "ref" -> "bn.ref"; else -> "bn.earn" }), color = C.text, modifier = Modifier.weight(1f))
                    Text((if (amt > 0) "+" else "") + Repo.money(amt, I18n.t(l, "cur")), color = if (amt < 0) C.red else C.green, fontWeight = FontWeight.Bold)
                }
            }
            if (tx.length() > 1) TextButton(onToggle, Modifier.fillMaxWidth()) {
                Text(if (open) "▴ " + I18n.t(l, "bn.less") else "▾ " + I18n.t(l, "bn.all") + " (${tx.length()})", color = C.gold, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun GiftCard(g: Gift, opened: Boolean, guest: String, lang: String, onOpen: () -> Unit) {
    val inf = rememberInfiniteTransition(label = "gift")
    val shine by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(2200, easing = LinearEasing)), label = "shine")
    val shake by inf.animateFloat(-6f, 6f, infiniteRepeatable(tween(140), RepeatMode.Reverse), label = "shake")
    val bob by inf.animateFloat(0f, -8f, infiniteRepeatable(tween(1400, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "bob")
    GlassCard {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            if (opened) {
                Text("🎉", fontSize = 56.sp)
                Text(I18n.t(lang, "bg.happy") + (guest.trim().split(" ").firstOrNull()?.takeIf { it.isNotBlank() }?.let { ", $it!" } ?: "!"),
                    color = C.gold, fontSize = 22.sp, fontWeight = FontWeight.Black, textAlign = TextAlign.Center)
                if (g.text.isNotBlank()) Text(g.text, color = C.text, fontSize = 17.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 10.dp))
                Text(I18n.t(lang, "bg.show"), color = C.muted, fontSize = 13.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 12.dp))
            } else {
                val canOpen = g.open
                Box(Modifier.size(170.dp).graphicsLayer { translationY = bob; rotationZ = if (canOpen) shake * 0.5f else 0f }.clickableNoRipple { if (canOpen) onOpen() }, contentAlignment = Alignment.Center) {
                    GiftBox(shine)
                }
                Spacer(Modifier.height(10.dp))
                val msg = when {
                    !g.has -> I18n.t(lang, "bg.need")
                    canOpen -> I18n.t(lang, "bg.tap")
                    else -> I18n.t(lang, "bg.lock") + "\n" + I18n.t(lang, "bg.days").replace("%@", g.days.toString()).replace("%s", g.days.toString())
                }
                Text(msg, color = if (canOpen) C.gold else C.text.copy(alpha = .8f), fontWeight = if (canOpen) FontWeight.ExtraBold else FontWeight.Medium, textAlign = TextAlign.Center)
            }
        }
    }
}

/** shiny wine-red box with a gold ribbon and a moving glint */
@Composable
private fun GiftBox(shine: Float) {
    Canvas(Modifier.fillMaxSize()) {
        val w = size.width; val hgt = size.height
        val wine = Color(0xFFB5124F); val wineDark = Color(0xFF6E0A30); val gold = Color(0xFFF5D08A); val gold2 = Color(0xFFE8B04B)
        val boxTop = hgt * 0.42f
        drawRoundRect(Brush.verticalGradient(listOf(wine, wineDark), startY = boxTop, endY = hgt), Offset(w * 0.12f, boxTop), Size(w * 0.76f, hgt * 0.54f), androidx.compose.ui.geometry.CornerRadius(14f))
        drawRoundRect(Brush.verticalGradient(listOf(Color(0xFFD81B60), wine)), Offset(w * 0.06f, hgt * 0.28f), Size(w * 0.88f, hgt * 0.17f), androidx.compose.ui.geometry.CornerRadius(14f))
        drawRect(Brush.horizontalGradient(listOf(gold2, gold, gold2)), Offset(w * 0.45f, hgt * 0.28f), Size(w * 0.10f, hgt * 0.68f))
        drawRect(Brush.verticalGradient(listOf(gold, gold2)), Offset(w * 0.06f, hgt * 0.33f), Size(w * 0.88f, hgt * 0.06f))
        // bow
        drawOval(gold2, Offset(w * 0.24f, hgt * 0.10f), Size(w * 0.26f, hgt * 0.20f))
        drawOval(gold2, Offset(w * 0.50f, hgt * 0.10f), Size(w * 0.26f, hgt * 0.20f))
        drawOval(wineDark.copy(alpha = .5f), Offset(w * 0.30f, hgt * 0.15f), Size(w * 0.14f, hgt * 0.09f))
        drawOval(wineDark.copy(alpha = .5f), Offset(w * 0.56f, hgt * 0.15f), Size(w * 0.14f, hgt * 0.09f))
        drawCircle(gold, w * 0.07f, Offset(w * 0.5f, hgt * 0.22f))
        // glint
        val x = -w * 0.4f + shine * w * 1.8f
        drawRect(Brush.linearGradient(listOf(Color.Transparent, Color.White.copy(alpha = .35f), Color.Transparent), Offset(x, 0f), Offset(x + w * 0.25f, hgt)),
            Offset(w * 0.06f, hgt * 0.28f), Size(w * 0.88f, hgt * 0.68f))
    }
}

/** fireworks over the whole screen for ~4 s */
@Composable
private fun Fireworks(modifier: Modifier) {
    val colors = listOf(Color(0xFFF5D08A), Color(0xFFE8B04B), Color(0xFFFF5C8A), Color(0xFF7CE0A6), Color(0xFF7FB7FF), Color.White)
    val bursts = remember { List(7) { Triple(Random.nextFloat() * 0.8f + 0.1f, Random.nextFloat() * 0.5f + 0.12f, it * 420L) } }
    val time = remember { Animatable(0f) }
    LaunchedEffect(Unit) { time.animateTo(4300f, tween(4300, easing = LinearEasing)) }
    Canvas(modifier) {
        bursts.forEachIndexed { bi, (bx, by, start) ->
            val tt = (time.value - start) / 1300f
            if (tt <= 0f || tt >= 1f) return@forEachIndexed
            val cx = bx * size.width; val cy = by * size.height
            val r = size.minDimension * 0.28f * FastOutSlowInEasing.transform(tt)
            for (i in 0 until 26) {
                val a = (i / 26f) * 6.2832f + bi
                val px = cx + cos(a) * r; val py = cy + sin(a) * r + tt * tt * 60f
                drawCircle(colors[(i + bi) % colors.size].copy(alpha = 1f - tt), radius = 7f * (1f - tt * 0.6f), center = Offset(px, py))
            }
        }
    }
}
