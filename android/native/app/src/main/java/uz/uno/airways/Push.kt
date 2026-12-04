package uz.uno.airways

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Instant push through Firebase (when the build has google-services.json). The phone tells the server its push token,
 *  its mode (guest / waiter / tablet …) and, on a waiter phone, the waiter's session — so the rotation reaches only waiters.
 *  The 15-minute NewsJob stays as a backup; both remember the last message id, so nothing is shown twice. */
object Push {
    private fun on() = BuildConfig.FCM_APP.isNotBlank()

    fun init(c: Context) {
        if (!on()) return
        try {
            if (FirebaseApp.getApps(c).isEmpty()) {
                FirebaseApp.initializeApp(c, FirebaseOptions.Builder()
                    .setApplicationId(BuildConfig.FCM_APP).setApiKey(BuildConfig.FCM_KEY)
                    .setProjectId(BuildConfig.FCM_PROJECT).setGcmSenderId(BuildConfig.FCM_SENDER).build())
            }
            register(c)
        } catch (_: Exception) {}
    }

    /** send (again) the token with the current mode — call after the device mode or the waiter login changes */
    fun register(c: Context) {
        if (!on()) return
        try {
            FirebaseMessaging.getInstance().token.addOnSuccessListener { t -> if (!t.isNullOrBlank()) send(c.applicationContext, t) }
        } catch (_: Exception) {}
    }

    fun send(c: Context, token: String) {
        Thread {
            try {
                val p = c.getSharedPreferences("uno", Context.MODE_PRIVATE)
                val waiter = p.getString("deviceMode", "") == "waiter"
                val mode = when {
                    waiter -> "waiter"
                    !p.getString("deviceMode", "").isNullOrBlank() -> p.getString("deviceMode", "")!!
                    p.getBoolean("kiosk", false) -> "kiosk"
                    else -> "guest"
                }
                val lang = p.getString("lang", "").let { if (it.isNullOrBlank()) java.util.Locale.getDefault().language else it }
                val body = JSONObject()
                    .put("p_token", token).put("p_platform", "android").put("p_device", p.getString("device", "") ?: "")
                    .put("p_mode", mode).put("p_waiter", if (waiter) p.getString("waiterToken", "") ?: "" else "")
                    .put("p_lang", if (lang == "ru") "ru" else "uz")
                val h = URL(BuildConfig.SB_URL + "/rest/v1/rpc/uno_push_register").openConnection() as HttpURLConnection
                h.connectTimeout = 15000; h.readTimeout = 15000; h.requestMethod = "POST"; h.doOutput = true
                h.setRequestProperty("apikey", BuildConfig.SB_KEY); h.setRequestProperty("Authorization", "Bearer " + BuildConfig.SB_KEY)
                h.setRequestProperty("Content-Type", "application/json")
                h.outputStream.use { it.write(body.toString().toByteArray()) }
                h.responseCode; h.disconnect()
            } catch (_: Exception) {}
        }.start()
    }
}

class PushService : FirebaseMessagingService() {
    override fun onNewToken(token: String) { Push.send(applicationContext, token) }

    override fun onMessageReceived(m: RemoteMessage) {
        val d = m.data
        val id = d["id"]?.toLongOrNull() ?: 0L
        val p = getSharedPreferences("uno_news", MODE_PRIVATE)
        synchronized(NewsJob::class.java) {
            if (id > 0 && id <= p.getLong("pushLast", -1) && d["kind"] != "rot") return      // the 15-minute check already showed it
            if (id > p.getLong("pushLast", -1)) p.edit().putLong("pushLast", id).apply()
        }
        val rot = d["kind"] == "rot"
        NewsJob.show(this, if (rot) NewsJob.CH_ROT else NewsJob.CH, if (rot) 7000 else 5000 + (id % 1000).toInt(),
            d["title"] ?: "UNO Airways", d["body"] ?: "", rot)
    }
}
