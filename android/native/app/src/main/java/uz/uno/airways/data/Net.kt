package uz.uno.airways.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.BuildConfig
import java.util.concurrent.TimeUnit

/** Supabase REST with the public (publishable) key — the same calls the web menu and the iPhone app make. */
object Net {
    val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(25, TimeUnit.SECONDS)
        .build()
    private val JSON = "application/json; charset=utf-8".toMediaType()

    class Res(val code: Int, val body: String) {
        val ok get() = code in 200..299
        fun obj(): JSONObject? = try { JSONObject(body) } catch (_: Exception) { null }
        fun arr(): JSONArray? = try { JSONArray(body) } catch (_: Exception) { null }
        /** Postgres error text (e.g. "bday_locked", "too_soon") */
        val message: String get() = obj()?.optString("message").orEmpty().ifEmpty { body.take(200) }
    }

    private fun Request.Builder.sb(): Request.Builder =
        header("apikey", BuildConfig.SB_KEY).header("Authorization", "Bearer " + BuildConfig.SB_KEY)

    suspend fun get(url: String, supabase: Boolean = true): Res = withContext(Dispatchers.IO) {
        try {
            val b = Request.Builder().url(url).header("Cache-Control", "no-cache")
            if (supabase) b.sb()
            client.newCall(b.build()).execute().use { Res(it.code, it.body?.string().orEmpty()) }
        } catch (e: Exception) { Res(0, e.message.orEmpty()) }
    }

    suspend fun rpc(fn: String, args: JSONObject = JSONObject()): Res = post(BuildConfig.SB_URL + "/rest/v1/rpc/" + fn, args.toString())

    /** insert one row and get it back (e.g. a waiter call: its id) */
    suspend fun insert(table: String, row: JSONObject, select: String = "id"): Res =
        post(BuildConfig.SB_URL + "/rest/v1/" + table + "?select=" + select, row.toString(), prefer = "return=representation")

    private suspend fun post(url: String, body: String, prefer: String? = null): Res = withContext(Dispatchers.IO) {
        try {
            val b = Request.Builder().url(url).sb().post(body.toRequestBody(JSON))
            if (prefer != null) b.header("Prefer", prefer)
            client.newCall(b.build()).execute().use { Res(it.code, it.body?.string().orEmpty()) }
        } catch (e: Exception) { Res(0, e.message.orEmpty()) }
    }

    fun docsUrl(filter: String) = BuildConfig.SB_URL + "/rest/v1/uno_docs?select=path,data&" + filter
}
