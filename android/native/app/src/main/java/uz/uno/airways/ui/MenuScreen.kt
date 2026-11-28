package uz.uno.airways.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import coil.compose.AsyncImage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import uz.uno.airways.R
import uz.uno.airways.data.*
import kotlin.math.absoluteValue

private const val LOOP = 2000
fun List<Dish>.at(page: Int): Dish? = if (isEmpty()) null else this[page.mod(size)]
/** the page nearest to [cur] that shows dish number [i] */
private fun pageOf(cur: Int, i: Int, n: Int): Int { if (n <= 1) return i; val base = cur - cur.mod(n); return listOf(base + i - n, base + i, base + i + n).minBy { kotlin.math.abs(it - cur) } }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MenuScreen(lang: LangState, table: String, kiosk: Boolean, onAdmin: () -> Unit, onAi: () -> Unit) {
    val l = LocalLang.current
    val settings by Repo.settings.collectAsState()
    val allDishes by Repo.dishes.collectAsState()
    val loaded by Repo.loaded.collectAsState()
    val offline by Repo.offline.collectAsState()
    val cats = settings.cats
    val dishes = remember(allDishes, cats) { Repo.ordered(allDishes, cats) }
    val scope = rememberCoroutineScope()
    val st = remember { MenuState(scope) }
    val player = rememberPlayer()
    /* endless carousel (like the web menu): cards on both sides from the first swipe */
    val pager = rememberPagerState(initialPage = if (dishes.size > 1) dishes.size * LOOP / 2 else 0) { if (dishes.size > 1) dishes.size * LOOP else dishes.size.coerceAtLeast(1) }
    LaunchedEffect(dishes.size) { if (dishes.size > 1 && (pager.currentPage < dishes.size || pager.currentPage >= dishes.size * (LOOP - 1))) pager.scrollToPage(dishes.size * LOOP / 2) }
    var detail by remember { mutableStateOf<Dish?>(null) }
    var searchOpen by remember { mutableStateOf(false) }
    var cartOpen by remember { mutableStateOf(false) }
    val canCall = table.isNotBlank() && settings.callsOn

    DisposableEffect(Unit) { onDispose { st.center(null); st.flush() } }
    LaunchedEffect(st.toast) { if (st.toast != null) { delay(2600); st.toast = null } }

    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color(0xFF15130F), C.bg, C.bg)))) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            Header(st.count(), st.subtotal(dishes), onAdmin = onAdmin, onSearch = { searchOpen = true }, onCart = { cartOpen = true })
            if (dishes.isEmpty()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    if (!loaded) CircularProgressIndicator(color = C.gold)
                    else Text(if (offline) t("offline.text") else t("empty"), color = C.muted, fontSize = 17.sp, modifier = Modifier.padding(32.dp))
                }
                return@Column
            }
            val curCat = dishes.at(pager.currentPage)?.cat ?: ""
            CatRow(cats.filter { c -> dishes.any { it.cat == c.id } }, curCat) { id ->
                val i = dishes.indexOfFirst { it.cat == id }
                if (i >= 0) scope.launch { pager.animateScrollToPage(pageOf(pager.currentPage, i, dishes.size)) }
            }
            Carousel(dishes, pager, player, st, Modifier.weight(1f)) { detail = it; st.opened(it.id) }
            BottomRow(dishes, pager, lang, canCall, st, table, settings, onAi)
        }

        // waiter call answer / toasts
        st.toast?.let { msg ->
            Box(Modifier.fillMaxSize().padding(bottom = 120.dp), contentAlignment = Alignment.BottomCenter) {
                Text(msg, color = C.ink, fontWeight = FontWeight.Bold, modifier = Modifier.clip(RoundedCornerShape(16.dp)).background(C.gold).padding(horizontal = 18.dp, vertical = 12.dp))
            }
        }

        AnimatedVisibility(detail != null, enter = fadeIn() + slideInVertically { it / 6 }, exit = fadeOut()) {
            detail?.let { d -> DishDetail(d, settings, st, onClose = { detail = null }) }
        }
        if (searchOpen) SearchOverlay(dishes, onClose = { searchOpen = false }) { d ->
            searchOpen = false
            val i = dishes.indexOf(d); if (i >= 0) scope.launch { pager.scrollToPage(pageOf(pager.currentPage, i, dishes.size)) }
            detail = d; st.opened(d.id)
        }
        if (cartOpen) CartSheet(dishes, settings, st, canCall, table, onClose = { cartOpen = false })
    }
    BackHandler(detail != null || searchOpen) { if (detail != null) detail = null else searchOpen = false }
}

@Composable
private fun Header(count: Int, sum: Long, onAdmin: () -> Unit, onSearch: () -> Unit, onCart: () -> Unit) {
    var taps by remember { mutableIntStateOf(0) }
    var lastTap by remember { mutableLongStateOf(0L) }
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        // hidden admin entry: hold the logo 3 s or tap it 7 times
        Image(painterResource(R.drawable.uno_logo), null, Modifier.size(52.dp).pointerInput(Unit) {
            detectTapGestures(
                onLongPress = { onAdmin() },
                onTap = {
                    val now = System.currentTimeMillis()
                    taps = if (now - lastTap < 1500) taps + 1 else 1; lastTap = now
                    if (taps >= 7) { taps = 0; onAdmin() }
                },
            )
        })
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text("UNO", color = C.text, fontSize = 24.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 6.sp)
            Text("AIRWAYS RESTAURANTE", color = C.gold, fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp, maxLines = 1, softWrap = false, overflow = TextOverflow.Visible)
        }
        IconButton(onClick = onSearch, modifier = Modifier.testTag("search").clip(CircleShape).background(Color(0x14FFFFFF))) { Icon(Icons.Default.Search, null, tint = C.text) }
        Spacer(Modifier.width(8.dp))
        Row(Modifier.testTag("cart").clip(RoundedCornerShape(50)).background(Color(0x14FFFFFF)).border(1.dp, C.line, RoundedCornerShape(50)).clickable(onClick = onCart)
            .padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            BadgedBox(badge = { if (count > 0) Badge(containerColor = C.gold, contentColor = C.ink) { Text("$count") } }) { Icon(Icons.Default.ShoppingCart, null, tint = C.text) }
            Spacer(Modifier.width(10.dp))
            Text(Repo.money(sum, t("cur")), color = C.text, fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
        }
    }
}

@Composable
private fun CatRow(cats: List<Cat>, current: String, onPick: (String) -> Unit) {
    val l = LocalLang.current
    val state = rememberLazyListState()
    val idx = cats.indexOfFirst { it.id == current }
    LaunchedEffect(idx) { if (idx >= 0) state.animateScrollToItem((idx - 1).coerceAtLeast(0)) }
    LazyRow(state = state, modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp).clip(RoundedCornerShape(50)).background(Color(0x0FFFFFFF))
        .border(1.dp, C.line, RoundedCornerShape(50)), contentPadding = PaddingValues(6.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        itemsIndexed(cats, key = { _, c -> c.id }) { i, c -> Box(Modifier.testTag("cat_$i")) { UChip(c.name(l), c.id == current) { onPick(c.id) } } }
    }
}

@Composable
private fun Carousel(dishes: List<Dish>, pager: PagerState, player: androidx.media3.exoplayer.ExoPlayer, st: MenuState, modifier: Modifier, onOpen: (Dish) -> Unit) {
    val conf = LocalConfiguration.current
    val w = conf.screenWidthDp.dp
    val cardW = minOf(w * 0.84f, 600.dp)
    val side = (w - cardW) / 2
    val settled = pager.settledPage
    LaunchedEffect(settled, dishes) {
        val d = dishes.at(settled) ?: return@LaunchedEffect
        st.center(d.id)
        if (d.videoId.isNotBlank()) { delay(250); player.playUrl(Repo.media(d.videoId, video = true)) } else player.stop()
    }
    HorizontalPager(state = pager, modifier = modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = side), pageSpacing = 14.dp,
        beyondViewportPageCount = 1) { page ->
        val d = dishes.at(page) ?: return@HorizontalPager
        val off = ((pager.currentPage - page) + pager.currentPageOffsetFraction).absoluteValue.coerceIn(0f, 1f)
        DishCard(d, st, playing = page == settled && d.videoId.isNotBlank(), player = player, onOpen = { onOpen(d) },
            modifier = Modifier.graphicsLayer {
                val s = lerp(1f, 0.9f, off); scaleX = s; scaleY = s; alpha = lerp(1f, 0.55f, off)
            })
    }
}

@Composable
private fun DishCard(d: Dish, st: MenuState, playing: Boolean, player: androidx.media3.exoplayer.ExoPlayer, onOpen: () -> Unit, modifier: Modifier) {
    val l = LocalLang.current
    val cats = Repo.settings.collectAsState().value.cats
    var shown by remember(d.id, playing) { mutableStateOf(false) }
    Column(modifier.fillMaxHeight().padding(vertical = 12.dp).clip(RoundedCornerShape(28.dp))
        .background(Brush.verticalGradient(listOf(C.card2, C.card))).border(1.dp, C.gold.copy(alpha = .35f), RoundedCornerShape(28.dp))
        .clickable(onClick = onOpen).padding(14.dp)) {
        Box(Modifier.fillMaxWidth().weight(1f).clip(RoundedCornerShape(22.dp)).background(Color(0xFF0D0E12)), contentAlignment = Alignment.Center) {
            AsyncImage(model = Repo.media(d.imgId), contentDescription = d.name(l), contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            if (playing) {
                VideoSurface(player, Modifier.fillMaxSize().graphicsLayer { alpha = if (shown) 1f else 0f }) { shown = true }
            }
            cats.find { it.id == d.cat }?.let { c ->
                Text(c.name(l).uppercase(), color = C.gold, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.5.sp,
                    modifier = Modifier.align(Alignment.TopStart).padding(12.dp).clip(RoundedCornerShape(50)).background(Color(0xCC0A0A0E)).padding(horizontal = 12.dp, vertical = 6.dp))
            }
        }
        Spacer(Modifier.height(12.dp))
        Row(verticalAlignment = Alignment.Top) {
            Text(d.name(l).uppercase(), color = C.text, fontSize = 21.sp, fontWeight = FontWeight.ExtraBold, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Spacer(Modifier.width(10.dp))
            Text(Repo.money(d.price, t("cur")), color = C.gold, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
        }
        if (d.desc(l).isNotBlank()) Text(d.desc(l), color = C.muted, fontSize = 15.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
        Spacer(Modifier.height(12.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (d.kcal > 0) Text("🔥 ≈ ${d.kcal} ${t("kcal")}", color = C.text, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clip(RoundedCornerShape(50)).border(1.dp, C.line, RoundedCornerShape(50)).padding(horizontal = 14.dp, vertical = 9.dp))
            Spacer(Modifier.weight(1f))
            Box(Modifier.testTag("add_card")) { AddButton(d, st) }
        }
    }
}

@Composable
fun AddButton(d: Dish, st: MenuState, big: Boolean = false) {
    val q = st.qty(d.id)
    if (q == 0) {
        Button(onClick = { st.add(d) }, shape = RoundedCornerShape(50), colors = ButtonDefaults.buttonColors(containerColor = C.gold, contentColor = C.ink),
            contentPadding = PaddingValues(horizontal = 20.dp, vertical = if (big) 14.dp else 10.dp)) {
            Icon(Icons.Default.Add, null); Spacer(Modifier.width(6.dp)); Text(t("add"), fontWeight = FontWeight.ExtraBold)
        }
    } else Stepper(q, onMinus = { st.add(d, -1) }, onPlus = { st.add(d, 1) })
}

@Composable
fun Stepper(q: Int, onMinus: () -> Unit, onPlus: () -> Unit) {
    Row(Modifier.clip(RoundedCornerShape(50)).background(C.gold).pointerInput(Unit) { detectTapGestures { } }, verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onMinus) { Icon(Icons.Default.Remove, null, tint = C.ink) }
        Text("$q", color = C.ink, fontWeight = FontWeight.ExtraBold, fontSize = 17.sp)
        IconButton(onClick = onPlus) { Icon(Icons.Default.Add, null, tint = C.ink) }
    }
}

@Composable
private fun BottomRow(dishes: List<Dish>, pager: PagerState, lang: LangState, canCall: Boolean, st: MenuState, table: String, settings: Settings, onAi: () -> Unit) {
    val l = LocalLang.current
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.testTag("ai").size(52.dp).clip(CircleShape).background(Brush.linearGradient(listOf(C.gold2, C.gold))).clickable(onClick = onAi), contentAlignment = Alignment.Center) {
            Text("AI", color = C.ink, fontWeight = FontWeight.Black, fontSize = 15.sp)
        }
        Spacer(Modifier.width(10.dp))
        if (canCall) {
            val c = st.calls["waiter"]
            val label = when { c == null -> t("waiterBtn"); c.accepted != null -> "✅ " + t("waiterComing"); else -> "⏳ " + t("waiterSent") }
            Button(onClick = { st.send("waiter", table, dishes, settings.service) { st.toast = I18n.t(l, it) } }, shape = RoundedCornerShape(50),
                colors = ButtonDefaults.buttonColors(containerColor = Color(0x22FFFFFF), contentColor = C.text), border = BorderStroke(1.dp, C.gold.copy(alpha = .5f))) {
                Icon(Icons.Default.NotificationsActive, null, tint = C.gold); Spacer(Modifier.width(8.dp)); Text(label, fontWeight = FontWeight.Bold, maxLines = 1)
            }
        } else {
            val cat = dishes.at(pager.currentPage)?.cat
            val inCat = dishes.filter { it.cat == cat }
            val pos = inCat.indexOfFirst { it.id == dishes.at(pager.currentPage)?.id } + 1
            Text("$pos / ${inCat.size}", color = C.muted, fontSize = 14.sp, fontWeight = FontWeight.Bold)
        }
        Spacer(Modifier.weight(1f))
        LangSwitch(lang)
    }
}

@Composable
private fun DishDetail(d: Dish, settings: Settings, st: MenuState, onClose: () -> Unit) {
    val l = LocalLang.current
    val player = rememberPlayer()
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(d.id) { if (d.videoId.isNotBlank()) player.playUrl(Repo.media(d.videoId, video = true)) }
    val media: @Composable (Modifier) -> Unit = { m ->
        Box(m.clip(RoundedCornerShape(28.dp)).background(Color(0xFF0D0E12)).border(1.dp, C.gold.copy(alpha = .45f), RoundedCornerShape(28.dp)), contentAlignment = Alignment.Center) {
            AsyncImage(model = Repo.media(d.imgId), contentDescription = d.name(l), contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            if (d.videoId.isNotBlank()) VideoSurface(player, Modifier.fillMaxSize().graphicsLayer { alpha = if (shown) 1f else 0f }) { shown = true }
        }
    }
    val info: @Composable ColumnScope.() -> Unit = {
        settings.cats.find { it.id == d.cat }?.let { Text(it.name(l).uppercase(), color = C.gold, fontWeight = FontWeight.ExtraBold, letterSpacing = 2.sp, fontSize = 13.sp) }
        Text(d.name(l).uppercase(), color = C.text, fontSize = 30.sp, lineHeight = 34.sp, fontWeight = FontWeight.Black, modifier = Modifier.padding(top = 6.dp))
        Text(Repo.money(d.price, t("cur")), color = C.gold, fontSize = 30.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.padding(top = 8.dp))
        if (d.desc(l).isNotBlank()) Text(d.desc(l), color = C.text.copy(alpha = .85f), fontSize = 17.sp, lineHeight = 25.sp, modifier = Modifier.padding(top = 12.dp))
        if (d.ingr(l).isNotBlank()) {
            Spacer(Modifier.height(16.dp))
            GlassCard { Text(t("ingr").uppercase(), color = C.muted, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.5.sp, fontSize = 13.sp); Text(d.ingr(l), color = C.text, fontSize = 16.sp, modifier = Modifier.padding(top = 8.dp)) }
        }
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (d.kcal > 0) InfoBox(t("kcal").uppercase() + (if (d.kcalEst) " · " + t("approx") else ""), "≈ ${d.kcal} ${t("kcal")}", Modifier.weight(1f), gold = true)
            if (d.weight.isNotBlank()) InfoBox(t("weight"), d.weight + (if (d.weight.any { it.isLetter() }) "" else " " + t("g")), Modifier.weight(1f))
            if (d.time > 0) InfoBox(t("time"), "${d.time} ${t("min")}", Modifier.weight(1f))
        }
        if (d.prot + d.fat + d.carb > 0) {
            Spacer(Modifier.height(10.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                InfoBox(t("prot"), "${d.prot} ${t("g")}", Modifier.weight(1f)); InfoBox(t("fat"), "${d.fat} ${t("g")}", Modifier.weight(1f)); InfoBox(t("carb"), "${d.carb} ${t("g")}", Modifier.weight(1f))
            }
        }
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(C.bg).pointerInput(Unit) { detectTapGestures { } }.statusBarsPadding()) {
        val wide = maxWidth > 700.dp && maxWidth > maxHeight
        if (wide) {
            /* tablet in landscape: video on the left, details on the right */
            Row(Modifier.fillMaxSize().padding(20.dp), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                media(Modifier.fillMaxHeight().aspectRatio(1f, matchHeightConstraintsFirst = true))
                Column(Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState()).padding(top = 56.dp, bottom = 110.dp), content = info)
            }
        } else {
            Column(Modifier.fillMaxSize().clipToBounds().verticalScroll(rememberScrollState()).padding(bottom = 120.dp)) {
                media(Modifier.fillMaxWidth().padding(16.dp).aspectRatio(1f))
                Column(Modifier.padding(horizontal = 22.dp), content = info)
            }
        }
        IconButton(onClick = onClose, modifier = Modifier.align(Alignment.TopEnd).padding(26.dp).clip(CircleShape).background(Color(0xCC15161A))) {
            Icon(Icons.Default.Close, null, tint = C.text)
        }
        Row(Modifier.align(Alignment.BottomEnd).then(if (wide) Modifier.fillMaxWidth(0.5f) else Modifier.fillMaxWidth())
            .background(Brush.verticalGradient(0f to Color.Transparent, 0.35f to C.bg, 1f to C.bg)).padding(start = 16.dp, end = 16.dp, top = 28.dp, bottom = 14.dp),
            horizontalArrangement = Arrangement.End) { Box(Modifier.testTag("add_detail")) { AddButton(d, st, big = true) } }
    }
}

@Composable
private fun InfoBox(label: String, value: String, modifier: Modifier, gold: Boolean = false) {
    Column(modifier.clip(RoundedCornerShape(18.dp)).background(C.card).border(1.dp, if (gold) C.gold.copy(alpha = .4f) else C.line, RoundedCornerShape(18.dp)).padding(14.dp)) {
        Text(label.uppercase(), color = C.muted, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(value, color = if (gold) C.gold else C.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold, modifier = Modifier.padding(top = 6.dp))
    }
}

@Composable
private fun SearchOverlay(dishes: List<Dish>, onClose: () -> Unit, onPick: (Dish) -> Unit) {
    val l = LocalLang.current
    var q by remember { mutableStateOf("") }
    val res = remember(q, dishes, l) {
        val s = q.trim().lowercase()
        if (s.isEmpty()) emptyList() else dishes.filter { it.name(l).lowercase().contains(s) || it.ingr(l).lowercase().contains(s) || it.name("uz").lowercase().contains(s) }
    }
    Column(Modifier.fillMaxSize().background(C.bg).pointerInput(Unit) { detectTapGestures { } }.statusBarsPadding().padding(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onClose) { Icon(Icons.AutoMirrored.Filled.ArrowBack, null, tint = C.text) }
            Field(q, { q = it }, t("searchPh"), Modifier.weight(1f))
        }
        LazyColumn(Modifier.padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (q.isNotBlank() && res.isEmpty()) item { Text(t("none"), color = C.muted, modifier = Modifier.padding(20.dp)) }
            items(res, key = { it.id }) { d ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(C.card).clickable { onPick(d) }.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    AsyncImage(Repo.media(d.imgId), null, Modifier.size(64.dp).clip(RoundedCornerShape(12.dp)), contentScale = ContentScale.Crop)
                    Spacer(Modifier.width(12.dp))
                    Text(d.name(l), color = C.text, fontWeight = FontWeight.Bold, fontSize = 16.sp, modifier = Modifier.weight(1f))
                    Text(Repo.money(d.price, t("cur")), color = C.gold, fontWeight = FontWeight.ExtraBold)
                }
            }
        }
    }
}
