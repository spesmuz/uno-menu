package uz.uno.airways.data

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** Everything this device remembers. The keys the old WebView app used ("kiosk", "awake", "exit_pin") stay the same,
 *  so a tablet keeps its kiosk lock and exit PIN after the update. */
object Prefs {
    private lateinit var p: SharedPreferences
    fun init(c: Context) { p = c.getSharedPreferences("uno", Context.MODE_PRIVATE) }

    private fun s(k: String, d: String = "") = p.getString(k, d) ?: d
    private fun put(k: String, v: String?) = p.edit().apply { if (v == null) remove(k) else putString(k, v) }.apply()

    var lang: String get() = s("lang", "").ifBlank { sysLang() } ; set(v) = put("lang", v)
    private fun sysLang(): String = when (java.util.Locale.getDefault().language) { "ru" -> "ru"; "en" -> "en"; else -> "uz" }

    val device: String get() {
        var d = s("device"); if (d.isBlank()) { d = UUID.randomUUID().toString(); put("device", d) }; return d
    }

    var name: String get() = s("name"); set(v) = put("name", v)
    var phone: String get() = s("phone", "+998 "); set(v) = put("phone", v)
    var custSynced: Boolean get() = p.getBoolean("custSynced", false); set(v) = p.edit().putBoolean("custSynced", v).apply()
    var savedKey: String get() = s("savedKey"); set(v) = put("savedKey", v)
    var bday: String get() = s("bday"); set(v) = put("bday", v.ifBlank { null })
    var bdayLocked: Boolean get() = p.getBoolean("bdayLocked", false); set(v) = p.edit().putBoolean("bdayLocked", v).apply()
    var giftOpened: String get() = s("giftOpened"); set(v) = put("giftOpened", v)
    var newsSeen: String get() = s("newsSeen"); set(v) = put("newsSeen", v)
    var remind: Boolean get() = p.getBoolean("remind", true); set(v) = p.edit().putBoolean("remind", v).apply()

    /* device set-up mirrored from the admin panel (web screen inside the app) */
    var table: String get() = s("table"); set(v) = put("table", v.ifBlank { null })
    var deviceMode: String get() = s("deviceMode"); set(v) = put("deviceMode", v.ifBlank { null })
    var kiosk: Boolean get() = p.getBoolean("kiosk", false); set(v) = p.edit().putBoolean("kiosk", v).commit().let { }
    var awake: Boolean get() = p.getBoolean("awake", false); set(v) = p.edit().putBoolean("awake", v).apply()
    var exitPin: String get() = s("exit_pin", "0000"); set(v) = p.edit().putString("exit_pin", v).commit().let { }

    /* cart: dish id -> qty */
    var cart: Map<String, Int>
        get() = try { val o = JSONObject(s("cart", "{}")); o.keys().asSequence().associateWith { o.optInt(it) }.filterValues { it > 0 } } catch (_: Exception) { emptyMap() }
        set(v) { val o = JSONObject(); v.filterValues { it > 0 }.forEach { (k, q) -> o.put(k, q) }; put("cart", o.toString()) }

    /* my bookings (shown in the Bron tab) */
    var bookings: JSONArray
        get() = try { JSONArray(s("bookings", "[]")) } catch (_: Exception) { JSONArray() }
        set(v) = put("bookings", v.toString())

    /* cached menu (works offline and opens instantly) */
    var menuCache: String get() = s("menuCache"); set(v) = put("menuCache", v)
    var voptCache: String get() = s("voptCache"); set(v) = put("voptCache", v)
}
