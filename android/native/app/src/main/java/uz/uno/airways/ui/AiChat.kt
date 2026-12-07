package uz.uno.airways.ui

import androidx.compose.animation.core.*
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.data.Net
import uz.uno.airways.data.Prefs
import uz.uno.airways.data.Repo

/* UNO AI for guests, native (the same Supabase calls as the web: uno_guest_ai_ask / uno_guest_ai_reply).
   The conversation is kept while the app is open, so closing and reopening the chat continues it. */

class AiMsg(val user: Boolean, val text: String, val err: Boolean = false, val local: Boolean = false)

private val AI_T = mapOf(
    "uz" to mapOf("sub" to "Menyu bo'yicha yordamchingiz",
        "hi" to "Bortga xush kelibsiz%s! ✈️ Men UNO AI — menyumiz bo'yicha yordamchingizman. Bugun qanday kayfiyatdasiz: to'yimli go'shtli taommi, yengil salatmi yoki shirinlik? Ayting, sizga mosini topib beraman.",
        "ph" to "Savolingizni yozing…", "chips" to "Nima tavsiya qilasiz?|Go'shtli taom|Yengil taom|Bolalar uchun|Shirinlik", "see" to "Menyuda ko'rish",
        "err" to "Hozir javob bera olmayapman. Birozdan keyin yana urinib ko'ring yoki +998 91 881 69 79 ga qo'ng'iroq qiling.",
        "busy" to "Juda ko'p savol bo'ldi — bir daqiqadan keyin davom etamiz 🙂"),
    "ru" to mapOf("sub" to "Ваш помощник по меню",
        "hi" to "Добро пожаловать на борт%s! ✈️ Я UNO AI — помогу с выбором из нашего меню. Какое сегодня настроение: что-нибудь сытное мясное, лёгкий салат или десерт? Расскажите — подберу подходящее.",
        "ph" to "Напишите вопрос…", "chips" to "Что посоветуете?|Мясное|Что-то лёгкое|Для детей|Десерт", "see" to "Показать в меню",
        "err" to "Сейчас не получается ответить. Попробуйте чуть позже или позвоните +998 91 881 69 79.",
        "busy" to "Слишком много вопросов — продолжим через минуту 🙂"),
    "en" to mapOf("sub" to "Your menu assistant",
        "hi" to "Welcome aboard%s! ✈️ I'm UNO AI, here to help you choose from our menu. What are you in the mood for: something hearty with meat, a light salad or a dessert? Tell me and I'll find the right dish.",
        "ph" to "Type your question…", "chips" to "What do you recommend?|Something with meat|Something light|For kids|Dessert", "see" to "Show in menu",
        "err" to "I can't answer right now. Please try again shortly or call +998 91 881 69 79.",
        "busy" to "Lots of questions at once — let's continue in a minute 🙂"),
)
private fun aiT(l: String, k: String) = (AI_T[l] ?: AI_T["uz"]!!)[k].orEmpty()

object AiChat {
    val msgs = mutableStateListOf<AiMsg>()
    var busy by mutableStateOf(false)
    private var model: String? = null
    private val models = listOf("gemini-flash-lite-latest", "gemini-flash-latest", "gemini-2.5-flash")
    private val dev: String get() {
        var v = Prefs.gdev
        if (v.isBlank()) { v = "g-" + System.currentTimeMillis().toString(36) + "-" + java.util.UUID.randomUUID().toString().take(8); Prefs.gdev = v }
        return v
    }
    fun greet(l: String) {
        if (msgs.isNotEmpty()) return
        val first = Prefs.name.trim().split(" ").firstOrNull().orEmpty()
        msgs.add(AiMsg(false, aiT(l, "hi").replace("%s", if (first.isBlank()) "" else ", $first"), local = true))
    }
    fun reset(l: String) { msgs.clear(); busy = false; greet(l) }

    suspend fun send(raw: String, l: String) {
        val text = raw.trim(); if (text.isEmpty() || busy) return
        msgs.add(AiMsg(true, text)); busy = true
        val hist = JSONArray(); var seen = false
        msgs.filter { !it.local && !it.err }.forEach { m -> if (m.user) seen = true; if (seen) hist.put(JSONObject().put("role", if (m.user) "user" else "model").put("text", m.text)) }
        val last = JSONArray(); for (i in maxOf(0, hist.length() - 14) until hist.length()) last.put(hist.get(i))
        val r = ask(last, l)
        if (r.second) msgs.add(AiMsg(false, r.first)) else msgs.add(AiMsg(false, aiT(l, r.first), err = true, local = true))
        busy = false
    }

    /** (text, true) or (error key, false) */
    private suspend fun ask(hist: JSONArray, l: String): Pair<String, Boolean> {
        val list = model?.let { m -> listOf(m) + models.filter { it != m } } ?: models
        for ((mi, m) in list.withIndex()) {
            val r = Net.rpc("uno_guest_ai_ask", JSONObject().put("p_device", dev).put("p_msgs", hist).put("p_lang", l).put("p_model", m))
            if (!r.ok) return (if (r.message.contains("rate_limited")) "busy" else "err") to false
            val id: Any = r.body.trim().trim('"').let { it.toLongOrNull() ?: it }
            val t0 = System.currentTimeMillis(); var next = false
            while (System.currentTimeMillis() - t0 < 45_000) {
                delay(900)
                val q = Net.rpc("uno_guest_ai_reply", JSONObject().put("p_id", id).put("p_device", dev))
                val v = if (q.ok) q.obj() else null
                if (v == null || v.optBoolean("pending")) continue
                if (v.optBoolean("ok")) { model = m; return v.optString("text") to true }
                if (v.optInt("status") == 429 && mi == list.size - 1) return "busy" to false
                next = true; break          // this model is gone or busy: try the next one
            }
            if (!next) return "err" to false
        }
        return "err" to false
    }
}

/** the answer's text without the [[dish-id]] markers, and the dishes they name */
private fun aiParse(t: String): Pair<String, List<String>> {
    val ids = mutableListOf<String>()
    var s = Regex("\\[\\[([^\\]\\s]{1,64})\\]\\]").replace(t) { if (it.groupValues[1] !in ids) ids.add(it.groupValues[1]); "" }
    s = s.replace("**", "").replace(Regex("(?m)^#+\\s*"), "").replace(Regex("[ \\t]+([.,!?])"), "$1").replace(Regex(" {2,}"), " ")
    return s.trim() to ids
}

/** chat colours: classic navy+gold, or the New Year look (pine green, red accents, gold chips, snow) — same as iPhone */
private object K {
    val xmas get() = Th.p.id == "yangiyil"
    val bgTop get() = if (xmas) Color(0xFF04110C) else Color(0xFF101A3A)
    val bgBot get() = if (xmas) Color(0xFF0D3020) else Color(0xFF070B1C)
    val accent get() = if (xmas) listOf(Color(0xFFFF6B74), Color(0xFFC8202F)) else listOf(Color(0xFFFFE08A), Color(0xFFFFC94D))
    val onAccent get() = if (xmas) Color(0xFFFFF8EC) else Color(0xFF1A1306)
    val ava get() = if (xmas) listOf(Color(0xFFFF9AA0), Color(0xFFE8414C), Color(0xFF8E1019)) else listOf(Color(0xFFFFF1C2), Color(0xFFFFC94D), Color(0xFFD99A22))
    val sub get() = if (xmas) Color(0xFFD8C9A8) else Color(0xFFA9B8D6)
    val bubble get() = if (xmas) Color(0x8C0B2A1C) else Color.White.copy(alpha = .08f)
    val bubbleLine get() = if (xmas) Color(0x4DF6E9D0) else Color.White.copy(alpha = .12f)
    val chip get() = if (xmas) Color(0x8C0B2A1C) else Color(0x14FFC94D)
    val chipLine get() = if (xmas) Color(0x80F3C55B) else Color(0x59FFC94D)
    val gold get() = if (xmas) Color(0xFFF3C55B) else Color(0xFFFFD67A)
    val row get() = if (xmas) Color(0x99041A10) else Color(0x73030714)
    val rowLine get() = if (xmas) Color(0x66F3C55B) else Color(0x59FFD678)
}

@Composable
fun AiChatScreen(onClose: () -> Unit) {
    val l = LocalLang.current
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    var input by remember { mutableStateOf("") }
    val state = rememberLazyListState()
    val all by Repo.dishes.collectAsState()
    LaunchedEffect(Unit) { AiChat.greet(l) }
    val count = AiChat.msgs.size + if (AiChat.busy) 1 else 0
    LaunchedEffect(count) { if (count > 0) state.animateScrollToItem(count - 1) }
    fun send(t: String) { input = ""; scope.launch { AiChat.send(t, l) } }
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(K.bgTop, K.bgBot)))
        .clickable(MutableInteractionSource(), null) { focus.clearFocus() }) {
        if (K.xmas) {
            Box(Modifier.fillMaxSize().background(Brush.radialGradient(listOf(Color(0x30E8414C), Color.Transparent), center = androidx.compose.ui.geometry.Offset(120f, 160f), radius = 1000f)))
            Box(Modifier.fillMaxSize().background(Brush.radialGradient(listOf(Color(0x26F3C55B), Color.Transparent), center = androidx.compose.ui.geometry.Offset(980f, 560f), radius = 900f)))
            PageSnow()
        }
        Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
            Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(42.dp).clip(CircleShape).background(Brush.radialGradient(K.ava)), contentAlignment = Alignment.Center) {
                    Text("✦", color = K.onAccent, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text("UNO AI", color = Color.White, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, fontSize = 18.sp)
                    Text(aiT(l, "sub"), color = K.sub, fontFamily = Manr, fontSize = 12.5.sp)
                }
                if (AiChat.msgs.any { it.user }) { RoundBtn("↺") { AiChat.reset(l) }; Spacer(Modifier.width(8.dp)) }
                RoundBtn("✕") { focus.clearFocus(); onClose() }
            }
            Box(Modifier.fillMaxWidth().height(1.dp).background(Color.White.copy(alpha = .1f)))
            LazyColumn(Modifier.weight(1f).fillMaxWidth(), state = state, contentPadding = PaddingValues(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                items(AiChat.msgs) { m -> Bubble(m, all, l) }
                if (AiChat.busy) item { Typing() }
            }
            if (AiChat.msgs.count { it.user } < 2 && !AiChat.busy) {
                LazyRow(Modifier.fillMaxWidth().padding(vertical = 8.dp), contentPadding = PaddingValues(horizontal = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(aiT(l, "chips").split("|")) { c ->
                        Box(Modifier.height(36.dp).clip(RoundedCornerShape(18.dp)).background(K.chip).border(1.dp, K.chipLine, RoundedCornerShape(18.dp))
                            .clickable { send(c) }.padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
                            Text(c, color = K.gold, fontFamily = Manr, fontWeight = FontWeight.SemiBold, fontSize = 13.5.sp)
                        }
                    }
                }
            }
            Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 6.dp, bottom = 10.dp), verticalAlignment = Alignment.Bottom) {
                Box(Modifier.weight(1f).heightIn(min = 46.dp, max = 110.dp).clip(RoundedCornerShape(23.dp)).background(Color.White.copy(alpha = .07f))
                    .border(1.dp, Color.White.copy(alpha = .16f), RoundedCornerShape(23.dp)).padding(horizontal = 16.dp, vertical = 12.dp)) {
                    if (input.isEmpty()) Text(aiT(l, "ph"), color = Color.White.copy(alpha = .45f), fontFamily = Manr, fontSize = 16.sp)
                    BasicTextField(input, { input = it.take(500) }, Modifier.fillMaxWidth(), textStyle = TextStyle(color = Color.White, fontFamily = Manr, fontSize = 16.sp),
                        cursorBrush = SolidColor(K.gold), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                        keyboardActions = KeyboardActions(onSend = { if (input.isNotBlank() && !AiChat.busy) send(input) }))
                }
                Spacer(Modifier.width(10.dp))
                val can = input.isNotBlank() && !AiChat.busy
                Box(Modifier.size(46.dp).clip(CircleShape).background(Brush.verticalGradient(K.accent))
                    .clickable(enabled = can) { send(input) }, contentAlignment = Alignment.Center) {
                    Text("↑", color = K.onAccent.copy(alpha = if (can) 1f else .45f), fontSize = 22.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}

@Composable
private fun RoundBtn(s: String, onClick: () -> Unit) {
    Box(Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = .07f)).border(1.dp, Color.White.copy(alpha = .18f), CircleShape).clickable(onClick = onClick),
        contentAlignment = Alignment.Center) { Text(s, color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold) }
}

@Composable
private fun Bubble(m: AiMsg, all: List<uz.uno.airways.data.Dish>, l: String) {
    if (m.user) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            Spacer(Modifier.width(50.dp))
            Text(m.text, color = K.onAccent, fontFamily = Manr, fontSize = 15.sp, lineHeight = 21.sp,
                modifier = Modifier.clip(RoundedCornerShape(18.dp, 18.dp, 6.dp, 18.dp)).background(Brush.verticalGradient(K.accent)).padding(horizontal = 13.dp, vertical = 10.dp))
        }
    } else {
        val (txt, ids) = aiParse(m.text)
        val shape = RoundedCornerShape(18.dp, 18.dp, 18.dp, 6.dp)
        Row(Modifier.fillMaxWidth()) {
            Column(Modifier.weight(1f, fill = false).clip(shape).background(K.bubble)
                .border(1.dp, if (m.err) Color(0x73FF7878) else K.bubbleLine, shape).padding(horizontal = 13.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (txt.isNotEmpty()) Text(txt, color = if (m.err) Color(0xFFFFC2C2) else Color.White, fontFamily = Manr, fontSize = 15.sp, lineHeight = 21.sp)
                ids.forEach { id -> all.find { it.id == id }?.let { DishRow(it, l) } }
            }
            Spacer(Modifier.width(30.dp))
        }
    }
}

/** a dish the AI suggests: tap → the chat closes and the dish opens in the menu */
@Composable
private fun DishRow(d: uz.uno.airways.data.Dish, l: String) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(K.row).border(1.dp, K.rowLine, RoundedCornerShape(14.dp))
        .clickable { Sfx.play("dish"); AppNav.aiOpen = false; AppNav.tab = 0; AppNav.goDish = d.id }.padding(7.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(54.dp).clip(RoundedCornerShape(11.dp)).background(Color.White.copy(alpha = .08f))) {
            if (d.imgId.isNotBlank()) AsyncImage(Repo.media(d.imgId), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(d.name(l), color = Color.White, fontFamily = Manr, fontWeight = FontWeight.Bold, fontSize = 14.5.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(fmtL(d.price, l), color = K.gold, fontFamily = Manr, fontWeight = FontWeight.Bold, fontSize = 13.5.sp)
        }
        Text(aiT(l, "see") + " ›", color = K.sub, fontFamily = Manr, fontWeight = FontWeight.SemiBold, fontSize = 12.sp, maxLines = 1)
    }
}

@Composable
private fun Typing() {
    val inf = rememberInfiniteTransition(label = "typing")
    val t by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(1100, easing = LinearEasing)), label = "t")
    Row(Modifier.clip(RoundedCornerShape(18.dp)).background(K.bubble).padding(horizontal = 14.dp, vertical = 13.dp), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        repeat(3) { i ->
            val lift = maxOf(0f, kotlin.math.sin((t * 2 * Math.PI - i * .6).toFloat()))
            Box(Modifier.offset(y = (-4 * lift).dp).size(7.dp).clip(CircleShape).background(Color.White.copy(alpha = .75f)))
        }
    }
}
