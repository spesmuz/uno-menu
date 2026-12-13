package uz.uno.airways.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import uz.uno.airways.data.*
import kotlin.math.abs

/** dish detail (as on the web): a square photo/video with arrows to the neighbouring dishes, and under it (beside it on a wide screen)
 *  the facts, add button and reviews in a glass card that scrolls. The page follows the finger when swiping to the next dish. */
@Composable
fun DishDetail(dishes: List<Dish>, index: Int, settings: Settings, st: MenuState, sharedDevice: Boolean, onClose: () -> Unit, onStep: (Int) -> Unit, insB: Dp = 0.dp) {
    val g = LocalGeo.current
    val n = dishes.size
    if (n == 0) return
    val d = dishes[index.mod(n)]
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val player = remember { DetailPlayer.get(ctx) }
    // stopped before its surface goes away (a stopped player lets go of the surface at once — no freeze on closing)
    DisposableEffect(Unit) { onDispose { player.stop(); player.clearMediaItems(); player.volume = 0f } }
    val closeNow: () -> Unit = { player.stop(); player.clearMediaItems(); onClose() }
    var shown by remember(d.id) { mutableStateOf(false) }
    var sound by remember(d.id) { mutableStateOf(false) }
    LaunchedEffect(d.id) { player.stop(); player.clearMediaItems(); if (d.videoId.isNotBlank()) { delay(250); player.playUrl(Repo.media(d.videoId, video = true)) } }
    LaunchedEffect(sound) { player.volume = if (sound) 1f else 0f }
    val pad = when { g.phone -> 16; g.portrait -> 26; else -> 30 }
    val scope = rememberCoroutineScope()
    val wPx = with(LocalDensity.current) { LocalConfiguration.current.screenWidthDp.dp.toPx() }
    val off = remember { Animatable(0f) }
    var busy by remember { mutableStateOf(false) }
    val step by rememberUpdatedState(onStep)
    /* the page leaves to one side and the next dish comes in from the other */
    fun slide(dir: Int) {
        if (busy || n < 2) return
        busy = true
        scope.launch {
            off.animateTo(-dir * wPx, tween(160))
            player.stop(); player.clearMediaItems()
            step(dir)
            off.snapTo(dir * wPx * .6f)
            off.animateTo(0f, spring(dampingRatio = .88f, stiffness = 420f))
            busy = false
        }
    }
    val classic = Th.p.id == "classic"
    val media: @Composable (Modifier) -> Unit = { m ->
        val shape = RoundedCornerShape(20.u())
        Box((if (Repo.tabletMode) m else m.shadow(24.u(), shape)).clip(shape)
            .background(Brush.radialGradient(0f to Color(0xFF4A311A), .55f to Color(0xFF1B130D), .85f to Color(0xFF0B0908)))
            .border(1.dp, if (classic) C.gold.copy(alpha = .4f) else Color.White.copy(alpha = .4f), shape)) {
            if (d.imgId.isNotBlank()) AsyncImage(Repo.media(d.imgId), d.name(LocalLang.current), Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            // fades in, but leaves at once: no ghost of the previous dish over the next one
            val va by androidx.compose.animation.core.animateFloatAsState(if (shown) 1f else 0f, if (shown) tween(600) else snap(), label = "va")
            if (d.videoId.isNotBlank()) VideoSurface(player, Modifier.fillMaxSize().graphicsLayer { alpha = va }) { shown = true }
            if (n > 1) {
                val ab = if (g.phone) 38 else 48
                Arrow(Ic.chevL, ab, Modifier.align(Alignment.CenterStart).padding(start = 16.u())) { slide(-1) }
                Arrow(Ic.chevR, ab, Modifier.align(Alignment.CenterEnd).padding(end = 16.u())) { slide(1) }
            }
            if (d.videoId.isNotBlank() && !Repo.videoSilent(d.videoId) && shown) {
                Row(Modifier.align(Alignment.BottomStart).padding(18.u()).height(40.u()).clip(RoundedCornerShape(20.u()))
                    .background(if (sound) C.gold else Color(0xB30E0F12)).border(1.dp, if (sound) C.gold else Color(0x33FFFFFF), RoundedCornerShape(20.u()))
                    .clickable { sound = !sound }.padding(horizontal = 14.u()), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Ic.sound, null, tint = if (sound) C.dark else C.text, modifier = Modifier.size(18.u())); Spacer(Modifier.width(8.u()))
                    Text(t("sound"), color = if (sound) C.dark else C.text, fontWeight = FontWeight.Bold, fontSize = 13.fu(), fontFamily = Manr)
                }
            }
        }
    }
    val infoCard: @Composable (Modifier) -> Unit = { m ->
        val shape = RoundedCornerShape(20.u())
        Column(m.shadow(20.u(), shape).clip(shape)
            .background(Color(0x4D0C183A))
            .background(Brush.linearGradient(0f to Color.White.copy(alpha = .16f), .4f to Color.White.copy(alpha = .04f), 1f to Color.White.copy(alpha = .09f)))
            .border(1.dp, Color.White.copy(alpha = .35f), shape)
            .verticalScroll(rememberScrollState())
            .padding(start = 20.u(), end = 20.u(), top = 20.u(), bottom = 18.u()),
            verticalArrangement = Arrangement.spacedBy(12.u())) {
            if (Th.p.id == "boarding") {
                Text("UNO AIRWAYS · BOARDING PASS · GATE F-30", color = Color.White.copy(alpha = .6f), fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace,
                    fontWeight = FontWeight.Bold, fontSize = 10.5f.fu(), letterSpacing = .12.em, maxLines = 1)
                androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(2.dp)) {
                    drawLine(Color.White.copy(alpha = .35f), androidx.compose.ui.geometry.Offset(0f, size.height / 2), androidx.compose.ui.geometry.Offset(size.width, size.height / 2),
                        strokeWidth = 1.5.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(10f, 8f)))
                }
            }
            Info(d, settings, st, sharedDevice)
        }
    }
    /* New Year: the dish page stands on the same winter sky as the menu (dimmed a little so the text reads), not on a plain colour */
    val ny = Th.p.id == "yangiyil"
    if (ny) Box(Modifier.fillMaxSize().zIndex(449f).background(Color.Black)) {
        ThemeBackdrop(moving0 = true, modifier = Modifier.fillMaxSize())
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = .30f)))
    }
    Box(Modifier.fillMaxSize().zIndex(450f).background(if (ny) Color.Transparent else Color.Black).background(if (ny) Color.Transparent else C.detailBg)   // solid: nothing of the menu shows through
        .pointerInput(index) {
            // sideways swipe: the page follows the finger; far enough (or a flick) goes to the next / previous dish
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                var dx = 0f; var dy = 0f; var lock = 0
                val vt = androidx.compose.ui.input.pointer.util.VelocityTracker()
                while (true) {
                    val ev = awaitPointerEvent()
                    val c = ev.changes.firstOrNull { it.id == down.id } ?: break
                    vt.addPosition(c.uptimeMillis, c.position)
                    dx = c.position.x - down.position.x; dy = c.position.y - down.position.y
                    if (lock == 0 && (abs(dx) > 12 * density || abs(dy) > 12 * density)) lock = if (abs(dx) > abs(dy) * 1.2f) 1 else -1
                    if (lock == 1 && !busy && n > 1) { c.consume(); scope.launch { off.snapTo(dx) } }
                    if (!c.pressed) break
                }
                if (lock == 1 && !busy && n > 1) {
                    val v = vt.calculateVelocity().x
                    if (abs(dx) > wPx * .22f || abs(v) > 1400f) slide(if (dx < 0) 1 else -1)
                    else scope.launch { off.animateTo(0f, spring(dampingRatio = .85f, stiffness = 500f)) }
                }
            }
        }
        .pointerInput(Unit) { detectTapGestures { } }
        .padding(horizontal = (if (g.phone || g.portrait) pad else 34).u(), vertical = pad.u())) {
        // a fresh page per dish: scrolled to the top, no text blending into the next
        key(d.id) {
            val a = 1f - (abs(off.value) / wPx * .6f).coerceAtMost(.45f)
            Box(Modifier.fillMaxSize().padding(bottom = insB).graphicsLayer { translationX = off.value; alpha = a }) {
                if (!g.portrait) {
                    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(18.u())) {
                        media(Modifier.fillMaxHeight().aspectRatio(1f))
                        infoCard(Modifier.weight(1f).fillMaxHeight())
                    }
                } else {
                    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy((if (g.phone) 14 else 20).u())) {
                        media(Modifier.fillMaxWidth().aspectRatio(1f))
                        infoCard(Modifier.weight(1f).fillMaxWidth())
                    }
                }
            }
        }
        Box(Modifier.align(Alignment.TopEnd).padding(top = (if (g.phone) 8 else if (g.portrait) 12 else 8).u(), end = (if (g.phone) 8 else if (g.portrait) 14 else 8).u())
            .size(48.u()).clip(CircleShape).background(C.chip).border(1.dp, C.line, CircleShape).clickable(onClick = closeNow), contentAlignment = Alignment.Center) {
            Icon(Ic.x, null, tint = C.text, modifier = Modifier.size(16.u()))
        }
    }
}

@Composable
private fun ColumnScope.Info(d: Dish, settings: Settings, st: MenuState, sharedDevice: Boolean) {
    val g = LocalGeo.current
    val l = LocalLang.current
    settings.cats.find { it.id == d.cat }?.let { Text(it.name(l).uppercase(), color = C.gold, fontWeight = FontWeight.ExtraBold, fontSize = 12.fu(), letterSpacing = .14.em, fontFamily = Manr) }
    Text(d.name(l).uppercase(), color = C.text, fontFamily = Mont, fontWeight = FontWeight.ExtraBold, fontSize = (if (g.phone) 26 else if (g.portrait) 30 else 34).fu(),
        lineHeight = (if (g.phone) 29 else if (g.portrait) 33 else 37).fu())
    Text(fmtL(d.price, l), color = C.price, fontWeight = FontWeight.ExtraBold, fontSize = 28.fu(), fontFamily = if (Th.p.mono) androidx.compose.ui.text.font.FontFamily.Monospace else Manr)
    if (d.desc(l).isNotBlank()) Text(d.desc(l), color = Color(0xFFD6D0C6), fontSize = 16.fu(), lineHeight = 25.fu(), fontFamily = Manr)
    if (d.ingr(l).isNotBlank()) {
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.u())).background(C.chip).border(1.dp, C.line, RoundedCornerShape(16.u())).padding(horizontal = 16.u(), vertical = 14.u())) {
            Small(t("ingr")); Text(d.ingr(l), color = Color(0xFFE6E0D6), fontSize = 14.fu(), lineHeight = 22.fu(), fontFamily = Manr)
        }
    }
    @OptIn(ExperimentalLayoutApi::class)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(10.u()), verticalArrangement = Arrangement.spacedBy(10.u())) {
        if (d.kcal > 0) Fact(t("cal") + if (d.kcalEst) " · " + t("approx") else "", (if (d.kcalEst) "≈ " else "") + num(d.kcal.toLong()) + " " + t("kcal"), gold = true)
        if (d.weight.isNotBlank()) Fact(t("weight"), d.weight)
        if (d.time > 0) Fact(t("time"), "${d.time} " + t("min"))
        val mac = listOf("prot" to d.prot, "fat" to d.fat, "carb" to d.carb).filter { it.second > 0 }
        if (mac.isNotEmpty()) Row(Modifier.clip(RoundedCornerShape(14.u())).background(C.chip).border(1.dp, C.line, RoundedCornerShape(14.u())).padding(horizontal = 16.u(), vertical = 12.u()),
            horizontalArrangement = Arrangement.spacedBy(18.u())) {
            mac.forEach { (k, v) -> Column { Small(t(k), 4); Text("$v " + t("g"), color = C.text, fontWeight = FontWeight.Bold, fontSize = 17.fu(), fontFamily = Manr) } }
        }
    }
    Box(Modifier.testTag("add_detail").padding(top = 4.u())) { Step(d, st, big = true) }
    ReviewsSection(d, sharedDevice)
}

@Composable
private fun Small(text: String, bottom: Int = 6) {
    Text(text.uppercase(), Modifier.padding(bottom = bottom.u()), color = C.muted, fontWeight = FontWeight.ExtraBold, fontSize = 11.fu(), letterSpacing = .1.em, fontFamily = Manr)
}

@Composable
private fun Fact(label: String, value: String, gold: Boolean = false) {
    Column(Modifier.widthIn(min = 130.u()).clip(RoundedCornerShape(14.u())).background(C.chip).border(1.dp, if (gold) C.gold.copy(alpha = .45f) else C.line, RoundedCornerShape(14.u()))
        .padding(horizontal = 16.u(), vertical = 12.u())) {
        Small(label); Text(value, color = if (gold) C.gold else C.text, fontWeight = FontWeight.Bold, fontSize = 17.fu(), fontFamily = Manr)
    }
}

/* ---- ratings and reviews (rvSectionHTML) ---- */
@Composable
private fun ReviewsSection(d: Dish, shared: Boolean) {
    val l = LocalLang.current
    val scope = rememberCoroutineScope()
    val sum = Reviews.sums[d.id]
    val list = Reviews.lists[d.id]
    val mine = list?.mine
    var pick by remember(d.id) { mutableIntStateOf(0) }
    val stars = if (pick > 0) pick else mine?.stars ?: 0
    var name by remember(d.id, mine) { mutableStateOf(mine?.name ?: if (shared) "" else Prefs.name.ifBlank { Prefs.rvName }) }
    var text by remember(d.id, mine) { mutableStateOf(mine?.comment ?: "") }
    var msg by remember(d.id) { mutableStateOf<Pair<String, Boolean>?>(null) }
    var busy by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf<Long?>(null) }
    var blocked by remember { mutableStateOf(Prefs.rvBlocked) }
    var reported by remember { mutableStateOf(Prefs.rvReported) }
    LaunchedEffect(d.id) { Reviews.load(d.id, shared) }
    Column(Modifier.fillMaxWidth().padding(top = 4.u())) {
        Box(Modifier.fillMaxWidth().height(1.dp).background(C.line))
        Spacer(Modifier.height(16.u()))
        Column(verticalArrangement = Arrangement.spacedBy(12.u())) {
            Column {
                Cap(t("rvTitle"))
                if (sum != null && sum.cnt > 0) Row(Modifier.padding(top = 6.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.u())) {
                    Text(String.format(java.util.Locale.US, "%.1f", sum.avg), color = C.text, fontWeight = FontWeight.ExtraBold, fontSize = 30.fu(), fontFamily = Manr)
                    Stars(sum.avg, 17)
                    Text("${sum.cnt} " + t("rvCount"), color = C.muted, fontSize = 13.fu(), fontFamily = Manr)
                } else Text(t("rvNone"), Modifier.padding(top = 6.u()), color = C.muted, fontSize = 14.fu(), fontFamily = Manr)
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Cap(t(if (mine != null) "rvMine" else "rvRate"), Modifier.weight(1f))
                Row(horizontalArrangement = Arrangement.spacedBy(6.u())) {
                    for (i in 1..5) {
                        val on = i <= stars
                        Box(Modifier.size(42.u()).clip(RoundedCornerShape(13.u())).background(if (on) C.gold.copy(alpha = .12f) else Color(0x0AFFFFFF))
                            .border(1.dp, if (on) C.gold.copy(alpha = .55f) else C.line, RoundedCornerShape(13.u())).clickable { Sfx.play("select"); pick = i }, contentAlignment = Alignment.Center) {
                            Icon(Ic.star, null, tint = if (on) C.gold else Color(0x38FFFFFF), modifier = Modifier.size(22.u()))
                        }
                    }
                }
            }
            if (stars > 0) Column(verticalArrangement = Arrangement.spacedBy(8.u())) {
                RvInput(name, { name = it }, t("rvName"), 1)
                RvInput(text, { text = it }, t("rvText"), 3)
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) {
                    Box(Modifier.height(44.u()).clip(RoundedCornerShape(22.u())).background(C.gold.copy(alpha = if (busy) .55f else 1f)).clickable(enabled = !busy) {
                        busy = true
                        scope.launch {
                            val e = Reviews.send(d.id, stars, name, text, l, shared)
                            busy = false
                            if (e.isEmpty()) { pick = 0; msg = tr(l, "rvThanks") to false; Reviews.load(d.id, shared) } else msg = tr(l, e) to true
                        }
                    }.padding(horizontal = 22.u()), contentAlignment = Alignment.Center) {
                        Text(t(if (mine != null) "rvUpd" else "rvSend"), color = C.dark, fontWeight = FontWeight.ExtraBold, fontSize = 14.fu(), fontFamily = Manr)
                    }
                }
            }
            msg?.let { (m, err) -> Text(m, color = if (err) Color(0xFFFF8F8F) else C.gold2, fontSize = 13.fu(), fontFamily = Manr) }
            if (list == null) Text(t("rvLoading"), color = C.muted, fontSize = 13.fu(), fontFamily = Manr)
            else {
                val items = listOfNotNull(mine?.takeIf { it.comment.isNotBlank() }) + list.items.filter { it.author !in blocked && it.id.toString() !in reported }
                items.forEach { r ->
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(15.u())).background(Color(0x0AFFFFFF))
                        .border(1.dp, if (r.mine) C.gold.copy(alpha = .35f) else C.line, RoundedCornerShape(15.u())).padding(horizontal = 13.u(), vertical = 11.u())) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.u())) {
                            Text(if (r.mine) t("rvMine") else r.name.ifBlank { t("rvGuest") }, color = C.text, fontWeight = FontWeight.Bold, fontSize = 14.fu(), fontFamily = Manr)
                            Stars(r.stars.toDouble(), 12)
                            Spacer(Modifier.weight(1f))
                            Text(dmy(r.at), color = C.muted, fontSize = 12.fu(), fontFamily = Manr)
                            if (!r.mine && !shared) Box(Modifier.size(30.u(), 26.u()).clip(RoundedCornerShape(9.u())).border(1.dp, C.line, RoundedCornerShape(9.u()))
                                .clickable { menu = if (menu == r.id) null else r.id }, contentAlignment = Alignment.Center) { Text("⋯", color = C.muted, fontSize = 16.fu()) }
                        }
                        if (r.comment.isNotBlank()) Text(r.comment, Modifier.padding(top = 6.u()), color = C.text.copy(alpha = .9f), fontSize = 14.fu(), lineHeight = 20.fu(), fontFamily = Manr)
                        if (menu == r.id) Row(Modifier.padding(top = 9.u()), horizontalArrangement = Arrangement.spacedBy(6.u())) {
                            RvAct("⚑ " + t("rvReport")) { reported = reported + r.id.toString(); Prefs.rvReported = reported; menu = null; scope.launch { Reviews.report(r.id) }; msg = tr(l, "rvReported") to false }
                            if (r.author.isNotBlank()) RvAct("⛔ " + t("rvBlock")) { blocked = blocked + r.author; Prefs.rvBlocked = blocked; menu = null; msg = tr(l, "rvBlocked") to false }
                            RvAct(t("rvCancel")) { menu = null }
                        }
                    }
                }
                if (list.more) Box(Modifier.align(Alignment.CenterHorizontally).height(38.u()).clip(RoundedCornerShape(19.u())).border(1.dp, C.line, RoundedCornerShape(19.u()))
                    .clickable { scope.launch { Reviews.load(d.id, shared, more = true) } }.padding(horizontal = 18.u()), contentAlignment = Alignment.Center) {
                    Text(t("rvMore"), color = C.text, fontWeight = FontWeight.Bold, fontSize = 13.fu(), fontFamily = Manr)
                }
            }
        }
    }
}

@Composable private fun Cap(text: String, modifier: Modifier = Modifier) =
    Text(text.uppercase(), modifier, color = C.muted, fontWeight = FontWeight.ExtraBold, fontSize = 11.fu(), letterSpacing = .1.em, fontFamily = Manr)

@Composable
fun Stars(v: Double, size: Int) {
    Box {
        Row { repeat(5) { Icon(Ic.star, null, tint = Color(0x29FFFFFF), modifier = Modifier.size(size.u())) } }
        val frac = (v / 5.0).coerceIn(0.0, 1.0).toFloat()
        Box(Modifier.width((size * 5 * frac).u()).clipToBounds()) {
            Row(Modifier.wrapContentWidth(Alignment.Start, unbounded = true)) { repeat(5) { Icon(Ic.star, null, tint = C.gold, modifier = Modifier.size(size.u())) } }
        }
    }
}

@Composable
private fun RvInput(v: String, onV: (String) -> Unit, ph: String, lines: Int) {
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(13.u())).background(Color(0x0DFFFFFF)).border(1.dp, C.line, RoundedCornerShape(13.u())).padding(horizontal = 13.u(), vertical = 11.u())) {
        if (v.isEmpty()) Text(ph, color = C.muted, fontSize = 16.fu(), fontFamily = Manr)
        BasicTextField(v, { if (it.length <= (if (lines == 1) 40 else 500)) onV(it) }, singleLine = lines == 1, minLines = lines, textStyle = TextStyle(color = C.text, fontSize = 16.fu(), fontFamily = Manr),
            cursorBrush = SolidColor(C.gold), modifier = Modifier.fillMaxWidth())
    }
}

@Composable
private fun RvAct(text: String, onClick: () -> Unit) {
    Box(Modifier.clip(RoundedCornerShape(10.u())).background(Color(0x0FFFFFFF)).border(1.dp, C.line, RoundedCornerShape(10.u())).clickable(onClick = onClick).padding(horizontal = 11.u(), vertical = 7.u())) {
        Text(text, color = C.text, fontSize = 13.fu(), fontFamily = Manr)
    }
}
