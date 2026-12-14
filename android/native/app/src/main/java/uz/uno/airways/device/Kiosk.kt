package uz.uno.airways.device

import android.app.Activity
import android.app.ActivityManager
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.view.WindowManager
import uz.uno.airways.AdminReceiver
import uz.uno.airways.MainActivity
import uz.uno.airways.NewsJob
import uz.uno.airways.data.Prefs

/** Kiosk lock of the restaurant's own tablets (same behaviour as the old app: screen pinning, or a full lock when the app is device owner). */
object Kiosk {
    var exiting = false
    private var lastPin = 0L
    var repin = false
    /** the app's own update: Android's «allow this source» / «install» windows are open, so the screen is not re-pinned meanwhile */
    @Volatile var awayUntil = 0L

    private fun dpm(c: Context) = c.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
    private fun admin(c: Context) = ComponentName(c, AdminReceiver::class.java)

    fun on() = Prefs.kiosk
    fun owner(c: Context) = try { dpm(c).isDeviceOwnerApp(c.packageName) } catch (_: Exception) { false }
    fun mode(c: Context) = if (!on()) "off" else if (owner(c)) "owner" else "pin"

    /** the screen stays on only on kiosk tablets and waiter phones */
    fun screenOn(a: Activity) {
        if (Prefs.kiosk || Prefs.awake) a.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else a.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun homeAlias(c: Context, on: Boolean) = try {
        c.packageManager.setComponentEnabledSetting(ComponentName(c, c.packageName + ".HomeAlias"),
            if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
    } catch (_: Exception) {}

    private fun dialer(c: Context): String? = try { (c.getSystemService(Context.TELECOM_SERVICE) as android.telecom.TelecomManager).defaultDialerPackage } catch (_: Exception) { null }

    /** full kiosk (device owner): nothing can leave the app, status bar off, the app is the home screen; calls still ring */
    fun setupOwner(a: Activity) {
        if (!owner(a) || !on()) return
        val d = dpm(a); val ad = admin(a)
        try { d.setLockTaskPackages(ad, listOfNotNull(a.packageName, dialer(a)).toTypedArray()) } catch (_: Exception) {}
        try { if (Build.VERSION.SDK_INT >= 28) d.setLockTaskFeatures(ad, DevicePolicyManager.LOCK_TASK_FEATURE_NONE) } catch (_: Exception) {}
        try {
            val f = IntentFilter(Intent.ACTION_MAIN).apply { addCategory(Intent.CATEGORY_HOME); addCategory(Intent.CATEGORY_DEFAULT) }
            d.addPersistentPreferredActivity(ad, f, ComponentName(a, MainActivity::class.java))
        } catch (_: Exception) {}
        try { d.setStatusBarDisabled(ad, true) } catch (_: Exception) {}
    }

    fun pin(a: Activity, force: Boolean = false) {
        if (exiting || !on()) return
        val now = System.currentTimeMillis()
        if (now < awayUntil) return
        if (!force && now - lastPin < 4000) return
        lastPin = now
        try {
            val am = a.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            if (am.lockTaskModeState == ActivityManager.LOCK_TASK_MODE_NONE) a.startLockTask()
        } catch (_: Exception) {}
    }

    fun set(a: Activity, on: Boolean) {
        Prefs.kiosk = on
        screenOn(a)
        /* phones check for push messages about every 15 min; kiosk tablets don't (a waiter phone does: it gets the rotation) */
        if (on && Prefs.deviceMode != "waiter") NewsJob.cancel(a) else NewsJob.schedule(a)
        homeAlias(a, on)
        if (on) { exiting = false; lastPin = 0; setupOwner(a); pin(a) }
        else {
            if (owner(a)) {
                try { dpm(a).clearPackagePersistentPreferredActivities(admin(a), a.packageName) } catch (_: Exception) {}
                try { dpm(a).setStatusBarDisabled(admin(a), false) } catch (_: Exception) {}
            }
            try { a.stopLockTask() } catch (_: Exception) {}
        }
    }

    private fun openOtherHome(a: Activity) {
        try {
            val h = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
            for (ri in a.packageManager.queryIntentActivities(h, 0)) {
                val ai = ri.activityInfo ?: continue
                if (ai.packageName == a.packageName) continue
                a.startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).setClassName(ai.packageName, ai.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return
            }
        } catch (_: Exception) {}
        try { a.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
    }

    /** leave the app (admin: "Ilovadan chiqish"); full = also stop being the device owner */
    fun leave(a: Activity, full: Boolean) {
        exiting = true
        if (owner(a)) {
            try { dpm(a).clearPackagePersistentPreferredActivities(admin(a), a.packageName) } catch (_: Exception) {}
            try { dpm(a).setStatusBarDisabled(admin(a), false) } catch (_: Exception) {}
        }
        try { a.stopLockTask() } catch (_: Exception) {}
        if (full) {
            if (owner(a)) try { @Suppress("DEPRECATION") dpm(a).clearDeviceOwnerApp(a.packageName) } catch (_: Exception) {}
            try { a.startActivity(Intent(Settings.ACTION_HOME_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) { openOtherHome(a) }
        } else openOtherHome(a)
        a.finishAffinity()
    }

    /** dock app (phone, SMS, Plus…) opened from the door terminal while locked */
    fun allowApps(a: Activity, extra: List<String?>) {
        if (!on()) return
        if (owner(a)) {
            val l = mutableListOf(a.packageName); dialer(a)?.let { l += it }
            try { android.provider.Telephony.Sms.getDefaultSmsPackage(a)?.let { l += it } } catch (_: Exception) {}
            extra.filterNotNull().forEach { l += it }
            try { dpm(a).setLockTaskPackages(admin(a), l.distinct().toTypedArray()) } catch (_: Exception) {}
        } else {
            try { a.stopLockTask() } catch (_: Exception) {}
            lastPin = 0; repin = true
        }
    }

    /* ---- waiter phone alarm: loud ringtone + vibration until the call is accepted ---- */
    private var alarmPlayer: MediaPlayer? = null
    private var alarmVol = -1
    fun alarm(c: Context, on: Boolean) {
        val am = c.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        @Suppress("DEPRECATION") val vib = c.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        if (on) {
            if (alarmPlayer != null) return
            try { alarmVol = am.getStreamVolume(AudioManager.STREAM_ALARM); am.setStreamVolume(AudioManager.STREAM_ALARM, am.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0) } catch (_: Exception) { alarmVol = -1 }
            try {
                val u = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM) ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                alarmPlayer = MediaPlayer().apply {
                    setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                    setDataSource(c, u); isLooping = true; prepare(); start()
                }
            } catch (_: Exception) { alarmPlayer = null }
            try {
                val p = longArrayOf(0, 900, 500)
                if (Build.VERSION.SDK_INT >= 26) vib.vibrate(VibrationEffect.createWaveform(p, 0)) else @Suppress("DEPRECATION") vib.vibrate(p, 0)
            } catch (_: Exception) {}
        } else {
            try { alarmPlayer?.stop(); alarmPlayer?.release() } catch (_: Exception) {}
            alarmPlayer = null
            try { vib.cancel() } catch (_: Exception) {}
            if (alarmVol >= 0) { try { am.setStreamVolume(AudioManager.STREAM_ALARM, alarmVol, 0) } catch (_: Exception) {}; alarmVol = -1 }
        }
    }
}
