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
    var theme: String get() = s("theme", "classic") ; set(v) = put("theme", v)
    private fun sysLang(): String = if (java.util.Locale.getDefault().language == "ru") "ru" else "uz"

    val device: String get() {
        var d = s("device"); if (d.isBlank()) { d = UUID.randomUUID().toString(); put("device", d) }; return d
    }

    var name: String get() = s("name"); set(v) = put("name", v)
    /* the guest AI chat's device id (rate limits per phone) */
    var gdev: String get() = s("gdev"); set(v) = put("gdev", v)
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
    /* the zone + table the waiter picked on unlock: {"zone","t","at"} (ui/ZonePick.kt) */
    var tablePick: String get() = s("tablePick"); set(v) { p.edit().apply { if (v.isBlank()) remove("tablePick") else putString("tablePick", v) }.commit() }
    /* the staff role is written to disk at once (commit): the phone may be closed right after the admin sets it */
    var deviceMode: String get() = s("deviceMode"); set(v) { p.edit().apply { if (v.isBlank()) remove("deviceMode") else putString("deviceMode", v) }.commit() }
    var kiosk: Boolean get() = p.getBoolean("kiosk", false); set(v) = p.edit().putBoolean("kiosk", v).commit().let { }
    var awake: Boolean get() = p.getBoolean("awake", false); set(v) = p.edit().putBoolean("awake", v).apply()
    /** tablet screen brightness for this app's window: -1 = the system's own setting */
    var bright: Float get() = p.getFloat("bright", -1f); set(v) = p.edit().putFloat("bright", v).apply()
    /** self-update (sideloaded APK): last check, and «Keyinroq» on the install question */
    var updChecked: Long get() = p.getLong("updChecked", 0L); set(v) = p.edit().putLong("updChecked", v).apply()
    var updSnooze: Long get() = p.getLong("updSnooze", 0L); set(v) = p.edit().putLong("updSnooze", v).apply()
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

    /* reviews: anonymous device key (hex, like the web's uno_dev), my name, cached rating sums, blocked authors, reported reviews */
    val rvDevice: String get() {
        var d = s("rvDev"); if (d.isBlank()) { val r = java.security.SecureRandom(); d = (0 until 12).joinToString("") { "%02x".format(r.nextInt(256)) }; put("rvDev", d) }; return d
    }
    fun rvDeviceReset() = put("rvDev", null)
    var rvName: String get() = s("rvName"); set(v) = put("rvName", v)
    var rvSum: String get() = s("rvSum"); set(v) = put("rvSum", v)
    var rvBlocked: Set<String> get() = p.getStringSet("rvBlocked", emptySet()) ?: emptySet(); set(v) = p.edit().putStringSet("rvBlocked", v).apply()
    var rvReported: Set<String> get() = p.getStringSet("rvReported", emptySet()) ?: emptySet(); set(v) = p.edit().putStringSet("rvReported", v).apply()

    /* profile extras (same meaning as the web's uno_photo, uno_refSet, uno_bgift, uno_custSynced) */
    var photo: String get() = s("photo"); set(v) = put("photo", v.ifBlank { null })
    var refSet: Boolean get() = p.getBoolean("refSet", false); set(v) = p.edit().putBoolean("refSet", v).apply()
    var dlvAddr: String get() = s("dlvAddr"); set(v) = put("dlvAddr", v)
}
