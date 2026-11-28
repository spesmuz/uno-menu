package uz.uno.airways.data

import androidx.compose.runtime.mutableStateMapOf
import org.json.JSONObject

/** Dish ratings and reviews (same database functions as the web menu: uno_ratings, uno_reviews_for, uno_review_add, uno_review_report). */
object Reviews {
    data class Sum(val avg: Double, val cnt: Int)
    data class Item(val id: Long, val name: String, val stars: Int, val comment: String, val at: String, val mine: Boolean, val author: String)
    data class Listing(val items: List<Item>, val mine: Item?, val more: Boolean, val last: Long?, val at: Long)

    val sums = mutableStateMapOf<String, Sum>()
    val lists = mutableStateMapOf<String, Listing>()

    fun init() {
        try { val o = JSONObject(Prefs.rvSum.ifBlank { "{}" }); o.keys().forEach { k -> o.optJSONObject(k)?.let { sums[k] = Sum(it.optDouble("avg"), it.optInt("cnt")) } } } catch (_: Exception) {}
    }

    private fun saveSums() { val o = JSONObject(); sums.forEach { (k, v) -> o.put(k, JSONObject().put("avg", v.avg).put("cnt", v.cnt)) }; Prefs.rvSum = o.toString() }

    suspend fun loadSums() {
        val r = Net.rpc("uno_ratings"); val a = r.arr() ?: return
        if (!r.ok) return
        val m = HashMap<String, Sum>()
        for (i in 0 until a.length()) a.optJSONObject(i)?.let { m[it.optString("dish_id")] = Sum(it.optDouble("avg"), it.optInt("cnt")) }
        sums.clear(); sums.putAll(m); saveSums()
    }

    /** on a shared tablet every guest is anonymous (the web does the same) */
    private fun device(tablet: Boolean): Any = if (tablet) JSONObject.NULL else Prefs.rvDevice

    suspend fun load(dish: String, tablet: Boolean, more: Boolean = false) {
        val l = lists[dish]
        if (!more && l != null && System.currentTimeMillis() - l.at < 60_000) return
        val r = Net.rpc("uno_reviews_for", JSONObject().put("p_dish", dish).put("p_device", device(tablet)).put("p_limit", 20).put("p_before", if (more && l?.last != null) l.last else JSONObject.NULL))
        val a = r.arr()
        if (!r.ok || a == null) { if (l == null) lists[dish] = Listing(emptyList(), null, false, null, System.currentTimeMillis()); return }
        var mine: Item? = null; val items = ArrayList<Item>()
        for (i in 0 until a.length()) {
            val o = a.optJSONObject(i) ?: continue
            val it = Item(o.optLong("id"), o.optString("name"), o.optInt("stars"), o.optString("comment"), o.optString("created_at"), o.optBoolean("mine"), o.optString("author"))
            if (it.mine) mine = it else items += it
        }
        lists[dish] = Listing((if (more && l != null) l.items else emptyList()) + items, if (more && l != null) l.mine else mine, items.size >= 20,
            items.lastOrNull()?.id ?: l?.last, System.currentTimeMillis())
    }

    /** returns "" when saved, otherwise the error key */
    suspend fun send(dish: String, stars: Int, name: String, text: String, lang: String, tablet: Boolean): String {
        val r = Net.rpc("uno_review_add", JSONObject().put("p_dish", dish).put("p_device", Prefs.rvDevice).put("p_stars", stars).put("p_name", name.trim()).put("p_comment", text.trim()).put("p_lang", lang))
        if (!r.ok) { val m = r.message; return when { m.contains("too_many") -> "rvMany"; m.contains("PGRST202") || m.contains("does not exist") -> "rvSetup"; else -> "sendFail" } }
        r.obj()?.let { sums[dish] = Sum(it.optDouble("avg"), it.optInt("cnt")); saveSums() }
        if (tablet) Prefs.rvDeviceReset() else if (name.isNotBlank()) Prefs.rvName = name.trim()
        lists.remove(dish)
        return ""
    }

    suspend fun report(id: Long) { Net.rpc("uno_review_report", JSONObject().put("p_id", id).put("p_device", Prefs.rvDevice).put("p_reason", "guest")) }
}
