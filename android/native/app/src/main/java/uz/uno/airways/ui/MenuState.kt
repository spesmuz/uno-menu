package uz.uno.airways.ui

import androidx.compose.runtime.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.BuildConfig
import uz.uno.airways.data.*

/** cart, waiter / bill calls, toasts and dish statistics — the same behaviour as the web menu */
/** the cart is shared by the menu and the booking page (pre-order), like the web's S.cart */
object Cart { val items = mutableStateMapOf<String, Int>().apply { putAll(Prefs.cart) }
    fun clear() { items.clear(); Prefs.cart = emptyMap() } }

/** app-wide navigation: bottom tab and the booking page's preset (from an event, a banquet button or the birthday card) */
object AppNav {
    var tab by mutableIntStateOf(0)
    var bookMode by mutableIntStateOf(0)          // 0 table, 1 banquet
    var bookPreAt by mutableStateOf<Long?>(null)
    var bookPreOcc by mutableStateOf<Int?>(null)
    var aiOpen by mutableStateOf(false)               // the native UNO AI chat
    var goDish by mutableStateOf<String?>(null)       // a dish to show in the menu (from the AI chat)
}

class MenuState(private val scope: CoroutineScope) {
    val cart = Cart.items
    var toast by mutableStateOf<String?>(null)
    private var toastJob: Job? = null
    fun toast(text: String) { toast = text; toastJob?.cancel(); toastJob = scope.launch { delay(3200); toast = null } }

    fun qty(id: String) = cart[id] ?: 0
    fun change(d: Dish, n: Int) {
        Sfx.play(if (n > 0) "add" else "remove")
        val q = qty(d.id) + n
        if (q <= 0) cart.remove(d.id) else cart[d.id] = q
        Prefs.cart = cart.toMap()
    }
    fun clear() = Cart.clear()
    fun lines(all: List<Dish>): List<CartLine> = all.filter { qty(it.id) > 0 }.map { CartLine(it, qty(it.id)) }
    fun count(all: List<Dish>) = lines(all).sumOf { it.qty }
    fun subtotal(all: List<Dish>) = lines(all).sumOf { it.dish.price * it.qty }

    /* ---- waiter / bill (table set by the admin on the restaurant's tablets) ---- */
    class Call(val id: Long)
    val calls = mutableStateMapOf<String, Call>()
    private val watchers = HashMap<String, Job>()
    /** another table was picked: a pending call belongs to the old table */
    fun resetCalls() { watchers.values.forEach { it.cancel() }; watchers.clear(); calls.clear() }

    fun send(kind: String, table: String, all: List<Dish>, service: Int, lang: String) {
        if (calls[kind] != null) { toast(tr(lang, if (kind == "bill") "billSent" else "waitPlease")); return }
        calls[kind] = Call(0)
        scope.launch {
            val row = JSONObject().put("table_no", table).put("kind", kind)
            if (kind == "bill") {
                val ls = lines(all)
                if (ls.isNotEmpty()) {
                    val sub = ls.sumOf { it.dish.price * it.qty }
                    row.put("total", sub + Math.round(sub * service / 100.0))
                    row.put("items", JSONArray().apply { ls.forEach { put(JSONObject().put("n", it.dish.name("uz")).put("q", it.qty).put("p", it.dish.price)) } })
                }
            }
            val r = Net.insert("uno_calls", row)
            val id = r.arr()?.optJSONObject(0)?.optLong("id") ?: 0L
            if (!r.ok || id == 0L) { calls.remove(kind); toast(tr(lang, if (r.message.contains("too_soon")) "waitPlease" else "sendFail")); return@launch }
            calls[kind] = Call(id)
            Sfx.play("waiter"); toast(tr(lang, if (kind == "bill") "billSent" else "waiterSent"))
            watch(kind, id, lang)
        }
    }

    private fun watch(kind: String, id: Long, lang: String) {
        watchers[kind]?.cancel()
        watchers[kind] = scope.launch {
            val until = System.currentTimeMillis() + 15 * 60_000
            while (System.currentTimeMillis() < until) {
                delay(6000)
                val r = Net.get(BuildConfig.SB_URL + "/rest/v1/uno_calls?select=status,accepted_by&id=eq.$id")
                val o = r.arr()?.optJSONObject(0)
                if (r.ok && o == null) { calls.remove(kind); toast(tr(lang, "waiterComing")); return@launch }
                if (o?.optString("status") == "accepted") {
                    calls.remove(kind); Sfx.play("select")
                    val by = o.optString("accepted_by").takeIf { it.isNotBlank() && it != "null" }
                    toast(tr(lang, "waiterComing") + (by?.let { " — $it" } ?: "")); return@launch
                }
            }
            calls.remove(kind)
        }
    }

    /* ---- statistics for the admin: seen = 2+ s in the middle, opened = details opened ---- */
    private val stat = HashMap<String, IntArray>()
    private var statN = 0
    private var centerId: String? = null
    private var centerAt = 0L
    fun center(id: String?) {
        if (id == centerId) return
        val now = System.currentTimeMillis()
        centerId?.let { if (now - centerAt >= 2000) bump(it, 0) }
        centerId = id; centerAt = now
    }
    fun opened(id: String) = bump(id, 1)
    private fun bump(id: String, k: Int) { stat.getOrPut(id) { IntArray(2) }[k]++; if (++statN >= 25) flush() }
    fun flush() {
        if (statN == 0) return
        val c = JSONObject(); stat.forEach { (id, v) -> c.put(id, JSONObject().put("v", v[0]).put("o", v[1])) }
        stat.clear(); statN = 0
        scope.launch { Net.rpc("uno_stat_add", JSONObject().put("p_counts", c)) }
    }
}
