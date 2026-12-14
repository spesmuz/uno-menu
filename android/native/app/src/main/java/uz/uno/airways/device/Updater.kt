package uz.uno.airways.device

import android.app.Activity
import android.app.AlertDialog
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.widget.Toast
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONObject
import uz.uno.airways.BuildConfig
import uz.uno.airways.data.Net
import uz.uno.airways.data.Prefs
import java.io.File
import java.security.MessageDigest
import java.util.Calendar

/**
 * Self-update of the sideloaded APK (never in the Play build: BuildConfig.SIDELOAD is false there).
 * Every few hours the app reads version.json next to UNO-Airways.apk in the GitHub release; a newer build is downloaded
 * in the background and checked against its SHA-256 (Android also refuses an APK signed with another key).
 *  - kiosk tablets where the app is device owner: installed silently once nobody has touched the screen for 10 minutes
 *    (or at night), then the app starts again by itself;
 *  - every other device: one question «Yangi versiya — O'rnatish / Keyinroq» (Android always asks there).
 */
object Updater {
    private const val BASE = "https://github.com/spesmuz/uno-menu/releases/download/apk-native/"
    private const val CHECK_EVERY = 3 * 3600_000L
    private const val IDLE = 10 * 60_000L
    @Volatile var lastTouch = System.currentTimeMillis()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val h = Handler(Looper.getMainLooper())
    private var cur: Activity? = null
    private var busy = false
    private var asking: AlertDialog? = null
    private var readyRun = 0

    private fun enabled() = BuildConfig.SIDELOAD
    private fun myRun() = BuildConfig.VERSION_CODE - 2000
    private fun dir(c: Context) = File(c.filesDir, "upd").apply { mkdirs() }
    private fun apk(c: Context) = File(dir(c), "uno.apk")

    fun touched() { lastTouch = System.currentTimeMillis() }

    private val loop = object : Runnable {
        override fun run() { cur?.let { tick(it) }; h.postDelayed(this, 5 * 60_000L) }
    }

    /** from onResume of every screen */
    fun resumed(a: Activity) {
        if (!enabled()) return
        cur = a; h.removeCallbacks(loop); h.postDelayed(loop, 5 * 60_000L)
        // back from Android's «allow» / «install» window: lock the tablet again
        if (Kiosk.awayUntil != 0L) { Kiosk.awayUntil = 0L; if (Kiosk.on()) h.postDelayed({ cur?.let { Kiosk.pin(it, force = true) } }, 600) }
        // the update is installed: drop the old file
        if (readyRun in 1..myRun()) readyRun = 0
        // started again with an APK already downloaded: look at it now instead of in 3 hours
        if (readyRun == 0 && apk(a).exists()) Prefs.updChecked = 0L
        tick(a)
    }

    fun paused(a: Activity) { if (cur === a) { cur = null; h.removeCallbacks(loop) }; asking?.let { if (it.ownerActivity === a) { try { it.dismiss() } catch (_: Exception) {}; asking = null } } }

    private fun tick(a: Activity) {
        if (busy) return
        if (readyRun > myRun() && apk(a).exists()) { offer(a); return }
        if (System.currentTimeMillis() - Prefs.updChecked < CHECK_EVERY) return
        busy = true
        scope.launch {
            try {
                val run = withContext(Dispatchers.IO) { fetch(a.applicationContext) }
                if (run > 0) { readyRun = run; cur?.let { offer(it) } }
            } catch (_: Exception) {
            } finally { busy = false }
        }
    }

    /** returns the build number of a downloaded, verified newer APK, or 0 */
    private fun fetch(c: Context): Int {
        val r = Net.client.newCall(Request.Builder().url(BASE + "version.json?t=" + System.currentTimeMillis()).header("Cache-Control", "no-cache").build()).execute()
        val j = r.use { if (!it.isSuccessful) return 0; JSONObject(it.body?.string().orEmpty()) }
        Prefs.updChecked = System.currentTimeMillis()
        val run = j.optInt("run"); val sha = j.optString("sha256").lowercase()
        val f = apk(c)
        if (run <= myRun() || sha.length != 64) { f.delete(); return 0 }
        if (f.exists() && sha256(f) == sha) return run
        val tmp = File(dir(c), "dl.part"); tmp.delete()
        Net.client.newCall(Request.Builder().url(BASE + "UNO-Airways.apk").build()).execute().use { res ->
            if (!res.isSuccessful) return 0
            res.body!!.byteStream().use { inp -> tmp.outputStream().use { inp.copyTo(it, 64 * 1024) } }
        }
        if (sha256(tmp) != sha) { tmp.delete(); return 0 }
        f.delete(); tmp.renameTo(f)
        return run
    }

    private fun sha256(f: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        f.inputStream().use { s -> val b = ByteArray(64 * 1024); while (true) { val n = s.read(b); if (n < 0) break; md.update(b, 0, n) } }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun night(): Boolean { val hr = Calendar.getInstance().get(Calendar.HOUR_OF_DAY); return hr in 3..6 }

    private fun offer(a: Activity) {
        if (a.isFinishing) return
        if (Kiosk.owner(a)) {
            // nobody is using the tablet: install now (the guest never sees the restart)
            if (System.currentTimeMillis() - lastTouch >= IDLE || night()) install(a)
            return
        }
        if (asking != null || System.currentTimeMillis() < Prefs.updSnooze) return
        val v = "2.$readyRun"
        val needAllow = Build.VERSION.SDK_INT >= 26 && !a.packageManager.canRequestPackageInstalls()
        val msg = "UNO Airways ilovasining yangi versiyasi ($v) yuklab olindi." +
            (if (needAllow) "\n\nO'rnatish uchun bir marta ruxsat bering: keyingi oynada «Ushbu manbaga ruxsat berish»ni yoqing va orqaga qayting." else "")
        try {
            asking = AlertDialog.Builder(a).setTitle("Yangi versiya")
                .setMessage(msg)
                .setPositiveButton(if (needAllow) "Ruxsat berish" else "O'rnatish") { _, _ ->
                    asking = null
                    if (needAllow) { unpin(a); try { a.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + a.packageName))) } catch (_: Exception) { Kiosk.awayUntil = 0L } }
                    else install(a)
                }
                .setNegativeButton("Keyinroq") { _, _ -> asking = null; Prefs.updSnooze = System.currentTimeMillis() + 6 * 3600_000L }
                .setOnCancelListener { asking = null; Prefs.updSnooze = System.currentTimeMillis() + 3600_000L }
                .create().also { it.setOwnerActivity(a); it.show() }
        } catch (_: Exception) { asking = null }
    }

    /** screen pinning blocks other apps' windows (Settings, the installer): unpin for a few minutes, re-pinned on return */
    private fun unpin(a: Activity) {
        if (!Kiosk.on() || Kiosk.owner(a)) return
        Kiosk.awayUntil = System.currentTimeMillis() + 5 * 60_000L
        try { a.stopLockTask() } catch (_: Exception) {}
    }

    private fun install(a: Activity) {
        val f = apk(a); if (!f.exists()) return
        try {
            val pi = a.packageManager.packageInstaller
            val p = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            p.setAppPackageName(a.packageName)
            if (Build.VERSION.SDK_INT >= 31) p.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            // a screen-pinned tablet (not device owner) would block Android's install window
            if (!Kiosk.owner(a)) unpin(a)
            val id = pi.createSession(p)
            pi.openSession(id).use { s ->
                f.inputStream().use { inp -> s.openWrite("uno.apk", 0, f.length()).use { out -> inp.copyTo(out, 64 * 1024); s.fsync(out) } }
                val i = Intent(a, UpdReceiver::class.java).setAction(UpdReceiver.ACT)
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                s.commit(PendingIntent.getBroadcast(a, 7301, i, flags).intentSender)
            }

        } catch (e: Exception) {
            try { Toast.makeText(a, "Yangilanmadi: " + (e.message ?: ""), Toast.LENGTH_LONG).show() } catch (_: Exception) {}
        }
    }
}

/** the installer's answer: Android's own «Install?» window when it needs the user, or an error */
class UpdReceiver : BroadcastReceiver() {
    companion object { const val ACT = "uz.uno.airways.UPD_STATUS" }
    override fun onReceive(c: Context, i: Intent) {
        when (i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION") val confirm = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
                try { c.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
            }
            PackageInstaller.STATUS_SUCCESS -> {}
            else -> {
                val m = i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE).orEmpty()
                if (i.getIntExtra(PackageInstaller.EXTRA_STATUS, 0) != PackageInstaller.STATUS_FAILURE_ABORTED)
                    try { Toast.makeText(c, "Yangilanmadi. $m", Toast.LENGTH_LONG).show() } catch (_: Exception) {}
            }
        }
    }
}
