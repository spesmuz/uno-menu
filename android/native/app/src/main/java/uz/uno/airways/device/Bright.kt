package uz.uno.airways.device

import android.app.Activity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import uz.uno.airways.data.Prefs

/** Screen brightness of the restaurant tablet, set with the ☀ button in tablet mode. Only this app's window changes
 *  (no system permission needed); -1 = follow the tablet's own setting. Kept across restarts. */
object Bright {
    var level by mutableFloatStateOf(-1f)
    private var act: Activity? = null

    fun init() { level = Prefs.bright }

    fun apply(a: Activity) {
        act = a
        val v = level
        try { a.window.attributes = a.window.attributes.also { it.screenBrightness = if (v < 0f) -1f else v.coerceIn(.03f, 1f) } } catch (_: Exception) {}
    }

    fun set(v: Float) { level = v; Prefs.bright = v; act?.let { apply(it) } }

    /** what the screen is at now (0..1), for the slider's start position */
    fun current(a: Activity?): Float {
        if (level >= 0f) return level
        return try { android.provider.Settings.System.getInt(a?.contentResolver, android.provider.Settings.System.SCREEN_BRIGHTNESS) / 255f } catch (_: Exception) { .6f }
    }
}
