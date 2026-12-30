package uz.uno.airways

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.draw.blur
import androidx.compose.ui.input.pointer.pointerInput
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import uz.uno.airways.data.Prefs
import uz.uno.airways.data.Repo
import uz.uno.airways.data.Reviews
import uz.uno.airways.device.Kiosk
import uz.uno.airways.ui.*

/** The native app. Phones: Menyu · Bron · UNO · Profil with the floating bar; tablets and kiosk: the menu alone (same rules as the web). */
@OptIn(ExperimentalComposeUiApi::class)
class MainActivity : ComponentActivity() {
    private val h = Handler(Looper.getMainLooper())
    private val pinLater = Runnable { Kiosk.pin(this, force = true) }
    private var kioskState = mutableStateOf(false)
    private var tableState = mutableStateOf("")
    private val lang by lazy { LangState() }
    /* restaurant tablets: the screen went off → on unlock the waiter picks the zone and table (admin switch) */
    private var wasOff = false
    private val screen = object : android.content.BroadcastReceiver() {
        override fun onReceive(c: android.content.Context, i: Intent) {
            when (i.action) {
                Intent.ACTION_SCREEN_OFF -> wasOff = true
                Intent.ACTION_USER_PRESENT, Intent.ACTION_SCREEN_ON -> if (AppLife.resumed) unlocked()
            }
        }
    }
    private fun unlocked() { if (!wasOff) return; wasOff = false; TablePick.ask(Repo.settings.value) }

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        immersive()
        Kiosk.exiting = false
        Kiosk.screenOn(this); Kiosk.setupOwner(this)
        if (intent?.getStringExtra("tab") == "profile") AppNav.tab = 3
        intent?.getStringExtra("uno_theme")?.let { Th.force = it; Th.set(it) }
        if (!Prefs.kiosk || Prefs.deviceMode == "waiter") {
            NewsJob.schedule(this); NewsJob.kick(this)
            Push.init(this)
            /* Android 13+: ask once so new dishes / news (and a waiter's rotation) can appear as notifications */
            val pp = getSharedPreferences("uno_news", MODE_PRIVATE)
            if (android.os.Build.VERSION.SDK_INT >= 33 && !pp.getBoolean("askedNotif", false) &&
                checkSelfPermission("android.permission.POST_NOTIFICATIONS") != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                pp.edit().putBoolean("askedNotif", true).apply()
                requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 22)
            }
        }
        kioskState.value = Prefs.kiosk; tableState.value = Prefs.table
        Reviews.init()
        Sfx.init(this)
        androidx.core.content.ContextCompat.registerReceiver(this, screen, android.content.IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_SCREEN_ON); addAction(Intent.ACTION_USER_PRESENT)
        }, androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED)
        /* lowest priority: screens register their own Back first. On the menu itself Back hides the app (keeps its state); a kiosk tablet ignores it */
        onBackPressedDispatcher.addCallback(this, object : androidx.activity.OnBackPressedCallback(true) {
            override fun handleOnBackPressed() { if (!Kiosk.on()) moveTaskToBack(true) }
        })
        setContent {
            /* the layout is drawn to the screen's own size: a big system text setting would push words out of buttons and cards */
            val dn = androidx.compose.ui.platform.LocalDensity.current
            CompositionLocalProvider(LocalLang provides lang.lang, androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(dn.density, 1f)) {
                UnoTheme { Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) { Root(lang, kioskState.value, tableState.value) } }
            }
        }
        /* menu data: now, and every 5 minutes while open (the admin may change prices or dishes) */
        lifecycleScope.launch { while (isActive) {
            Repo.refresh()
            // card copies first (what the menu plays), then the detail copies
            val vids = Repo.dishes.value.map { it.videoId }.filter { it.isNotBlank() }
            VideoPreload.start(applicationContext, vids.map { Repo.media(it, video = true, card = true) } + vids.map { Repo.media(it, video = true) })
            delay(5 * 60_000) } }
    }

    /** full screen like the old app (status and navigation bars come back with a swipe) */
    private fun immersive() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        WindowInsetsControllerCompat(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
    }

    override fun onNewIntent(i: Intent) {
        super.onNewIntent(i)
        if (i.getStringExtra("tab") == "profile") AppNav.tab = 3
        i.getStringExtra("uno_theme")?.let { Th.force = it; Th.set(it) }   // test hook (emulator screenshots)
        if (i.hasExtra("uno_kiosk")) { Kiosk.set(this, i.getBooleanExtra("uno_kiosk", false)); kioskState.value = Prefs.kiosk }   // test hook
    }

    /** waiter phone / attendance terminal / admin phone / cashier phone set in the admin panel: those screens open instead of the menu */
    private fun route() {
        when (Prefs.deviceMode) {
            "waiter" -> WebActivity.open(this, "waiter")
            "att" -> WebActivity.open(this, "att")
            "cleaner", "chef" -> WebActivity.open(this, Prefs.deviceMode)   // cleaning staff / chef phone: tasks, chat, profile
            "admin" -> WebActivity.open(this, "admin")     // admin phone: straight to the admin panel
            "kassa" -> WebActivity.open(this, "kassa")     // cashier phone: bonus, gift certificates, staff fines
            "buyer" -> WebActivity.open(this, "buyer")     // xarajatchi phone: AI expense recording
        }
    }

    override fun onPause() { super.onPause(); AppLife.resumed = false; uz.uno.airways.device.Updater.paused(this) }
    override fun dispatchTouchEvent(ev: android.view.MotionEvent?): Boolean { uz.uno.airways.device.Updater.touched(); return super.dispatchTouchEvent(ev) }
    override fun onDestroy() { try { unregisterReceiver(screen) } catch (_: Exception) {}; super.onDestroy() }

    /** restaurant tablets: 60 Hz is plenty for a menu; a 90/120 Hz screen makes a modest GPU draw 1.5–2× the frames */
    private fun prefer60() {
        try {
            @Suppress("DEPRECATION") val d = if (android.os.Build.VERSION.SDK_INT >= 30) display else windowManager.defaultDisplay
            val cur = d?.mode ?: return
            val want = if (Repo.tabletMode) d.supportedModes.filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
                .minByOrNull { kotlin.math.abs(it.refreshRate - 60f) }?.modeId ?: 0 else 0
            if (window.attributes.preferredDisplayModeId != want) window.attributes = window.attributes.also { it.preferredDisplayModeId = want }
        } catch (_: Exception) {}
    }

    override fun onResume() {
        super.onResume()
        AppLife.resumed = true
        prefer60()
        uz.uno.airways.device.Bright.apply(this)
        uz.uno.airways.device.Updater.resumed(this)
        kioskState.value = Prefs.kiosk; tableState.value = Prefs.table
        if (lang.lang != Prefs.lang) lang.lang = Prefs.lang
        lifecycleScope.launch { try { Repo.refreshSettings() } catch (_: Exception) {} }
        immersive()
        Kiosk.screenOn(this); Kiosk.pin(this)
        if (Kiosk.on()) { h.removeCallbacks(pinLater); h.postDelayed(pinLater, 700); if (Kiosk.repin) { h.postDelayed(pinLater, 1800); Kiosk.repin = false } }
        route()
        unlocked()
    }

    override fun onWindowFocusChanged(f: Boolean) {
        super.onWindowFocusChanged(f)
        if (f) { immersive(); if (Kiosk.on()) Kiosk.pin(this, force = true) }
    }

    fun openWeb(page: String) = WebActivity.open(this, page)
}

@Composable
private fun Root(lang: LangState, kiosk: Boolean, table0: String) {
    val act = LocalContext.current as MainActivity
    val conf = LocalConfiguration.current
    val all by Repo.dishes.collectAsState()
    val settings by Repo.settings.collectAsState()
    // the menu theme chosen in the admin panel (applied live; an empty settings doc before loading keeps the last one)
    LaunchedEffect(settings) { if (settings.raw.length() > 0) Th.set(settings.theme) }
    /* the table the waiter picked on unlock wins over the one the admin set (ui/ZonePick.kt) */
    val pickVer = TablePick.ver
    val table = remember(table0, settings, pickVer) { TablePick.current(settings).ifBlank { table0 } }
    /* webTabsOn(): the bar only on phones (smaller side < 600), never on a kiosk */
    val tabs = minOf(conf.screenWidthDp, conf.screenHeightDp) < 600 && !kiosk
    var rate by remember { mutableStateOf(rateCandidate()) }
    LaunchedEffect(Unit) { delay(2500); if (rate == null) rate = rateCandidate() }
    LaunchedEffect(Unit) { NewsStore.load(lang.lang) }
    /* the phone turns: the screen blurs and shows the logo while the new layout appears under it */
    val land = conf.screenWidthDp > conf.screenHeightDp
    var veil by remember { mutableStateOf(false) }
    var lastLand by remember { mutableStateOf(land) }
    LaunchedEffect(land) { if (land != lastLand) { lastLand = land; veil = true; delay(750); veil = false } }
    BackHandler(AppNav.aiOpen) { AppNav.aiOpen = false }
    Box(Modifier.fillMaxSize().background(C.ink)) {
      Box(Modifier.fillMaxSize().then(if (veil) Modifier.blur(18.dp) else Modifier)) {
        if (!tabs) {
            MenuScreen(lang, table, kiosk = kiosk, insB = 0.dp, onAdmin = { act.openWeb("admin") }, onAi = { Sfx.play("tick"); AppNav.aiOpen = true })
        } else {
            val tab = AppNav.tab
            BackHandler(tab != 0) { AppNav.tab = 0 }
            // the menu stays alive under the pages (its carousel position and video are kept)
            Box(Modifier.fillMaxSize()) { MenuScreen(lang, table, kiosk = false, insB = TABBAR_H.dp, onAdmin = { act.openWeb("admin") }, onAi = { Sfx.play("tick"); AppNav.aiOpen = true }) }
            when (tab) {
                1 -> BookingScreen(all)
                2 -> AboutScreen()
                3 -> ProfileScreen()
            }
            if (!AppNav.aiOpen) TabBar(tab, NewsStore.unseen, Modifier.align(Alignment.BottomCenter)) { AppNav.tab = it }
        }
        rate?.let { b -> if (AppNav.tab == 0 && !AppNav.aiOpen) RateVisit(b) { rate = null } }
        androidx.compose.animation.AnimatedVisibility(AppNav.aiOpen,
            enter = androidx.compose.animation.slideInVertically { it / 3 } + androidx.compose.animation.fadeIn(),
            exit = androidx.compose.animation.slideOutVertically { it / 3 } + androidx.compose.animation.fadeOut()) {
            AiChatScreen { AppNav.aiOpen = false }
        }
      }
        androidx.compose.animation.AnimatedVisibility(TablePick.open && !veil, enter = androidx.compose.animation.fadeIn(),
            exit = androidx.compose.animation.fadeOut()) { ZonePicker(settings) }
        androidx.compose.animation.AnimatedVisibility(veil, enter = androidx.compose.animation.EnterTransition.None,
            exit = androidx.compose.animation.fadeOut(androidx.compose.animation.core.tween(350))) { RotateVeil() }
    }
}

@Composable
private fun RotateVeil() {
    val logoId = Repo.settings.collectAsState().value.raw.optString("logoId")
    Box(Modifier.fillMaxSize().background(C.ink.copy(alpha = .6f)).pointerInput(Unit) {}, contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            val m = Modifier.size(210.dp)
            if (logoId.isNotBlank()) coil.compose.AsyncImage(Repo.media(logoId), null, m, contentScale = androidx.compose.ui.layout.ContentScale.Fit)
            else androidx.compose.foundation.Image(androidx.compose.ui.res.painterResource(R.drawable.uno_logo), null, m)
        }
    }
}
