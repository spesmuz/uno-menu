package uz.uno.airways.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import uz.uno.airways.R
import uz.uno.airways.data.*
import kotlin.math.abs
import kotlin.math.roundToInt

/** the menu screen, drawn like the web menu's stage (header · coverflow carousel · dots · AI · languages) */
@Composable
fun MenuScreen(lang: LangState, table: String, kiosk: Boolean, insB: Dp, onAdmin: () -> Unit, onAi: () -> Unit) {
    val dens = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val geo = remember(maxWidth, maxHeight, dens.fontScale) { Geo.of(maxWidth.value, maxHeight.value, dens.fontScale) }
        CompositionLocalProvider(LocalGeo provides geo) { MenuStage(lang, table, kiosk, insB, onAdmin, onAi) }
    }
}

@Composable
private fun MenuStage(lang: LangState, table: String, kiosk: Boolean, insB: Dp, onAdmin: () -> Unit, onAi: () -> Unit) {
    val g = LocalGeo.current
    val l = LocalLang.current
    val settings by Repo.settings.collectAsState()
    val all by Repo.dishes.collectAsState()
    val loaded by Repo.loaded.collectAsState()
    val cats = settings.cats
    // every dish on the menu (the cart, the bill and the calls count all of them) …
    val allDishes = remember(all, cats) { Repo.ordered(all, cats).filter { d -> cats.any { it.id == d.cat } } }
    // … and the ones on screen: the food menu, or the «Alco» menu (button under the categories)
    val hasAlco = remember(allDishes, cats) { allDishes.any { d -> cats.firstOrNull { it.id == d.cat }?.alco == true } }
    val hasDrink = remember(allDishes, cats) { allDishes.any { d -> cats.firstOrNull { it.id == d.cat }?.drink == true } }
    // "" = the food menu, "alco" = «Alco», "drink" = «Ichimliklar» (two buttons under the categories)
    var modeOn by rememberSaveable { mutableStateOf("") }
    // on its side (phone or tablet) «Alco» floats under the header instead of taking a row, so the card keeps its height
    val floatAlco = LocalGeo.current.kind == Geo.Kind.PHONE_L || LocalGeo.current.kind == Geo.Kind.LAND
    val mode = when (modeOn) { "alco" -> if (hasAlco) "alco" else ""; "drink" -> if (hasDrink) "drink" else ""; else -> "" }
    val alco = mode.isNotEmpty()   // a drinks menu (Alco or Ichimliklar): the tabs are the sub-sections
    val dishes = remember(allDishes, cats, mode) { allDishes.filter { d -> (cats.firstOrNull { it.id == d.cat }?.kind ?: "") == mode } }
    val anyMode = hasAlco || hasDrink
    /* Alco menu: the tabs are the sub-sections themselves (Vinolar, Viskilar…), not «Spirtli ichimliklar».
       Key "cat::sub" = one sub-section, "cat::" = that category's drinks with no sub-section, otherwise the category id */
    val usedSubs = remember(dishes, cats, mode) { if (!alco) emptyMap() else cats.associate { c -> c.id to c.subs.filter { s -> dishes.any { it.cat == c.id && it.sub == s.id } } } }
    fun keyOf(d: Dish): String {
        val us = usedSubs[d.cat].orEmpty(); if (!alco || us.isEmpty()) return d.cat
        return if (us.any { it.id == d.sub }) d.cat + "::" + d.sub else d.cat + "::"
    }
    val seq = remember(dishes, cats, mode) {
        if (!alco) cats.filter { c -> dishes.any { it.cat == c.id } }
        else dishes.map { keyOf(it) }.distinct().mapNotNull { k ->
            val parts = k.split("::"); val c = cats.firstOrNull { it.id == parts[0] } ?: return@mapNotNull null
            val s = if (parts.size == 2 && parts[1].isNotEmpty()) c.subs.firstOrNull { it.id == parts[1] } else null
            if (s != null) Cat(k, s.label, s.labelRu, s.labelEn) else Cat(k, c.label, c.labelRu, c.labelEn)
        }
    }
    val scope = rememberCoroutineScope()
    val st = remember { MenuState(scope) }
    val pos = remember { Animatable(0f) }
    val n = dishes.size
    // only the card index is watched here (not every animation frame): the header, tabs and the rest of the screen
    // were recomposed 60–90 times a second while a card slid, which is what made tablets stutter
    val centerIdx by remember(pos) { derivedStateOf { pos.value.roundToInt() } }
    val center = if (n == 0) null else dishes[centerIdx.mod(n)]
    val canCall = table.isNotBlank() && settings.callsOn
    // restaurant tablets: a new table picked on unlock (ui/ZonePick.kt)
    var lastTable by remember { mutableStateOf(table) }
    LaunchedEffect(table) { if (table != lastTable) { lastTable = table; st.resetCalls() } }
    TablePick.toast?.let { m -> LaunchedEffect(m) { st.toast(m); TablePick.toast = null } }
    var searchOpen by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var detail by remember { mutableStateOf<Int?>(null) }        // index of the dish shown in the detail view
    var cartOpen by remember { mutableStateOf(false) }

    LaunchedEffect(center?.id, detail) { if (detail == null) st.center(center?.id) }
    LaunchedEffect(Unit) { Reviews.loadSums() }
    LaunchedEffect(detail) { AppLife.detailOpen = detail != null }
    DisposableEffect(Unit) { onDispose { st.center(null); st.flush() } }

    fun goTo(i: Int, animate: Boolean = true) { scope.launch { AppLife.slides++
        try { if (animate) pos.animateTo(i.toFloat(), spring(.78f, 260f)) else pos.snapTo(i.toFloat()) } finally { AppLife.slides--; AppLife.swiping = false } } }
    fun step(dir: Int) { Sfx.play("swipe"); goTo(pos.value.roundToInt() + dir) }
    fun pickCat(id: String) {
        val i = dishes.indexOfFirst { keyOf(it) == id }; if (i < 0) return
        Sfx.play("tick"); val cur = pos.value.roundToInt(); goTo(cur - cur.mod(n) + i, animate = false)
    }
    fun openDetail(i: Int) { detail = i; dishes.getOrNull(i.mod(n))?.let { st.opened(it.id) } }
    /* a dish picked in the AI chat: bring it to the middle and open it */
    LaunchedEffect(AppNav.goDish, mode) {
        val id = AppNav.goDish ?: return@LaunchedEffect
        val gi = dishes.indexOfFirst { it.id == id }
        if (gi < 0) {
            // the dish lives in the other menu (a drink while the food is shown, or the other way round): switch, then come back here
            val d = allDishes.firstOrNull { it.id == id }
            val k = d?.let { x -> cats.firstOrNull { it.id == x.cat }?.kind } ?: ""
            if (d != null && k != mode) { modeOn = k; return@LaunchedEffect }
            AppNav.goDish = null; return@LaunchedEffect
        }
        AppNav.goDish = null
        if (n == 0) return@LaunchedEffect
        searchOpen = false; query = ""; cartOpen = false; detail = null
        val cur = pos.value.roundToInt(); val target = cur - cur.mod(n) + gi
        pos.snapTo(target.toFloat()); delay(250); openDetail(target)
    }

    val pad = if (g.phone) PaddingValues(start = 14.u(), end = 14.u(), top = 12.u()) else PaddingValues(start = 32.u(), end = 32.u(), top = 22.u())
    val bottomPad = (if (g.kind == Geo.Kind.PHONE_L) 22 else if (g.kind == Geo.Kind.LAND) 34 else if (g.phone) 54 else 66).u() + insB   // on its side the card takes the room down to the dots
    Box(Modifier.fillMaxSize()) {
        ThemeBackdrop(moving0 = AppNav.tab == 0 && detail == null && !cartOpen)
        Column(Modifier.fillMaxSize().padding(pad).padding(bottom = bottomPad), verticalArrangement = Arrangement.spacedBy((if (g.phone) 10 else 14).u())) {
            Header(settings, seq, center?.let { keyOf(it) }, searchOpen, query, { query = it }, st.count(allDishes), st.subtotal(allDishes), canCall, st.calls["waiter"] != null,
                onCat = ::pickCat, onSearch = { searchOpen = true; query = "" }, onSearchClose = { searchOpen = false; query = "" },
                onWaiter = { st.send("waiter", table, allDishes, settings.service, l) }, onCart = { Sfx.play("tick"); cartOpen = true }, onAdmin = onAdmin)
            // sub-sections of the current category (Viskilar, Pivalar…): a second row; tapping one jumps to its first dish
            val curCatObj = cats.firstOrNull { it.id == center?.cat }
            val subsNow = remember(curCatObj, dishes) { curCatObj?.subs?.filter { s -> dishes.any { it.cat == curCatObj.id && it.sub == s.id } } ?: emptyList() }
            if (!searchOpen && ((subsNow.isNotEmpty() && !alco) || (anyMode && !floatAlco))) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.u())) {
                // «Ichimliklar» on the left, «Alco» stays on the right
                if (hasDrink && !floatAlco) ModeBtn(mode, "drink") { m -> Sfx.play("tick"); detail = null; modeOn = if (mode == m) "" else m; scope.launch { pos.snapTo(0f) } }
                Box(Modifier.weight(1f)) {
                    if (subsNow.isNotEmpty() && !alco) SubTabs(subsNow, center?.sub) { sid ->
                        val i = dishes.indexOfFirst { it.cat == curCatObj?.id && it.sub == sid }
                        if (i >= 0 && n > 0) { Sfx.play("tick"); val cur = pos.value.roundToInt(); goTo(cur - cur.mod(n) + i) }
                    }
                }
                if (hasAlco && !floatAlco) ModeBtn(mode, "alco") { m ->
                    Sfx.play("tick"); detail = null; modeOn = if (mode == m) "" else m
                    scope.launch { pos.snapTo(0f) }
                }
            }
            if (searchOpen && query.isNotBlank()) {
                Results(dishes, query, st) { d -> Sfx.play("dish"); searchOpen = false; query = ""; val i = dishes.indexOf(d); if (i >= 0) { goTo(i, false); openDetail(i) } }
            } else if (n == 0) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    Text(t(if (!loaded) "loading" else "empty"), color = C.text, fontSize = 18.fu(), fontWeight = FontWeight.Bold, fontFamily = Manr)
                }
            } else {
                Coverflow(dishes, pos, st, Modifier.weight(1f).fillMaxWidth(), onCenterTap = { Sfx.play("dish"); openDetail(pos.value.roundToInt()) }, onStep = ::step, onSettle = { goTo(it) })
            }
        }
        if (n > 0 && !(searchOpen && query.isNotBlank())) {
            val ck = center?.let { keyOf(it) }
            val inCat = dishes.filter { keyOf(it) == ck }
            val idx = inCat.indexOfFirst { it.id == center?.id }
            if (inCat.size > 1) Dots(inCat.size, idx, Modifier.align(Alignment.BottomCenter).padding(bottom = (if (g.kind == Geo.Kind.PHONE_L) 4 else if (g.kind == Geo.Kind.LAND) 8 else if (g.phone) 10 else 18).u() + insB).offset(y = if (g.kind == Geo.Kind.PHONE_L) 13.u() else 0.u())) { k ->
                val gi = dishes.indexOf(inCat[k]); val cur = pos.value.roundToInt(); goTo(cur - cur.mod(n) + gi)
            }
        }
        // phone on its side: «Alco» floats in its place under the header instead of taking a row, so the card keeps its height
        if (floatAlco && hasDrink && !searchOpen) Box(Modifier.align(Alignment.TopStart).padding(pad).padding(top = (if (g.phone) 68 else 72).u())) {
            ModeBtn(mode, "drink") { m -> Sfx.play("tick"); detail = null; modeOn = if (mode == m) "" else m; scope.launch { pos.snapTo(0f) } }
        }
        if (floatAlco && hasAlco && !searchOpen) Box(Modifier.align(Alignment.TopEnd).padding(pad).padding(top = (if (g.phone) 68 else 72).u())) {
            ModeBtn(mode, "alco") { m -> Sfx.play("tick"); detail = null; modeOn = if (mode == m) "" else m; scope.launch { pos.snapTo(0f) } }
        }
        AiFab(Modifier.align(Alignment.BottomStart).padding(start = (if (g.phone) 12 else 32).u(), bottom = (if (g.phone) 6 else 17).u() + insB), onAi)
        // tablet mode: ☀ brightness next to the languages
        Row(Modifier.align(Alignment.BottomEnd).padding(end = (if (g.phone) 12 else 32).u(), bottom = (if (g.phone) 10 else 17).u() + insB),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.u())) {
            if (Repo.tabletMode) BrightBtn()
            Langs(lang, Modifier)
        }
        detail?.let { di ->
            DishDetail(dishes, di, settings, st, kiosk || table.isNotBlank(), onClose = { detail = null }, onStep = { dir ->
                Sfx.play("select"); val ni = di + dir; detail = ni; goTo(ni, false); dishes.getOrNull(ni.mod(n))?.let { st.opened(it.id) }
            }, insB = insB)
        }
        if (cartOpen) CartDrawer(allDishes, settings, st, table, canCall, kiosk, insB, onClose = { cartOpen = false })
        st.toast?.let { Toast(it, Modifier.align(Alignment.TopCenter).padding(top = 100.u())) }
    }
    BackHandler(detail != null || cartOpen || searchOpen) {
        when { detail != null -> detail = null; cartOpen -> cartOpen = false; else -> { searchOpen = false; query = "" } }
    }
}

/* ---------------- header ---------------- */
@Composable
private fun Header(settings: Settings, seq: List<Cat>, curCat: String?, searchOpen: Boolean, query: String, onQuery: (String) -> Unit, count: Int, sum: Long,
                   canCall: Boolean, waiterPending: Boolean, onCat: (String) -> Unit, onSearch: () -> Unit, onSearchClose: () -> Unit,
                   onWaiter: () -> Unit, onCart: () -> Unit, onAdmin: () -> Unit) {
    val g = LocalGeo.current
    val iconB = if (g.phone) 48 else 44
    val gap = (if (g.phone) 8 else 14).u()
    val middle: @Composable (Modifier) -> Unit = { m -> if (searchOpen) SearchBox(query, onQuery, onSearchClose, m) else CatTabs(seq, curCat, onCat, m) }
    val buttons: @Composable () -> Unit = {
        IconBtn(Ic.search, iconB, Modifier.testTag("search"), onClick = onSearch)
        if (canCall) { Spacer(Modifier.width(gap)); IconBtn(Ic.bell, iconB, gold = waiterPending, onClick = onWaiter) }
        Spacer(Modifier.width(gap))
        CartBtn(count, sum, onCart)
    }
    if (g.portrait) {
        Column(verticalArrangement = Arrangement.spacedBy((if (g.phone) 10 else 12).u())) {
            Row(verticalAlignment = Alignment.CenterVertically) { Logo(settings, Modifier.weight(1f), onAdmin); Spacer(Modifier.width(gap)); buttons() }
            middle(Modifier.fillMaxWidth())
        }
    } else {
        Row(Modifier.height(60.u()), verticalAlignment = Alignment.CenterVertically) {
            Logo(settings, Modifier.widthIn(min = 150.u(), max = 250.u()), onAdmin)
            Spacer(Modifier.width(14.u()))
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { middle(if (searchOpen) Modifier.widthIn(max = 480.u()).fillMaxWidth() else Modifier) }
            Spacer(Modifier.width(14.u()))
            buttons()
        }
    }
}

@Composable
private fun Logo(settings: Settings, modifier: Modifier, onAdmin: () -> Unit) {
    val g = LocalGeo.current
    val l = LocalLang.current
    val words = settings.name.trim().split(Regex("\\s+")).filter { it.isNotBlank() }
    val name = (words.firstOrNull() ?: "UNO").uppercase()
    val sub = if (words.size > 1) words.drop(1).joinToString(" ") else tr(l, "restaurant")
    var taps by remember { mutableIntStateOf(0) }
    var last by remember { mutableLongStateOf(0L) }
    val logoId = settings.raw.optString("logoId")
    Row(modifier.pointerInput(Unit) {
        // hidden admin entry, as on the web: hold the logo or tap it 7 times
        detectTapGestures(onLongPress = { onAdmin() }, onTap = {
            val now = System.currentTimeMillis(); taps = if (now - last < 1500) taps + 1 else 1; last = now
            if (taps >= 7) { taps = 0; onAdmin() }
        })
    }, verticalAlignment = Alignment.CenterVertically) {
        val m = Modifier.size((if (g.phone) 60 else 58).u())
        if (logoId.isNotBlank()) AsyncImage(Repo.media(logoId), null, m, contentScale = ContentScale.Fit)
        else Image(painterResource(R.drawable.uno_logo), null, m)
        Spacer(Modifier.width((if (g.phone) 7 else 10).u()))
        Column(verticalArrangement = Arrangement.spacedBy(3.u())) {
            Text(name, color = C.text, fontFamily = androidx.compose.ui.text.font.FontFamily.Serif, fontWeight = FontWeight.Bold, fontSize = (if (g.phone) 23 else 25).fu(),   // a classic serif, like the emblem's letters
                letterSpacing = .14.em, maxLines = 1, overflow = TextOverflow.Ellipsis, lineHeight = (if (g.phone) 23 else 25).fu())
            // phones: "AIRWAYS" with "RESTAURANTE" under it (the web's island layout); tablets: one line
            Text(if (g.phone) sub.uppercase().replace(" ", "\n") else sub.uppercase(), color = C.gold, fontFamily = Manr, fontWeight = FontWeight.Bold,
                fontSize = (if (g.phone) 8.6 else 9.0).fu(), lineHeight = (if (g.phone) 11.2 else 12.0).fu(),
                letterSpacing = (if (g.phone) .22 else .32).em, maxLines = if (g.phone) 2 else 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
fun IconBtn(icon: ImageVector, size: Int, modifier: Modifier = Modifier, gold: Boolean = false, onClick: () -> Unit) {
    val inf = rememberInfiniteTransition(label = "pulse")
    val pulse by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(800), RepeatMode.Reverse), label = "p")
    Box(modifier.size(size.u()).drawBehind { if (gold) drawCircle(C.gold.copy(alpha = .25f * pulse), radius = this.size.minDimension / 2 + 6.dp.toPx() * pulse) }
        .clip(CircleShape).background(C.chip).border(1.dp, if (gold) C.gold else C.chipLine, CircleShape).clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        Icon(icon, null, tint = if (gold) C.gold else C.text, modifier = Modifier.size((if (size >= 48) 20 else 19).u()))
    }
}

@Composable
private fun CartBtn(count: Int, sum: Long, onClick: () -> Unit) {
    val g = LocalGeo.current
    val l = LocalLang.current
    Row(Modifier.testTag("cart").height(48.u()).clip(RoundedCornerShape(50)).background(C.chip).border(1.dp, C.chipLine, RoundedCornerShape(50))
        .clickable(onClick = onClick).padding(start = 12.u(), end = (if (g.phone) 15 else 16).u()), verticalAlignment = Alignment.CenterVertically) {
        Icon(Ic.cart, null, tint = C.text, modifier = Modifier.size(22.u()))
        Spacer(Modifier.width((if (g.phone) 9 else 10).u()))
        Column {
            Text(fmtShort(sum, l), color = C.text, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, fontSize = (if (g.phone) 15.5 else 15.0).fu(), lineHeight = 17.fu(), maxLines = 1)
            Text("$count " + tr(l, "items"), color = C.muted, fontFamily = Manr, fontSize = (if (g.phone) 11.5 else 11.0).fu(), lineHeight = 13.fu(), maxLines = 1)
        }
    }
}

@Composable
private fun CatTabs(seq: List<Cat>, cur: String?, onPick: (String) -> Unit, modifier: Modifier) {
    val g = LocalGeo.current
    val l = LocalLang.current
    val state = rememberLazyListState()
    val idx = seq.indexOfFirst { it.id == cur }
    LaunchedEffect(idx, seq.size) {
        if (idx < 0) return@LaunchedEffect
        // the active tab sits in the middle (tabTarget)
        val info = state.layoutInfo
        val vw = info.viewportEndOffset - info.viewportStartOffset
        val item = info.visibleItemsInfo.firstOrNull { it.index == idx }
        if (item != null) state.animateScrollBy((item.offset + item.size / 2 - vw / 2).toFloat()) else state.scrollToItem(idx, -vw / 3)
    }
    LazyRow(state = state, modifier = modifier.clip(RoundedCornerShape(26.u())).background(C.chip).border(1.dp, C.chipLine, RoundedCornerShape(26.u())),
        contentPadding = PaddingValues(4.u()), horizontalArrangement = Arrangement.spacedBy(4.u())) {
        itemsIndexed(seq, key = { _, c -> c.id }) { i, c ->
            val on = c.id == cur
            Box(Modifier.testTag("cat_$i").height((if (g.phone) 36 else 40).u())
                .then(if (on && !Repo.tabletMode) Modifier.shadow(9.u(), RoundedCornerShape(50), ambientColor = Th.p.onBot.copy(alpha = .35f), spotColor = Th.p.onBot.copy(alpha = .35f)) else Modifier)
                .clip(RoundedCornerShape(50)).background(if (on) Brush.verticalGradient(listOf(Th.p.onTop, Th.p.onBot)) else SolidColor(Color.Transparent)).clickable { onPick(c.id) }
                .padding(horizontal = (if (g.phone) 12 else 13).u()), contentAlignment = Alignment.Center) {
                Text(c.name(l).uppercase(), color = if (on) Th.p.onText else C.tabText, fontFamily = NameFont, fontWeight = FontWeight.Bold,
                    fontSize = (if (g.phone) 11 else 12).fu(), letterSpacing = .06.em, maxLines = 1)
            }
        }
    }
}

/** «Ichimliklar» (left) or «Alco» (right): each switches the guest menu to its drinks and back */
@Composable
private fun ModeBtn(mode: String, which: String, onPick: (String) -> Unit) {
    val l = LocalLang.current
    if (which == "drink") AlcoBtn(mode == "drink", "🥤", when (l) { "ru" -> "Напитки"; "en" -> "Drinks"; else -> "Ichimliklar" }) { onPick("drink") }
    else AlcoBtn(mode == "alco") { onPick("alco") }
}

/** «Alco» (or «Ichimliklar»): switches the guest menu between food and those drinks; lit (with ✕) while that menu is open */
@Composable
private fun AlcoBtn(on: Boolean, icon: String = "🍷", label: String = "Alco", onClick: () -> Unit) {
    val g = LocalGeo.current
    Row(Modifier.height((if (g.phone) 32 else 36).u()).clip(RoundedCornerShape(50))
        .background(if (on) Brush.verticalGradient(listOf(Th.p.onTop, Th.p.onBot)) else SolidColor(C.chip))
        .border(1.dp, if (on) Color.Transparent else C.gold.copy(alpha = .55f), RoundedCornerShape(50))
        .clickable { onClick() }.padding(horizontal = (if (g.phone) 14 else 16).u()),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.u())) {
        Text(icon, fontSize = (if (g.phone) 13.0 else 14.0).fu())
        Text(label, color = if (on) Th.p.onText else C.gold, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, fontSize = (if (g.phone) 13.0 else 14.0).fu(), maxLines = 1, softWrap = false)
        if (on) Text("✕", color = Th.p.onText.copy(alpha = .75f), fontSize = (if (g.phone) 11.0 else 12.0).fu())
    }
}

@Composable
private fun SubTabs(subs: List<Sub>, cur: String?, onPick: (String) -> Unit) {
    val g = LocalGeo.current
    val l = LocalLang.current
    val state = rememberLazyListState()
    val idx = subs.indexOfFirst { it.id == cur }
    LaunchedEffect(idx) { if (idx >= 0) state.animateScrollToItem(idx, -120) }
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        LazyRow(state = state, horizontalArrangement = Arrangement.spacedBy(6.u()), contentPadding = PaddingValues(horizontal = 2.u())) {
            itemsIndexed(subs, key = { _, s -> s.id }) { _, s ->
                val on = s.id == cur
                Box(Modifier.height((if (g.phone) 32 else 34).u()).clip(RoundedCornerShape(50))
                    .background(if (on) Brush.verticalGradient(listOf(Th.p.onTop, Th.p.onBot)) else SolidColor(C.chip))
                    .border(1.dp, if (on) Color.Transparent else C.chipLine, RoundedCornerShape(50))
                    .clickable { onPick(s.id) }.padding(horizontal = (if (g.phone) 14 else 16).u()), contentAlignment = Alignment.Center) {
                    Text(s.name(l), color = if (on) Th.p.onText else C.text, fontFamily = Manr, fontWeight = FontWeight.Bold,
                        fontSize = (if (g.phone) 12.5 else 13.0).fu(), maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun SearchBox(q: String, onQ: (String) -> Unit, onClose: () -> Unit, modifier: Modifier) {
    val fr = remember { FocusRequester() }
    LaunchedEffect(Unit) { delay(120); try { fr.requestFocus() } catch (_: Exception) {} }
    Row(modifier.height(48.u()).clip(RoundedCornerShape(24.u())).background(C.chip).border(1.dp, C.gold, RoundedCornerShape(24.u())).padding(start = 18.u(), end = 6.u()),
        verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            if (q.isEmpty()) Text(t("searchPh"), color = C.muted, fontSize = 15.fu(), fontFamily = Manr, maxLines = 1)
            BasicTextField(q, onQ, singleLine = true, textStyle = TextStyle(color = C.text, fontSize = 15.fu(), fontFamily = Manr), cursorBrush = SolidColor(C.gold),
                modifier = Modifier.fillMaxWidth().focusRequester(fr))
        }
        Box(Modifier.size(36.u()).clip(CircleShape).background(Color(0xFF26282F)).clickable(onClick = onClose), contentAlignment = Alignment.Center) {
            Icon(Ic.x, null, tint = C.text, modifier = Modifier.size(14.u()))
        }
    }
}

@Composable
private fun ColumnScope.Results(dishes: List<Dish>, q: String, st: MenuState, onOpen: (Dish) -> Unit) {
    val g = LocalGeo.current
    val l = LocalLang.current
    val s = q.trim().lowercase()
    val res = remember(s, dishes, l) { dishes.filter { d -> listOf(d.name(l), d.ingr(l), d.desc(l), d.name("uz")).any { it.lowercase().contains(s) } } }
    Text(t("results") + ": " + res.size, color = C.text, fontWeight = FontWeight.Bold, fontSize = 15.fu(), fontFamily = Manr)
    if (res.isEmpty()) { Text(t("none"), color = C.muted, fontSize = 14.fu(), fontFamily = Manr); Spacer(Modifier.weight(1f)); return }
    LazyVerticalGrid(GridCells.Fixed(if (g.portrait) 2 else 4), Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(20.u()), verticalArrangement = Arrangement.spacedBy(20.u())) {
        items(res, key = { it.id }) { d ->
            Column(Modifier.height(290.u()).clip(RoundedCornerShape(22.u())).background(Brush.verticalGradient(listOf(C.cardTop, C.cardBot)))
                .border(1.dp, Color(0x14FFFFFF), RoundedCornerShape(22.u())).padding(10.u()), verticalArrangement = Arrangement.spacedBy(8.u())) {
                Box(Modifier.weight(1f).fillMaxWidth().clip(RoundedCornerShape(16.u())).background(C.cardTop).clickable { onOpen(d) }, contentAlignment = Alignment.Center) {
                    AsyncImage(Repo.media(d.imgId), null, Modifier.fillMaxSize(.9f), contentScale = ContentScale.Fit)
                }
                Row(Modifier.padding(horizontal = 4.u()), horizontalArrangement = Arrangement.spacedBy(8.u())) {
                    Text(d.name(l).uppercase(), Modifier.weight(1f), color = C.text, fontFamily = NameFont, fontWeight = FontWeight.ExtraBold, fontSize = 14.fu(), lineHeight = 17.fu(), maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text(fmtL(d.price, l), color = C.gold, fontWeight = FontWeight.ExtraBold, fontSize = 13.fu(), fontFamily = Manr)
                }
                if (d.desc(l).isNotBlank()) Text(d.desc(l), Modifier.padding(horizontal = 4.u()), color = C.muted, fontSize = 12.fu(), lineHeight = 17.fu(), maxLines = 2, overflow = TextOverflow.Ellipsis, fontFamily = Manr)
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Step(d, st) }
            }
        }
    }
}

/* ---------------- carousel: the web's 3D coverflow (same offsets, scales, turn and dimming) ---------------- */
@Composable
private fun Coverflow(dishes: List<Dish>, pos: Animatable<Float, AnimationVector1D>, st: MenuState, modifier: Modifier,
                      onCenterTap: () -> Unit, onStep: (Int) -> Unit, onSettle: (Int) -> Unit) {
    val g = LocalGeo.current
    val n = dishes.size
    val scope = rememberCoroutineScope()
    val player = rememberPlayer()
    var dragging by remember { mutableStateOf(false) }
    val dens = LocalDensity.current
    BoxWithConstraints(modifier) {
        val th = maxHeight.value / g.u
        val tw = maxWidth.value / g.u
        val wide = g.kind == Geo.Kind.PHONE_L
        val cw: Float; val ch: Float; val xsArr: FloatArray; val scArr: FloatArray; val slotW: Float
        if (wide) {
            // landscape phone: square photo on the left, text on the right (sizeCards() wide branch)
            ch = maxOf(200f, th - 4f); cw = (ch - 28f) + 28f + 10f + 300f
            val xr = floatArrayOf(0f, .72f, 1f, 1.18f, 1.3f)
            xsArr = FloatArray(5) { xr[it] * cw }; scArr = floatArrayOf(1f, .62f, .51f, .43f, .38f); slotW = .72f * cw
        } else {
            cw = (th - g.extra - 6f).coerceIn(260f, g.maxW).coerceAtMost(tw - 20f); ch = cw + g.extra
            val k0 = cw / g.baseW
            xsArr = FloatArray(g.xs.size) { g.xs[it] * k0 }; scArr = g.sc; slotW = g.slot * k0
        }
        val top = ((th - ch) / 2f).coerceAtLeast(0f)
        val slotPx = with(dens) { (slotW * g.u).dp.toPx() }
        val camera = with(dens) { (1400f * g.u).dp.toPx() } / dens.density
        val ci by remember(pos) { derivedStateOf { pos.value.roundToInt() } }
        val settled by remember(pos) { derivedStateOf { !pos.isRunning && !dragging && abs(pos.value - pos.value.roundToInt()) < .01f } }
        val uPx = with(dens) { 1.u().toPx() }
        val rPx = with(dens) { (if (g.phone) 24 else 28).u().toPx() }
        val cd = dishes[ci.mod(n)]
        var vidFor by remember { mutableStateOf<String?>(null) }
        // a new card in the middle: drop the old video at once, so it never shows on another dish
        var frameFor by remember { mutableStateOf<String?>(null) }
        LaunchedEffect(ci) { if (vidFor != cd.id) { player.stop(); player.clearMediaItems(); vidFor = null; frameFor = null } }
        LaunchedEffect(ci, settled, cd.id, AppNav.tab, AppLife.detailOpen) {
            // a page or the dish detail (it has its own player) covers the menu: this one stops, so only one video decodes at a time
            if (AppNav.tab != 0 || AppLife.detailOpen) { player.pause(); return@LaunchedEffect }
            if (settled && cd.videoId.isNotBlank()) {
                if (vidFor == cd.id) { player.play(); return@LaunchedEffect }
                delay(350); frameFor = null; player.playUrl(Repo.media(cd.videoId, video = true, card = true)); vidFor = cd.id
            } else if (!settled) player.pause()
        }
        var dragStart by remember { mutableFloatStateOf(0f) }
        var dragBase by remember { mutableIntStateOf(0) }
        var dragMoved by remember { mutableFloatStateOf(0f) }
        fun dragDelta(dx: Float) { dragMoved += dx; scope.launch { pos.snapTo((dragStart - dragMoved / slotPx).coerceIn(dragBase - 1f, dragBase + 1f)) } }
        fun dragBegin() {
            // still sliding to the next dish? this swipe counts from that dish, so quick swipes go on instead of coming back
            // (the first snapTo of the drag stops that slide)
            val goingTo = if (pos.isRunning) pos.targetValue.roundToInt() else pos.value.roundToInt()
            dragging = true; AppLife.swiping = true; dragStart = pos.value; dragBase = goingTo; dragMoved = 0f
        }
        fun dragEnd(v: Float) {
            dragging = false
            // one card per swipe, like flipping pages: a short flick or a quarter-card drag moves exactly one
            val base = dragBase
            // from the finger's own travel (the last snap may not have reached pos yet)
            val moved = (dragStart - dragMoved / slotPx).coerceIn(dragBase - 1f, dragBase + 1f) - dragStart
            val step = when {
                moved > .22f || (v < -650f && moved > .02f) -> 1
                moved < -.22f || (v > 650f && moved < -.02f) -> -1
                else -> 0
            }
            if (step != 0) Sfx.play("swipe"); onSettle(base + step)
        }
        /* the swipe is recognised BEFORE the cards and buttons see the finger (Initial pass): once it moves sideways past the
           touch slop the gesture belongs to the carousel, so a quick swipe that starts on the photo, a side card or a button
           is never taken as a tap (it used to open the dish or pull the side card back) */
        Box(Modifier.fillMaxSize().pointerInput(slotPx) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val vt = VelocityTracker(); vt.addPosition(down.uptimeMillis, down.position)
                var drag = false; var sx = 0f; var sy = 0f
                while (true) {
                    val ev = awaitPointerEvent(PointerEventPass.Initial)
                    val c = ev.changes.firstOrNull { it.id == down.id } ?: break
                    vt.addPosition(c.uptimeMillis, c.position)
                    if (!c.pressed) {
                        val tx = c.position.x - down.position.x; val ty = c.position.y - down.position.y
                        if (!drag && abs(tx) > viewConfiguration.touchSlop && abs(tx) > abs(ty)) {
                            // a flick so fast the finger was lifted before any move arrived: still a swipe, never a tap
                            drag = true; dragBegin(); dragDelta(tx)
                        } else if (drag) dragDelta(c.position.x - c.previousPosition.x)   // the last stretch before the finger lifted counts too
                        if (drag) {
                            c.consume()
                            var v = vt.calculateVelocity().x
                            if (v == 0f) { val dt = (c.uptimeMillis - down.uptimeMillis).coerceAtLeast(1L); v = tx * 1000f / dt }
                            dragEnd(v)
                        }
                        break
                    }
                    val dx = c.position.x - c.previousPosition.x
                    if (!drag) {
                        sx += dx; sy += c.position.y - c.previousPosition.y
                        if (abs(sx) > viewConfiguration.touchSlop && abs(sx) > abs(sy)) {
                            drag = true; c.consume()
                            dragBegin(); dragDelta(sx)
                        } else if (abs(sy) > viewConfiguration.touchSlop) break   // vertical: not ours
                    } else { c.consume(); dragDelta(dx) }
                }
            }
        }) {
            // the cards are composed once per centre change; their position, size, tilt, fade and shade follow the finger
            // in the layer/draw phase only (no recomposition per frame)
            for (i in (ci - 3)..(ci + 3)) {
                val d = dishes[i.mod(n)]
                val isCenter = i == ci
                val di = abs(i - ci)
                key(i) {
                    Box(Modifier.zIndex(100f - di * 10f + (if (i < ci) .5f else 0f)).offset(x = ((tw - cw) / 2f).u(), y = top.u()).size(cw.u(), ch.u())
                        .graphicsLayer {
                            val p = i - pos.value; val a = abs(p); val sign = if (p < 0) -1f else 1f
                            if (a >= 3f) { alpha = 0f; translationX = sign * Geo.lerpA(xsArr, a) * uPx; return@graphicsLayer }
                            val sc = Geo.lerpA(scArr, a)
                            translationX = sign * Geo.lerpA(xsArr, a) * uPx
                            scaleX = sc; scaleY = sc; rotationY = -sign * Geo.lerpA(Geo.RY, a); alpha = Geo.lerpA(Geo.OP, a); cameraDistance = camera * density
                        }) {
                        DishCard(d, isCenter, isCenter && settled && d.videoId.isNotBlank() && vidFor == d.id, player, st, cw, wide, ch,
                            onMedia = { if (i == ci) onCenterTap() else { Sfx.play("select"); onSettle(i) } })
                        Box(Modifier.matchParentSize().drawBehind {
                            val br = Geo.lerpA(Geo.BR, abs(i - pos.value))
                            if (br < .995f) drawRoundRect(Color.Black.copy(alpha = 1f - br), cornerRadius = CornerRadius(rPx))
                        }.then(
                            // a tap on a side card brings it to the middle; only the visible neighbours (1–2 away) take taps —
                            // the far, invisible cards lie under the middle card and used to catch taps there (the menu jumped 3 dishes)
                            if (di in 1..2) Modifier.clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { Sfx.play("select"); onSettle(i) } else Modifier))
                    }
                }
            }
            /* ONE video surface for the whole menu, lying over the middle card's photo. It stays attached to the player all the time:
               taking a surface away from the player (as the old per-card surface did on every swipe) makes the app wait for the
               decoder to let go of it, and on MediaTek tablets that froze the screen for up to half a second at the start of each swipe */
            run {
                val pad = if (wide) 14 else if (g.phone) 11 else 14
                val ms = if (wide) ch - 28f else cw - 2 * pad
                val showVid = settled && cd.videoId.isNotBlank() && vidFor == cd.id && frameFor == cd.id && !AppLife.detailOpen
                val va by animateFloatAsState(if (showVid) 1f else 0f, if (showVid) tween(500) else snap(), label = "va")
                val catsNow = Repo.settings.collectAsState().value.cats
                val l = LocalLang.current
                Box(Modifier.zIndex(120f).offset(x = ((tw - cw) / 2f + pad).u(), y = (top + pad).u()).size(ms.u())
                    .graphicsLayer { alpha = va }.clip(RoundedCornerShape((if (g.phone) 17 else 20).u()))
                    .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { onCenterTap() }) {
                    VideoSurface(player, Modifier.fillMaxSize()) { frameFor = vidFor }
                    // the card's own badges, drawn again above the video
                    val bp = (if (wide) 8 else 14).u()
                    if (!wide) catsNow.find { it.id == cd.cat }?.let { Badge((if (Th.p.mono) "✈ " else "") + it.name(l).uppercase(), Modifier.align(Alignment.TopStart).padding(bp), gold = true) }
                    Badge("VIDEO", Modifier.align(Alignment.TopEnd).padding(bp), dot = true)
                    Reviews.sums[cd.id]?.takeIf { it.cnt > 0 }?.let { s -> RatingBadge(s, Modifier.align(Alignment.BottomStart).padding(bp)) }
                }
            }
            if (!dragging) Box(Modifier.zIndex(150f).offset(x = ((tw - 150f) / 2f).u(), y = (top + ch - 1.5f).u()).size(150.u(), 3.u())
                .shadow(9.u(), RoundedCornerShape(2.u()), ambientColor = C.gold, spotColor = C.gold).clip(RoundedCornerShape(2.u())).background(C.gold))
            val ab = if (g.phone) 38 else 48
            Arrow(Ic.chevL, ab, Modifier.zIndex(200f).align(Alignment.CenterStart)) { onStep(-1) }
            Arrow(Ic.chevR, ab, Modifier.zIndex(200f).align(Alignment.CenterEnd)) { onStep(1) }
        }
    }
}

@Composable
fun Arrow(icon: ImageVector, size: Int, modifier: Modifier, onClick: () -> Unit) {
    Box(modifier.size(size.u()).shadow(12.u(), CircleShape, ambientColor = Color.Black.copy(alpha = .45f)).clip(CircleShape).background(C.chip.copy(alpha = .85f))
        .border(1.dp, Color(0x24FFFFFF), CircleShape).clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        Icon(icon, null, tint = C.text, modifier = Modifier.size(18.u()))
    }
}

@Composable
private fun DishCard(d: Dish, center: Boolean, playing: Boolean, player: androidx.media3.exoplayer.ExoPlayer, st: MenuState, cw: Float, wide: Boolean, ch: Float, onMedia: () -> Unit) {
    val g = LocalGeo.current
    val l = LocalLang.current
    val padPx = if (wide) 14 else if (g.phone) 11 else 14
    val r = (if (g.phone) 24 else 28).u()
    val cats = Repo.settings.collectAsState().value.cats
    val cardMod = Modifier.fillMaxSize()
        .then(if (center && !Repo.tabletMode) Modifier.shadow(40.u(), RoundedCornerShape(r), ambientColor = Th.p.glow.copy(alpha = .22f), spotColor = Th.p.glow.copy(alpha = .22f)) else Modifier)
        .clip(RoundedCornerShape(r)).background(Brush.verticalGradient(listOf(C.cardTop, C.cardBot)))
        .border(if (Th.p.id == "classic") 1.dp else 1.5.dp, if (center) Th.p.cardLineOn else Th.p.cardLine, RoundedCornerShape(r))
        .padding(padPx.u())
    @Composable fun media(m: Modifier) = Box(m.clip(RoundedCornerShape((if (g.phone) 17 else 20).u()))
        .background(Brush.radialGradient(listOf(Th.p.media1, Th.p.media2)))
        .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onMedia)) {
        if (d.imgId.isNotBlank()) AsyncImage(Repo.media(d.imgId), d.name(l), Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        if (!wide) cats.find { it.id == d.cat }?.let { Badge((if (Th.p.mono) "✈ " else "") + (it.subs.firstOrNull { x -> x.id == d.sub }?.name(l) ?: it.name(l)).uppercase(), Modifier.align(Alignment.TopStart).padding(14.u()), gold = true) }
        if (center && d.videoId.isNotBlank()) Badge("VIDEO", Modifier.align(Alignment.TopEnd).padding((if (wide) 8 else 14).u()), dot = true)
        Reviews.sums[d.id]?.takeIf { it.cnt > 0 }?.let { s -> RatingBadge(s, Modifier.align(Alignment.BottomStart).padding((if (wide) 8 else 14).u())) }
    }
    if (wide) {
        // landscape phone (#stage.phoneL .card): photo on the left, name / price / description / buttons on the right
        Row(cardMod, horizontalArrangement = Arrangement.spacedBy(10.u())) {
            media(Modifier.size((ch - 28f).u()))
            Column(Modifier.weight(1f).fillMaxHeight().padding(top = 6.u()), verticalArrangement = Arrangement.spacedBy(4.u())) {
                Text(d.name(l).uppercase(), color = C.text, fontFamily = NameFont, fontWeight = FontWeight.ExtraBold, fontSize = 19.fu(), lineHeight = 23.fu(),
                    maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(fmtL(d.price, l), color = C.price, fontFamily = if (Th.p.mono) FontFamily.Monospace else Manr, fontWeight = FontWeight.ExtraBold, fontSize = 18.fu(), maxLines = 1)
                Text(d.desc(l), Modifier.weight(1f).padding(top = 2.u()), color = C.desc, fontFamily = Manr, fontSize = 13.5.fu(), lineHeight = 19.fu(),
                    maxLines = 4, overflow = TextOverflow.Ellipsis)
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    MoreBtn(d) { if (center) { Sfx.play("dish"); onMedia() } else onMedia() }
                    Box(if (center) Modifier.testTag("add_card") else Modifier) { Step(d, st) }
                }
            }
        }
        return
    }
    Column(cardMod, verticalArrangement = Arrangement.spacedBy((if (g.phone) 8 else 10).u())) {
        Box(Modifier.fillMaxWidth().height((cw - 2 * padPx).u()).clip(RoundedCornerShape((if (g.phone) 17 else 20).u()))
            .background(Brush.radialGradient(listOf(Th.p.media1, Th.p.media2)))
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onMedia)) {
            if (d.imgId.isNotBlank()) AsyncImage(Repo.media(d.imgId), d.name(l), Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            cats.find { it.id == d.cat }?.let { Badge((if (Th.p.mono) "✈ " else "") + (it.subs.firstOrNull { x -> x.id == d.sub }?.name(l) ?: it.name(l)).uppercase(), Modifier.align(Alignment.TopStart).padding(14.u()), gold = true) }
            if (center && d.videoId.isNotBlank()) Badge("VIDEO", Modifier.align(Alignment.TopEnd).padding(14.u()), dot = true)
            Reviews.sums[d.id]?.takeIf { it.cnt > 0 }?.let { s -> RatingBadge(s, Modifier.align(Alignment.BottomStart).padding(14.u())) }
        }
        Row(Modifier.fillMaxWidth().heightIn(min = 30.u()).padding(horizontal = 6.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.u())) {
            AutoText(d.name(l).uppercase(), Modifier.weight(1f), color = C.text, fontFamily = NameFont, fontWeight = FontWeight.ExtraBold,
                size = (if (g.phone) 19f else if (g.portrait) 24f else 22f), minSize = 14f, ellipsis = true)
            Text(fmtL(d.price, l), color = C.price, fontFamily = if (Th.p.mono) FontFamily.Monospace else Manr, fontWeight = FontWeight.ExtraBold, fontSize = (if (g.phone) 17 else 20).fu(), maxLines = 1)
        }
        Text(d.desc(l), Modifier.fillMaxWidth().height((if (g.phone) 60 else 42).u()).padding(horizontal = 6.u()), color = C.desc, fontFamily = Manr,
            fontSize = (if (g.phone) 13.5 else 14).fu(), lineHeight = (if (g.phone) 20 else 21).fu(), maxLines = if (g.phone) 3 else 2, overflow = TextOverflow.Ellipsis)
        Row(Modifier.fillMaxWidth().height((if (g.phone) 42 else 44).u()).padding(horizontal = 4.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            MoreBtn(d) { if (center) { Sfx.play("dish"); onMedia() } else onMedia() }
            Box(if (center) Modifier.testTag("add_card") else Modifier) { Step(d, st) }
        }
    }
}

@Composable
private fun Badge(text: String, modifier: Modifier, gold: Boolean = false, dot: Boolean = false) {
    Row(modifier.height(26.u()).clip(RoundedCornerShape(if (Th.p.mono) 7.u() else 13.u())).background(Th.p.badgeBg).padding(horizontal = 12.u()), verticalAlignment = Alignment.CenterVertically) {
        if (dot) { Box(Modifier.size(7.u()).clip(CircleShape).background(Color(0xFFE5484D))); Spacer(Modifier.width(6.u())) }
        Text(text, color = if (gold) C.gold else C.text, fontFamily = Manr, fontWeight = FontWeight.Bold, fontSize = 11.fu(), letterSpacing = .08.em, maxLines = 1)
    }
}

@Composable
private fun RatingBadge(s: Reviews.Sum, modifier: Modifier) {
    Row(modifier.height(26.u()).clip(RoundedCornerShape(if (Th.p.mono) 7.u() else 13.u())).background(Th.p.badgeBg).padding(horizontal = 12.u()), verticalAlignment = Alignment.CenterVertically) {
        Icon(Ic.star, null, tint = C.gold, modifier = Modifier.size(13.u())); Spacer(Modifier.width(5.u()))
        Text(String.format(java.util.Locale.US, "%.1f", s.avg), color = C.text, fontWeight = FontWeight.Bold, fontSize = 11.fu(), fontFamily = Manr)
        Spacer(Modifier.width(5.u()))
        Text("(${s.cnt})", color = C.muted, fontWeight = FontWeight.SemiBold, fontSize = 11.fu(), fontFamily = Manr)
    }
}

@Composable
private fun MoreBtn(d: Dish, onClick: () -> Unit) {
    val g = LocalGeo.current
    val kc = d.kcal > 0
    Row(Modifier.height((if (g.phone) 42 else 44).u()).clip(RoundedCornerShape(50)).background(Color(0xFF23252B))
        .border(1.dp, if (kc) C.gold.copy(alpha = .45f) else Color(0x29FFFFFF), RoundedCornerShape(50)).clickable(onClick = onClick).padding(horizontal = 16.u()),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(if (kc) Ic.flame else Ic.info, null, tint = if (kc) C.gold else C.text, modifier = Modifier.size((if (kc) 13 else 16).u()))
        Spacer(Modifier.width(7.u()))
        Text(if (kc) (if (d.kcalEst) "≈ " else "") + num(d.kcal.toLong()) + " " + t("kcal") else t("more"), color = Color.White, fontFamily = Manr,
            fontWeight = FontWeight.Bold, fontSize = 13.fu(), maxLines = 1)
    }
}

/** One line of text that shrinks its font (down to minSize) until it fits the width — small phones and big system fonts */
@Composable
fun AutoText(text: String, modifier: Modifier = Modifier, color: Color, fontFamily: FontFamily, fontWeight: FontWeight, size: Float, minSize: Float,
             ellipsis: Boolean = false, alt: String? = null, page: Boolean = false) {
    var sz by remember(text, size) { mutableStateOf(size) }
    var useAlt by remember(text, size) { mutableStateOf(false) }
    var ready by remember(text, size) { mutableStateOf(false) }
    val shown = if (useAlt && alt != null) alt else text
    Text(shown, modifier.drawWithContent { if (ready) drawContent() }, color = color, fontFamily = fontFamily, fontWeight = fontWeight,
        fontSize = if (page) sz.wp() else sz.fu(),
        maxLines = 1, softWrap = false, overflow = if (ellipsis && sz <= minSize) TextOverflow.Ellipsis else TextOverflow.Clip,
        onTextLayout = { r ->
            when {
                !r.hasVisualOverflow -> ready = true
                sz > minSize -> sz = maxOf(minSize, sz * .92f)
                alt != null && !useAlt -> { useAlt = true; sz = size }
                else -> ready = true
            }
        })
}

/** "+ Savatchaga qo'shish" or the − n + stepper (stepHTML) */
@Composable
fun Step(d: Dish, st: MenuState, big: Boolean = false) {
    val g = LocalGeo.current
    val q = st.qty(d.id)
    if (q == 0) {
        val h = if (big) 54 else if (g.phone) 42 else 44
        Row(Modifier.height(h.u()).clip(RoundedCornerShape(50)).background(Brush.verticalGradient(listOf(Th.p.addTop, Th.p.addBot))).clickable { st.change(d, 1) }
            .padding(horizontal = (if (big) 26 else if (g.phone) 16 else 20).u()), verticalAlignment = Alignment.CenterVertically) {
            Icon(Ic.plus, null, tint = Th.p.addText, modifier = Modifier.size(14.u())); Spacer(Modifier.width(8.u()))
            AutoText(t("add"), color = Th.p.addText, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, size = (if (big) 16f else if (g.phone) 13f else 14f), minSize = 11f, alt = t("addS"))
        }
    } else Stepper(q, 38, onMinus = { st.change(d, -1) }, onPlus = { st.change(d, 1) })
}

@Composable
fun Stepper(q: Int, btn: Int, onMinus: () -> Unit, onPlus: () -> Unit) {
    Row(Modifier.clip(RoundedCornerShape(24.u())).background(C.cardTop).border(1.dp, C.line, RoundedCornerShape(24.u()))
        .pointerInput(Unit) { detectTapGestures { } }.padding(3.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.u())) {
        Box(Modifier.size(btn.u()).clip(CircleShape).background(Color(0xFF3A3C44)).clickable(onClick = onMinus), contentAlignment = Alignment.Center) {
            Icon(Ic.minus, null, tint = C.text, modifier = Modifier.size(14.u()))
        }
        Text("$q", Modifier.widthIn(min = 28.u()), color = C.text, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, fontSize = 16.fu(), textAlign = TextAlign.Center)
        Box(Modifier.size(btn.u()).clip(CircleShape).background(C.gold).clickable(onClick = onPlus), contentAlignment = Alignment.Center) {
            Icon(Ic.plus, null, tint = C.dark, modifier = Modifier.size(14.u()))
        }
    }
}

@Composable
private fun Dots(count: Int, cur: Int, modifier: Modifier, onPick: (Int) -> Unit) {
    val g = LocalGeo.current
    Row(modifier.height(40.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.u())) {
        repeat(count) { i ->
            val on = i == cur
            val w by animateFloatAsState(if (on) (if (g.phone) 20f else 24f) else (if (g.phone) 7f else 8f), tween(500), label = "dot")
            Box(Modifier.height(28.u()).clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { onPick(i) }
                .padding(horizontal = (if (g.phone) 3 else 4).u()), contentAlignment = Alignment.Center) {
                Box(Modifier.size(w.u(), (if (g.phone) 7 else 8).u()).clip(RoundedCornerShape(4.u())).background(if (on) C.gold else Color(0x3DFFFFFF)))
            }
        }
    }
}

@Composable
private fun AiFab(modifier: Modifier, onClick: () -> Unit) {
    val g = LocalGeo.current
    val sz = if (g.phone) 48 else 54
    val inf = rememberInfiniteTransition(label = "ai")
    val ring by inf.animateFloat(0f, 1f, infiniteRepeatable(tween(1600, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "r")
    Box(modifier.testTag("ai").size((sz + 10).u()), contentAlignment = Alignment.Center) {
        Box(Modifier.matchParentSize().graphicsLayer { val s = 1f + .13f * ring; scaleX = s; scaleY = s; alpha = 1f - .65f * ring }.border(4.u(), Color(0x29FFC94D), CircleShape))
        Column(Modifier.size(sz.u()).shadow(13.u(), CircleShape, ambientColor = Color.Black.copy(alpha = .45f)).clip(CircleShape)
            .background(Brush.radialGradient(0f to Color(0xFFFFF1C2), .55f to Color(0xFFFFC94D), 1f to Color(0xFFD99A22)))
            .border(1.dp, Color(0x8CFFD678), CircleShape).clickable(onClick = onClick), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Icon(Ic.sparkle, null, tint = C.wDark, modifier = Modifier.size(22.u()))
            Text("AI", color = C.wDark, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, fontSize = 10.fu(), letterSpacing = .08.em, lineHeight = 10.fu())
        }
    }
}

@Composable
fun Langs(lang: LangState, modifier: Modifier) {
    val g = LocalGeo.current
    Row(modifier.shadow(12.u(), RoundedCornerShape(22.u()), ambientColor = Color.Black.copy(alpha = .45f)).clip(RoundedCornerShape(22.u())).background(C.chip.copy(alpha = if (Th.p.id == "classic") .92f else C.chip.alpha))
        .border(1.dp, C.chipLine, RoundedCornerShape(22.u())).padding(3.u()), horizontalArrangement = Arrangement.spacedBy(2.u())) {
        listOf("uz", "ru", "en").forEach { code ->
            val on = lang.lang == code
            Box(Modifier.testTag("lang_$code").height((if (g.phone) 32 else 36).u()).widthIn(min = (if (g.phone) 36 else 42).u()).clip(RoundedCornerShape(18.u()))
                .background(if (on) Brush.verticalGradient(listOf(Th.p.onTop, Th.p.onBot)) else SolidColor(Color.Transparent)).clickable { lang.set(code) }.padding(horizontal = 8.u()), contentAlignment = Alignment.Center) {
                Text(code.uppercase(), color = if (on) Th.p.onText else C.tabText, fontFamily = Manr, fontWeight = FontWeight.ExtraBold, fontSize = (if (g.phone) 11 else 12).fu(), letterSpacing = .04.em)
            }
        }
    }
}

@Composable
private fun Toast(text: String, modifier: Modifier) {
    Row(modifier.zIndex(400f).widthIn(min = 260.u(), max = 360.u()).heightIn(min = 48.u()).shadow(20.u(), RoundedCornerShape(24.u()), ambientColor = Color.Black.copy(alpha = .5f))
        .clip(RoundedCornerShape(24.u())).background(C.text).padding(horizontal = 18.u(), vertical = 8.u()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
        Icon(Ic.check, null, tint = C.dark, modifier = Modifier.size(18.u())); Spacer(Modifier.width(10.u()))
        Text(text, color = C.dark, fontFamily = Manr, fontWeight = FontWeight.Bold, fontSize = 14.fu(), maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}
