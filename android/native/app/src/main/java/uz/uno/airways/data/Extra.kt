package uz.uno.airways.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

/** halls and events (afisha) the admin keeps as docs halls/... and events/... (loadExtra in the web) */
object Extra {
    data class Hall(val id: String, val raw: JSONObject) { val cap get() = raw.optDouble("cap", 0.0).toInt(); fun name(l: String) = raw.loc("name", l); fun desc(l: String) = raw.loc("desc", l); val img get() = raw.optString("imgId") }
    data class Ev(val id: String, val raw: JSONObject) { val date get() = raw.optString("date"); val time get() = raw.optString("time"); fun title(l: String) = raw.loc("title", l); fun text(l: String) = raw.loc("text", l); val img get() = raw.optString("imgId") }

    var halls by mutableStateOf<List<Hall>>(emptyList()); private set
    var events by mutableStateOf<List<Ev>>(emptyList()); private set
    var loaded by mutableStateOf(false); private set

    suspend fun load() {
        val r = Net.get(Net.docsUrl("or=(path.like.halls/*,path.like.events/*)"))
        val a = r.arr() ?: return
        if (!r.ok) return
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = TimeZone.getTimeZone("Asia/Tashkent") }.format(Date())
        val h = ArrayList<Hall>(); val e = ArrayList<Ev>()
        for (i in 0 until a.length()) {
            val row = a.optJSONObject(i) ?: continue
            val p = row.optString("path"); val d = row.optJSONObject("data") ?: continue
            if (d.optBoolean("hidden")) continue
            if (p.startsWith("halls/")) h += Hall(p.removePrefix("halls/"), d)
            else if (p.startsWith("events/") && d.optString("date") >= today) e += Ev(p.removePrefix("events/"), d)
        }
        halls = h.sortedWith(compareBy<Hall>({ it.raw.optDouble("order", 0.0) }, { -it.cap }))
        events = e.sortedBy { it.date + it.time }.take(12)
        loaded = true
    }
}
