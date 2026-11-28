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

/** cart, waiter calls and dish statistics of the menu screen */
class MenuState(private val scope: CoroutineScope) {
    val cart = mutableStateMapOf<String, Int>().apply { putAll(Prefs.cart) }
    var toast by mutableStateOf<String?>(null)

    fun qty(id: String) = cart[id] ?: 0
    fun add(d: Dish, n: Int = 1) {
        val q = (qty(d.id) + n).coerceIn(0, 99)
        if (q == 0) cart.remove(d.id) else cart[d.id] = q
        Prefs.cart = cart.toMap()
    }
    fun clear() { cart.clear(); Prefs.cart = emptyMap() }
    fun lines(all: List<Dish>): List<CartLine> = all.filter { qty(it.id) > 0 }.map { CartLine(it, qty(it.id)) }
    fun count() = cart.values.sum()
    fun subtotal(all: List<Dish>) = lines(all).sumOf { it.dish.price * it.qty }

    /* ---- waiter / bill calls (the table comes from the admin panel on the restaurant's tablets) ---- */
    class Call(val id: Long, val accepted: String? = null)
    val calls = mutableStateMapOf<String, Call>()
    private val watchers = HashMap<String, Job>()

    fun send(kind: String, table: String, all: List<Dish>, service: Int, done: (String) -> Unit) {
        if (calls[kind] != null && calls[kind]!!.accepted == null) { done("waitPlease"); return }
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
            if (!r.ok || id == 0L) { calls.remove(kind); done(if (r.message.contains("too_soon")) "waitPlease" else "sendFail"); return@launch }
            calls[kind] = Call(id)
            done(if (kind == "bill") "billSent" else "waiterSent")
            watch(kind, id)
        }
    }

    private fun watch(kind: String, id: Long) {
        watchers[kind]?.cancel()
        watchers[kind] = scope.launch {
            val until = System.currentTimeMillis() + 15 * 60_000
            while (System.currentTimeMillis() < until) {
                delay(6000)
                val r = Net.get(BuildConfig.SB_URL + "/rest/v1/uno_calls?select=status,accepted_by&id=eq.$id")
                val o = r.arr()?.optJSONObject(0)
                if (r.ok && o == null) break
                if (o?.optString("status") == "accepted") { calls[kind] = Call(id, o.optString("accepted_by")); delay(60_000); break }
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
