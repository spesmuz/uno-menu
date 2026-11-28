package uz.uno.airways

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import uz.uno.airways.data.Prefs
import uz.uno.airways.data.Repo
import uz.uno.airways.device.Kiosk
import uz.uno.airways.ui.*

/** The native app: Menu · Bron · UNO · Profil (guests), or the menu alone on the restaurant's kiosk tablets. */
@OptIn(ExperimentalComposeUiApi::class)
class MainActivity : ComponentActivity() {
    private val h = Handler(Looper.getMainLooper())
    private val pinLater = Runnable { Kiosk.pin(this, force = true) }
    private var startTab = mutableIntStateOf(0)
    private var kioskState = mutableStateOf(false)
    private var tableState = mutableStateOf("")
    private val lang by lazy { LangState() }

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        enableEdgeToEdge()
        Kiosk.exiting = false
        Kiosk.screenOn(this); Kiosk.setupOwner(this)
        if (intent?.getStringExtra("tab") == "profile") startTab.intValue = 3
        if (!Prefs.kiosk) NewsJob.schedule(this)
        kioskState.value = Prefs.kiosk; tableState.value = Prefs.table
        /* lowest priority: screens inside register their own Back first. On the menu itself Back hides the app (keeps its state); a kiosk tablet ignores it */
        onBackPressedDispatcher.addCallback(this, object : androidx.activity.OnBackPressedCallback(true) {
            override fun handleOnBackPressed() { if (!Kiosk.on()) moveTaskToBack(true) }
        })
        setContent {
            CompositionLocalProvider(LocalLang provides lang.lang) {
                UnoTheme { Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) { Root(lang, kioskState.value, tableState.value, startTab) } }
            }
        }
        /* menu data: now, and every 5 minutes while open (the admin may change prices or dishes) */
        lifecycleScope.launch { while (isActive) { Repo.refresh(); delay(5 * 60_000) } }
    }

    override fun onNewIntent(i: Intent) {
        super.onNewIntent(i)
        if (i.getStringExtra("tab") == "profile") startTab.intValue = 3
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
        Kiosk.screenOn(this); Kiosk.pin(this)
        if (Kiosk.on()) { h.removeCallbacks(pinLater); h.postDelayed(pinLater, 700); if (Kiosk.repin) { h.postDelayed(pinLater, 1800); Kiosk.repin = false } }
        route()
    }

    override fun onWindowFocusChanged(f: Boolean) {
        super.onWindowFocusChanged(f)
        if (f && Kiosk.on()) Kiosk.pin(this, force = true)
    }

    fun openWeb(page: String) = WebActivity.open(this, page)
}

@Composable
private fun Root(lang: LangState, kiosk: Boolean, table: String, startTab: MutableIntState) {
    val act = androidx.compose.ui.platform.LocalContext.current as MainActivity
    var tab by startTab
    /* kiosk tablet or a table set in the admin: only the menu, no tabs (guests at the table do not need booking or profile) */
    val menuOnly = kiosk || table.isNotBlank()
    if (menuOnly) {
        Box(Modifier.fillMaxSize().background(C.bg)) {
            MenuScreen(lang, table, kiosk = kiosk, onAdmin = { act.openWeb("admin") }, onAi = { act.openWeb("ai") })
        }
        return
    }
    androidx.activity.compose.BackHandler(tab != 0) { tab = 0 }
    Scaffold(
        containerColor = C.bg,
        bottomBar = {
            NavigationBar(containerColor = Color(0xF20E0F12), tonalElevation = 0.dp) {
                val items = listOf(
                    Triple("tab.menu", Icons.Default.RestaurantMenu, 0),
                    Triple("tab.book", Icons.Default.EventSeat, 1),
                    Triple("tab.about", Icons.Default.Flight, 2),
                    Triple("tab.profile", Icons.Default.Person, 3),
                )
                items.forEach { (k, icon, i) -> NavItem(t(k), icon, tab == i, "tab_" + k.removePrefix("tab.")) { tab = i } }
            }
        },
    ) { pad ->
        Box(Modifier.fillMaxSize().padding(bottom = pad.calculateBottomPadding())) {
            if (tab == 0) MenuScreen(lang, table, kiosk = false, onAdmin = { act.openWeb("admin") }, onAi = { act.openWeb("ai") })
            /* forms and text stay a readable width on tablets */
            else Box(Modifier.fillMaxSize().background(C.bg), contentAlignment = Alignment.TopCenter) {
                Box(Modifier.widthIn(max = 760.dp).fillMaxSize()) { when (tab) { 1 -> BookingScreen(); 2 -> AboutScreen(); else -> ProfileScreen() } }
            }
        }
    }
}

@Composable
private fun RowScope.NavItem(label: String, icon: ImageVector, selected: Boolean, tag: String, onClick: () -> Unit) {
    NavigationBarItem(
        selected = selected, onClick = onClick, modifier = Modifier.testTag(tag),
        icon = { Icon(icon, null) },
        label = { Text(label, fontSize = 12.sp, fontWeight = if (selected) FontWeight.ExtraBold else FontWeight.Medium) },
        colors = NavigationBarItemDefaults.colors(selectedIconColor = C.ink, indicatorColor = C.gold, selectedTextColor = C.gold,
            unselectedIconColor = C.muted, unselectedTextColor = C.muted),
    )
}
