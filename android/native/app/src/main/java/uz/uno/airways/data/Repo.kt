package uz.uno.airways.data

import android.app.ActivityManager
import android.content.Context
import android.net.Uri
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.BuildConfig

/** Menu data: settings + dishes from Supabase (uno_docs), optimised media copies from the site (media/opt.json). */
object Repo {
    private val _settings = MutableStateFlow(Settings(JSONObject()))
    private val _dishes = MutableStateFlow<List<Dish>>(emptyList())
    private val _loaded = MutableStateFlow(false)
    private val _offline = MutableStateFlow(false)
    val settings: StateFlow<Settings> = _settings
    val dishes: StateFlow<List<Dish>> = _dishes
    val loaded: StateFlow<Boolean> = _loaded
    val offline: StateFlow<Boolean> = _offline

    @Volatile private var vopt: JSONObject = JSONObject()
    /** weak device (little memory / few cores): plays the light 540×540 video copy */
    var light = false; private set
    private var sw = 0
    /** restaurant tablet: kiosk, a table number set, or a tablet-sized screen. Videos play the 720 copy, the screen runs at 60 Hz,
     *  the theme background stands still and the big card shadows are left out — phones keep full 1080 quality and every effect */
    val tabletMode: Boolean get() = Prefs.kiosk || Prefs.table.isNotBlank() || sw >= 600

    fun init(c: Context) {
        val am = c.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mi = ActivityManager.MemoryInfo(); am.getMemoryInfo(mi)
        val gb = mi.totalMem / (1024.0 * 1024 * 1024)
        light = gb <= 3.2 || Runtime.getRuntime().availableProcessors() <= 4 || am.isLowRamDevice
        sw = c.resources.configuration.smallestScreenWidthDp
        try { vopt = JSONObject(Prefs.voptCache.ifBlank { "{}" }) } catch (_: Exception) {}
        if (Prefs.menuCache.isNotBlank()) apply(Prefs.menuCache)
    }

    suspend fun refresh() {
        val r = Net.get(Net.docsUrl("or=(path.eq.settings/main,path.like.dishes/*)"))
        if (r.ok && r.body.startsWith("[")) { apply(r.body); Prefs.menuCache = r.body; _offline.value = false }
        else _offline.value = _dishes.value.isEmpty()
        _loaded.value = true
        val v = Net.get(BuildConfig.SITE_URL + "media/opt.json", supabase = false)
        if (v.ok) v.obj()?.let { vopt = it; Prefs.voptCache = v.body }
    }

    /** only settings/main (theme, sound, calls…): when the app comes back from the admin panel */
    suspend fun refreshSettings() {
        val r = Net.get(Net.docsUrl("path=eq.settings/main"))
        if (!r.ok || !r.body.startsWith("[")) return
        val row = try { JSONArray(r.body).optJSONObject(0) } catch (_: Exception) { null } ?: return
        row.optJSONObject("data")?.let { _settings.value = Settings(it) }
    }

    private fun apply(body: String) {
        val rows = try { JSONArray(body) } catch (_: Exception) { return }
        var st: JSONObject? = null
        val list = ArrayList<Dish>()
        for (i in 0 until rows.length()) {
            val row = rows.optJSONObject(i) ?: continue
            val path = row.optString("path"); val data = row.optJSONObject("data") ?: continue
            if (path == "settings/main") st = data
            else if (path.startsWith("dishes/") && !data.optBoolean("stop")) list += Dish.from(path.removePrefix("dishes/"), data)   /* stop-list: hidden until the admin turns it back on */
        }
        if (st != null) _settings.value = Settings(st)
        _dishes.value = list
    }

    /** dishes in menu order: category order from the admin panel, then each dish's own order */
    fun ordered(dishes: List<Dish>, cats: List<Cat>): List<Dish> {
        val idx = cats.mapIndexed { i, c -> c.id to i }.toMap(); val byId = cats.associateBy { it.id }
        return dishes.sortedWith(compareBy<Dish>({ idx[it.cat] ?: 999 }, { byId[it.cat]?.subIdx(it.sub) ?: 0 }, { it.order }, { it.name("uz") }))
    }

    /** media id → URL: the site's optimised copy if there is one, otherwise the original in Supabase storage */
    /** video sizes made by tools/opt_videos.py: 1080 (phones), "@m" 720 (restaurant tablets), "@s" 540 (weak devices) */
    fun media(id: String, video: Boolean = false, card: Boolean = false): String {
        if (id.isBlank()) return ""
        if (video) {
            val order = if (light && !tabletMode) listOf("$id@m", "$id@s") /* weak phones: 720 first, sharper than 540 */ else if (light) listOf("$id@s", "$id@m") else if (tabletMode) listOf("$id@m") else emptyList()
            for (k in order) vopt.optString(k).takeIf { it.isNotBlank() }?.let { return BuildConfig.SITE_URL + it }
        }
        vopt.optString(id).takeIf { it.isNotBlank() }?.let { return BuildConfig.SITE_URL + it }
        if (id.startsWith("http") || id.startsWith("data:")) return id
        if (id.contains("/")) return BuildConfig.SITE_URL + id
        return BuildConfig.SB_URL + "/storage/v1/object/public/uno-media/" + Uri.encode(id)
    }
    /** an optimised video copy has no sound */
    fun videoSilent(id: String) = vopt.has(id)

    fun money(n: Long, cur: String): String {
        val s = n.toString().reversed().chunked(3).joinToString(" ").reversed()
        return "$s $cur"
    }
}
