package uz.uno.airways.ui

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import uz.uno.airways.data.Repo
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/** The web menu's own tap sounds (SFX in index.html): the same soft marimba notes and "bloops", synthesised once and played through SoundPool. */
object Sfx {
    private const val SR = 44100
    private var pool: SoundPool? = null
    private val ids = HashMap<String, Int>()
    private val ready = HashSet<Int>()

    private fun arr(sec: Double) = FloatArray(Math.ceil(SR * sec).toInt())
    private fun mallet(b: FloatArray, t0: Double, f: Double, dur: Double, peak: Double) {
        val s0 = (t0 * SR).toInt(); val n = ((dur + .05) * SR).toInt(); val att = .003 * SR
        for (i in 0 until n) {
            if (s0 + i >= b.size) break
            val tt = i.toDouble() / SR; val a = if (i < att) i / att else 1.0
            val v = sin(2 * PI * f * tt) * exp(-tt * 5.2 / dur) + .18 * sin(2 * PI * f * 3.99 * tt) * exp(-tt * 14 / dur) + .08 * sin(2 * PI * f * 2 * tt) * exp(-tt * 9 / dur)
            b[s0 + i] += (v * a * peak).toFloat()
        }
    }
    private fun bloop(b: FloatArray, t0: Double, f1: Double, f2: Double, dur: Double, peak: Double) {
        val s0 = (t0 * SR).toInt(); val n = (dur * SR).toInt(); var ph = 0.0; val att = .004 * SR
        for (i in 0 until n) {
            if (s0 + i >= b.size) break
            val k = i.toDouble() / n; val f = f1 * (f2 / f1).pow(sqrt(k)); ph += 2 * PI * f / SR
            val e = (if (i < att) i / att else 1.0) * (1 - k).pow(2.2)
            b[s0 + i] += (sin(ph) * e * peak).toFloat()
        }
    }
    private val defs: Map<String, () -> FloatArray> = mapOf(
        "tick" to { arr(.12).also { mallet(it, 0.0, 1174.66, .09, .16) } },
        "swipe" to { arr(.18).also { bloop(it, 0.0, 420.0, 640.0, .09, .16); mallet(it, .01, 1318.51, .12, .07) } },
        "dish" to { arr(.9).also { bloop(it, 0.0, 240.0, 480.0, .07, .20); mallet(it, .01, 659.25, .55, .34); mallet(it, .085, 987.77, .6, .26) } },
        "select" to { arr(.6).also { bloop(it, 0.0, 280.0, 520.0, .06, .14); mallet(it, .01, 783.99, .45, .28) } },
        "add" to { arr(.5).also { bloop(it, 0.0, 300.0, 700.0, .07, .26); bloop(it, .075, 380.0, 900.0, .07, .22); mallet(it, .13, 1046.5, .3, .12) } },
        "remove" to { arr(.25).also { bloop(it, 0.0, 620.0, 280.0, .12, .22) } },
        "order" to { arr(1.4).also { b -> listOf(523.25, 659.25, 783.99, 1046.5).forEachIndexed { i, f -> mallet(b, i * .1, f, .75, .26) }; bloop(b, 0.0, 260.0, 520.0, .07, .14) } },
        "waiter" to { arr(1.6).also { mallet(it, 0.0, 783.99, 1.0, .30); mallet(it, .3, 659.25, 1.1, .28) } },
    )

    private fun wav(b: FloatArray): ByteArray {
        val bb = ByteBuffer.allocate(44 + b.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        bb.put("RIFF".toByteArray()); bb.putInt(36 + b.size * 2); bb.put("WAVE".toByteArray()); bb.put("fmt ".toByteArray())
        bb.putInt(16); bb.putShort(1); bb.putShort(1); bb.putInt(SR); bb.putInt(SR * 2); bb.putShort(2); bb.putShort(16); bb.put("data".toByteArray()); bb.putInt(b.size * 2)
        for (v in b) { val c = v.coerceIn(-1f, 1f); bb.putShort((if (c < 0) c * 32768 else c * 32767).toInt().toShort()) }
        return bb.array()
    }

    fun init(c: Context) {
        if (pool != null) return
        val p = SoundPool.Builder().setMaxStreams(4).setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).build()
        p.setOnLoadCompleteListener { _, id, status -> if (status == 0) ready += id }
        pool = p
        Thread {
            val dir = File(c.cacheDir, "sfx").apply { mkdirs() }
            defs.forEach { (k, gen) ->
                val f = File(dir, "$k.wav")
                try { if (!f.exists() || f.length() < 100) FileOutputStream(f).use { it.write(wav(gen())) }; ids[k] = p.load(f.absolutePath, 1) } catch (_: Exception) {}
            }
        }.start()
    }

    /** the admin can switch sounds off (settings.soundOn) */
    fun play(k: String) {
        if (!Repo.settings.value.raw.optBoolean("soundOn", true)) return
        val id = ids[k] ?: return
        if (id in ready) pool?.play(id, .9f, .9f, 1, 0, 1f)
    }
}
