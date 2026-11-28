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

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        immersive()
        Kiosk.exiting = false
        Kiosk.screenOn(this); Kiosk.setupOwner(this)
        if (intent?.getStringExtra("tab") == "profile") AppNav.tab = 3
        if (!Prefs.kiosk) NewsJob.schedule(this)
        kioskState.value = Prefs.kiosk; tableState.value = Prefs.table
        Reviews.init()
        Sfx.init(this)
        /* lowest priority: screens register their own Back first. On the menu itself Back hides the app (keeps its state); a kiosk tablet ignores it */
        onBackPressedDispatcher.addCallback(this, object : androidx.activity.OnBackPressedCallback(true) {
            override fun handleOnBackPressed() { if (!Kiosk.on()) moveTaskToBack(true) }
        })
        setContent {
            CompositionLocalProvider(LocalLang provides lang.lang) {
                UnoTheme { Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) { Root(lang, kioskState.value, tableState.value) } }
            }
        }
        /* menu data: now, and every 5 minutes while open (the admin may change prices or dishes) */
        lifecycleScope.launch { while (isActive) { Repo.refresh(); delay(5 * 60_000) } }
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
    }

    /** waiter phone / attendance terminal set in the admin panel: those screens open instead of the menu */
    private fun route() {
        when (Prefs.deviceMode) {
            "waiter" -> WebActivity.open(this, "waiter")
            "att" -> WebActivity.open(this, "att")
        }
    }

    override fun onResume() {
        super.onResume()
        kioskState.value = Prefs.kiosk; tableState.value = Prefs.table
        if (lang.lang != Prefs.lang) lang.lang = Prefs.lang
        immersive()
        Kiosk.screenOn(this); Kiosk.pin(this)
        if (Kiosk.on()) { h.removeCallbacks(pinLater); h.postDelayed(pinLater, 700); if (Kiosk.repin) { h.postDelayed(pinLater, 1800); Kiosk.repin = false } }
        route()
    }

    override fun onWindowFocusChanged(f: Boolean) {
        super.onWindowFocusChanged(f)
        if (f) { immersive(); if (Kiosk.on()) Kiosk.pin(this, force = true) }
    }

    fun openWeb(page: String) = WebActivity.open(this, page)
}

@Composable
private fun Root(lang: LangState, kiosk: Boolean, table: String) {
    val act = LocalContext.current as MainActivity
    val conf = LocalConfiguration.current
    val all by Repo.dishes.collectAsState()
    /* webTabsOn(): the bar only on phones (smaller side < 600), never on a kiosk */
    val tabs = minOf(conf.screenWidthDp, conf.screenHeightDp) < 600 && !kiosk
    var rate by remember { mutableStateOf(rateCandidate()) }
    LaunchedEffect(Unit) { delay(2500); if (rate == null) rate = rateCandidate() }
    LaunchedEffect(Unit) { NewsStore.load(lang.lang) }
    Box(Modifier.fillMaxSize().background(C.ink)) {
        if (!tabs) {
            MenuScreen(lang, table, kiosk = kiosk, insB = 0.dp, onAdmin = { act.openWeb("admin") }, onAi = { act.openWeb("ai") })
        } else {
            val tab = AppNav.tab
            BackHandler(tab != 0) { AppNav.tab = 0 }
            // the menu stays alive under the pages (its carousel position and video are kept)
            Box(Modifier.fillMaxSize()) { MenuScreen(lang, table, kiosk = false, insB = TABBAR_H.dp, onAdmin = { act.openWeb("admin") }, onAi = { act.openWeb("ai") }) }
            when (tab) {
                1 -> BookingScreen(all)
                2 -> AboutScreen()
                3 -> ProfileScreen()
            }
            TabBar(tab, NewsStore.unseen, Modifier.align(Alignment.BottomCenter)) { AppNav.tab = it }
        }
        rate?.let { b -> if (AppNav.tab == 0) RateVisit(b) { rate = null } }
    }
}
