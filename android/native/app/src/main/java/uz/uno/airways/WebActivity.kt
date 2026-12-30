package uz.uno.airways

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Base64
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.WindowInsets
import android.webkit.*
import android.widget.FrameLayout
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import uz.uno.airways.data.Prefs
import uz.uno.airways.device.Kiosk
import java.io.File
import java.io.FileOutputStream

/**
 * Staff screens that are still web pages: admin panel, attendance terminal (davomat.html), waiter phone (ofitsiant.html) and UNO AI.
 * The page talks to the phone through the same "UnoKiosk" bridge as the old app, so nothing changes on the web side.
 * When the admin goes back to the menu, this screen closes and the native menu is shown again.
 */
class WebActivity : Activity() {
    companion object {
        const val EXTRA_PAGE = "page"     // "admin" | "ai" | "waiter" | "att" | "kassa"
        fun open(a: Activity, page: String) {
            a.startActivity(Intent(a, WebActivity::class.java).putExtra(EXTRA_PAGE, page))
            a.overridePendingTransition(0, 0)
        }
        fun urlFor(page: String) = when (page) {
            "waiter" -> BuildConfig.SITE_URL + "ofitsiant.html"
            "att" -> BuildConfig.SITE_URL + "davomat.html"
            "cleaner", "chef" -> BuildConfig.SITE_URL + "ofitsiant.html"   // cleaning staff / chef: tasks, chat and profile
            "ai" -> BuildConfig.SITE_URL + "?app=android&lang=" + Prefs.lang + "#ai"
            "kassa" -> BuildConfig.SITE_URL + "?app=android&lang=" + Prefs.lang + "#kassa"
            "buyer" -> BuildConfig.SITE_URL + "xarajat.html"   // xarajatchi phone
            else -> BuildConfig.SITE_URL + "?app=android&lang=" + Prefs.lang + "#admin"
        }
        private const val PICK = 7; private const val CAM = 9; private const val GEO = 12; private const val SHOT = 31
    }

    private lateinit var web: WebView
    private var cover: View? = null

    /** the logo on the app's dark background until the page has drawn itself */
    private fun buildCover(): View {
        val d = resources.displayMetrics.density
        val box = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL; gravity = android.view.Gravity.CENTER
            setBackgroundColor(Color.parseColor("#0A0908")); isClickable = true
        }
        box.addView(android.widget.ImageView(this).apply { setImageResource(R.drawable.uno_logo); alpha = .95f }, android.widget.LinearLayout.LayoutParams((110 * d).toInt(), (110 * d).toInt()))
        box.addView(android.widget.ProgressBar(this).apply {
            isIndeterminate = true
            indeterminateTintList = android.content.res.ColorStateList.valueOf(Color.parseColor("#E8B04B"))
        }, android.widget.LinearLayout.LayoutParams((34 * d).toInt(), (34 * d).toInt()).apply { topMargin = (26 * d).toInt() })
        return box
    }
    private fun hideCover() {
        val c = cover ?: return; cover = null
        c.animate().alpha(0f).setDuration(220).withEndAction { c.visibility = View.GONE }.start()
    }
    private lateinit var page: String
    private val h = Handler(Looper.getMainLooper())
    private var loading = false
    private var fileCb: ValueCallback<Array<Uri>>? = null
    private val site = BuildConfig.SITE_URL

    private val watchdog = Runnable { if (loading) { loading = false; try { web.stopLoading() } catch (_: Exception) {}; showOffline() } }
    private val pinLater = Runnable { Kiosk.pin(this, force = true) }

    private fun has(p: String) = Build.VERSION.SDK_INT < 23 || checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED
    private fun ui(r: () -> Unit) = runOnUiThread(r)

    @SuppressLint("SetJavaScriptEnabled", "JavascriptInterface")
    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        page = intent.getStringExtra(EXTRA_PAGE) ?: "admin"
        Kiosk.screenOn(this); Kiosk.setupOwner(this); immersive()
        window.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(Color.parseColor("#0A0908")))   // no black flash while it opens
        web = WebView(this).apply { setBackgroundColor(Color.parseColor("#0A0908")); isVerticalScrollBarEnabled = false; isHorizontalScrollBarEnabled = false }
        cover = buildCover()
        val root = FrameLayout(this).apply { setBackgroundColor(Color.parseColor("#0A0908")); addView(web, FrameLayout.LayoutParams(-1, -1)); addView(cover, FrameLayout.LayoutParams(-1, -1)) }
        setContentView(root)
        /* the bars are hidden like in the menu (no jump when the page opens); keep clear of the camera cut-out and the keyboard */
        /* the top always keeps clear of the status bar strip and the camera hole, even while the bar is hidden
           (on some phones the page header slid under the front camera); all Android versions via the compat insets */
        androidx.core.view.ViewCompat.setOnApplyWindowInsetsListener(root) { v, ins ->
            val bar = ins.getInsetsIgnoringVisibility(androidx.core.view.WindowInsetsCompat.Type.statusBars())
            val cut = ins.getInsets(androidx.core.view.WindowInsetsCompat.Type.displayCutout())
            val sys = ins.getInsets(androidx.core.view.WindowInsetsCompat.Type.systemBars())
            val ime = ins.getInsets(androidx.core.view.WindowInsetsCompat.Type.ime())
            v.setPadding(maxOf(cut.left, sys.left), maxOf(bar.top, cut.top, sys.top), maxOf(cut.right, sys.right), maxOf(ime.bottom, sys.bottom, cut.bottom))
            androidx.core.view.WindowInsetsCompat.CONSUMED
        }
        web.settings.apply {
            javaScriptEnabled = true; domStorageEnabled = true; @Suppress("DEPRECATION") databaseEnabled = true
            textZoom = 100   // the pages size their text to the screen themselves
            mediaPlaybackRequiresUserGesture = false; setGeolocationEnabled(true)
            allowFileAccess = false; allowContentAccess = true; cacheMode = WebSettings.LOAD_DEFAULT
            textZoom = 100; setSupportZoom(false)
        }
        web.overScrollMode = View.OVER_SCROLL_NEVER
        web.webViewClient = object : WebViewClient() {
            override fun onReceivedError(v: WebView, r: WebResourceRequest, e: WebResourceError) {
                if (r.isForMainFrame) { loading = false; h.removeCallbacks(watchdog); showOffline() }
            }
            override fun onPageStarted(v: WebView, url: String?, icon: android.graphics.Bitmap?) {
                if (url?.startsWith(site) == true) { loading = true; h.removeCallbacks(watchdog); h.postDelayed(watchdog, 20000) }
            }
            override fun onPageCommitVisible(v: WebView, url: String?) { h.postDelayed({ hideCover() }, 350) }
            override fun onPageFinished(v: WebView, url: String?) {
                h.postDelayed({ hideCover() }, 250)
                if (url?.startsWith(site) == true) { loading = false; h.removeCallbacks(watchdog); sync(url) }
            }
            /* hash changes (#admin → #menyu) arrive here, not in onPageFinished */
            override fun doUpdateVisitedHistory(v: WebView, url: String?, reload: Boolean) { if (url?.startsWith(site) == true) sync(url) }   // even while still loading: never stay on the web menu
            override fun shouldOverrideUrlLoading(v: WebView, r: WebResourceRequest): Boolean {
                val u = r.url.toString()
                if (u.startsWith(site) || u.startsWith("about:")) return false
                if (!Kiosk.on()) openExternal(u)
                return true
            }
        }
        web.webChromeClient = object : WebChromeClient() {
            override fun onGeolocationPermissionsShowPrompt(origin: String?, cb: GeolocationPermissions.Callback) {
                if (origin == null || !site.startsWith(if (origin.endsWith("/")) origin else "$origin/")) { cb.invoke(origin, false, false); return }
                if (has(Manifest.permission.ACCESS_FINE_LOCATION) || has(Manifest.permission.ACCESS_COARSE_LOCATION)) { cb.invoke(origin, true, false); return }
                geoOrigin = origin; geoCb = cb
                requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), GEO)
            }
            override fun onShowFileChooser(v: WebView, cb: ValueCallback<Array<Uri>>, p: FileChooserParams): Boolean {
                fileCb?.onReceiveValue(null); fileCb = cb
                val types = p.acceptTypes.flatMap { it.split(",") }.map { it.trim() }.filter { it.contains("/") }
                /* <input capture> (passport, selfie): straight to the camera, like on the iPhone */
                if (p.isCaptureEnabled && (types.isEmpty() || types.all { it.startsWith("image/") })) {
                    if (!has(Manifest.permission.CAMERA)) { requestPermissions(arrayOf(Manifest.permission.CAMERA), SHOT); return true }
                    return shoot()
                }
                val i = Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType(if (types.size == 1) types[0] else "*/*")
                if (types.size > 1) i.putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
                return try { @Suppress("DEPRECATION") startActivityForResult(Intent.createChooser(i, "Fayl tanlang"), PICK); true } catch (_: Exception) { fileCb = null; false }
            }
            override fun onPermissionRequest(r: PermissionRequest) { ui { askCamera(r) } }
        }
        web.addJavascriptInterface(Bridge(), "UnoKiosk")
        web.loadUrl(urlFor(page))
    }

    /** mirror the device set-up the admin made in the page (localStorage) into the app, and leave when the page is back on the menu */
    private fun sync(url: String) {
        web.evaluateJavascript("(function(){try{var s=localStorage;return JSON.stringify({m:s.getItem('uno_device_mode')||'',t:s.getItem('uno_table')||'',l:s.getItem('uno_lang')||''});}catch(e){return '{}'}})()") { r ->
            try {
                val o = JSONObject(JSONArray("[$r]").getString(0))
                val newMode = o.optString("m")
                /* a passive read never takes a staff role away (storage not ready yet reads empty); only the page's own setMode("") clears it */
                val staff = Prefs.deviceMode in setOf("waiter", "att", "admin", "kassa", "cleaner", "chef", "buyer")
                if (newMode.isNotEmpty() || !staff) {
                    val changed = newMode != Prefs.deviceMode
                    Prefs.deviceMode = newMode; Prefs.table = o.optString("t")
                    if (changed) Push.init(this@WebActivity)   // tell the server: guest ↔ waiter ↔ tablet
                }
                o.optString("l").takeIf { it in setOf("uz", "ru", "en") }?.let { Prefs.lang = it }
            } catch (_: Exception) {}
            val path = Uri.parse(url)
            val file = path.lastPathSegment.orEmpty()
            val hash = path.fragment.orEmpty()
            val onMenu = (file.isEmpty() || file == "index.html") && hash != "admin" && hash != "kassa" && hash != "ai"
            when {
                !onMenu -> {}
                // admin phone / cashier phone: they never show the menu — back to their own screen
                Prefs.deviceMode == "admin" || Prefs.deviceMode == "kassa" || Prefs.deviceMode == "buyer" -> if (!loading) web.loadUrl(urlFor(Prefs.deviceMode))
                Prefs.deviceMode !in setOf("waiter", "att", "cleaner", "chef") -> finishToMenu()
            }
        }
    }

    private fun finishToMenu() { if (!isFinishing) { finish(); overridePendingTransition(0, 0) } }

    /* ---- the bridge the web pages call (same names as the old app) ---- */
    inner class Bridge {
        @JavascriptInterface fun isApp() = true
        @JavascriptInterface fun alarm(on: Boolean) = ui { Kiosk.alarm(this@WebActivity, on) }
        @JavascriptInterface fun keepAwake(on: Boolean) { Prefs.awake = on; ui { Kiosk.screenOn(this@WebActivity) } }
        @JavascriptInterface fun remind(id: String?, atMs: String?, title: String?, body: String?): String = try {
            if (id == null || !id.matches(Regex("[A-Za-z0-9_.-]{1,60}"))) "err"
            else {
                val at = atMs!!.toLong()
                if (at < System.currentTimeMillis() + 60000) "past" else {
                    if (Build.VERSION.SDK_INT >= 33 && !has("android.permission.POST_NOTIFICATIONS")) ui { requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 21) }
                    RemindReceiver.schedule(this@WebActivity, "b$id", at, title ?: "UNO Airways", body ?: ""); "ok"
                }
            }
        } catch (_: Exception) { "err" }
        /* waiter phone: the waiter's session token, so the background check can bring this waiter's rotation */
        /** the page set or cleared the device role: keep it at once (survives closing the app, updates and restarts) */
        @JavascriptInterface fun setMode(m: String?) { val v = m.orEmpty(); if (v != Prefs.deviceMode) { Prefs.deviceMode = v; ui { Push.init(this@WebActivity) } } }
        @JavascriptInterface fun setWaiterToken(t: String?) {
            getSharedPreferences("uno", MODE_PRIVATE).edit().putString("waiterToken", t ?: "").apply()
            if (!t.isNullOrBlank()) {
                NewsJob.schedule(this@WebActivity); NewsJob.kick(this@WebActivity)
                Push.init(this@WebActivity)
                if (Build.VERSION.SDK_INT >= 33 && !has("android.permission.POST_NOTIFICATIONS")) ui { requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 21) }
            }
        }
        @JavascriptInterface fun cancelRemind(id: String?) { if (id != null) RemindReceiver.cancel(this@WebActivity, "b$id") }
        @JavascriptInterface fun haptic(kind: String?) = ui {
            val k = when {
                kind == "ok" && Build.VERSION.SDK_INT >= 30 -> HapticFeedbackConstants.CONFIRM
                kind == "err" && Build.VERSION.SDK_INT >= 30 -> HapticFeedbackConstants.REJECT
                kind == "err" -> HapticFeedbackConstants.LONG_PRESS
                kind != "ok" && Build.VERSION.SDK_INT >= 27 -> HapticFeedbackConstants.KEYBOARD_TAP
                else -> HapticFeedbackConstants.VIRTUAL_KEY
            }
            try { web.performHapticFeedback(k) } catch (_: Exception) {}
        }
        @JavascriptInterface fun appVersion(): String = BuildConfig.VERSION_NAME
        @JavascriptInterface fun mode(): String = Kiosk.mode(this@WebActivity)
        @JavascriptInterface fun kioskOn(): Boolean = Kiosk.on()
        @JavascriptInterface fun setKiosk(on: Boolean) = ui { Kiosk.set(this@WebActivity, on) }
        @JavascriptInterface fun exitApp() = ui { Kiosk.leave(this@WebActivity, false) }
        @JavascriptInterface fun disableKiosk() = ui { Kiosk.leave(this@WebActivity, true) }
        @JavascriptInterface fun hasPin(): Boolean = Prefs.exitPin != "0000"
        @JavascriptInterface fun setPin(p: String?): Boolean { if (p == null || !p.matches(Regex("\\d{4,8}"))) return false; Prefs.exitPin = p; return true }
        @JavascriptInterface fun exitWithPin(p: String?): Boolean { if (p == null || p != Prefs.exitPin) return false; ui { Kiosk.leave(this@WebActivity, false) }; return true }
        @JavascriptInterface fun saveImage(name: String?, b64: String?): String = save(name, b64, "image/png", true)
        @JavascriptInterface fun saveFile(name: String?, b64: String?, mime: String?): String = save(name, b64, mime?.ifBlank { null } ?: "application/octet-stream", false)
        @JavascriptInterface fun openApp(what: String?): String = try {
            var pkg: String? = null
            val i: Intent? = when (what) {
                "dial" -> Intent(Intent.ACTION_DIAL)
                "sms" -> {
                    pkg = try { android.provider.Telephony.Sms.getDefaultSmsPackage(this@WebActivity) } catch (_: Exception) { null }
                    pkg?.let { packageManager.getLaunchIntentForPackage(it) } ?: Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_MESSAGING)
                }
                else -> if (what == null || !what.matches(Regex("[A-Za-z0-9_.]{3,120}"))) null else { pkg = what; packageManager.getLaunchIntentForPackage(what) }
            }
            if (i == null) (if (pkg != null) "none" else "err") else {
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                val target = pkg
                ui {
                    val res = try { packageManager.resolveActivity(i, 0)?.activityInfo?.packageName } catch (_: Exception) { null }
                    Kiosk.allowApps(this@WebActivity, listOf(target, res))
                    try { startActivity(i) } catch (_: Exception) {}
                }
                "ok"
            }
        } catch (_: Exception) { "err" }
        @JavascriptInterface fun apps(): String = try {
            val a = JSONArray(); val seen = HashSet<String>()
            for (ri in packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)) {
                val p = ri.activityInfo?.packageName ?: continue
                if (p == packageName || !seen.add(p)) continue
                a.put(JSONObject().put("n", ri.loadLabel(packageManager).toString()).put("p", p))
            }
            a.toString()
        } catch (_: Exception) { "[]" }
        @JavascriptInterface fun openUrl(u: String?) { if (u != null && !Kiosk.on()) ui { openExternal(u) } }
        @JavascriptInterface fun share(text: String?) {
            if (text == null || Kiosk.on()) return
            ui { try { startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "UNO Airways")) } catch (_: Exception) {} }
        }
        @JavascriptInterface fun retry() = ui { web.loadUrl(urlFor(page)) }
        /** new in the native app: the page can close itself and go back to the native menu */
        @JavascriptInterface fun closeWeb() = ui { finishToMenu() }
    }

    private fun save(name: String?, b64In: String?, mime: String, image: Boolean): String {
        try {
            if (name == null || !name.matches(Regex("[A-Za-z0-9_.-]{1,80}")) || b64In == null) return "err"
            val c = b64In.indexOf(','); val data = Base64.decode(if (c >= 0) b64In.substring(c + 1) else b64In, Base64.DEFAULT)
            if (Build.VERSION.SDK_INT >= 29) {
                val v = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, name); put(MediaStore.MediaColumns.MIME_TYPE, mime)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, if (image) "Pictures/UNO" else "Download/UNO")
                }
                val u = contentResolver.insert(if (image) MediaStore.Images.Media.EXTERNAL_CONTENT_URI else MediaStore.Downloads.EXTERNAL_CONTENT_URI, v) ?: return "err"
                contentResolver.openOutputStream(u)?.use { it.write(data) } ?: return "err"
                return "ok"
            }
            if (!has(Manifest.permission.WRITE_EXTERNAL_STORAGE)) { ui { requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 11) }; return "perm" }
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(if (image) Environment.DIRECTORY_PICTURES else Environment.DIRECTORY_DOWNLOADS), "UNO")
            dir.mkdirs(); val f = File(dir, name); FileOutputStream(f).use { it.write(data) }
            MediaScannerConnection.scanFile(this, arrayOf(f.absolutePath), arrayOf(mime), null)
            return "ok"
        } catch (_: Exception) { return "err" }
    }

    private fun openExternal(u: String) {
        try {
            val uri = Uri.parse(u); val sc = uri.scheme?.lowercase().orEmpty()
            val i = when {
                sc == "tel" -> Intent(Intent.ACTION_DIAL, uri)
                sc == "intent" -> Intent.parseUri(u, Intent.URI_INTENT_SCHEME).apply { addCategory(Intent.CATEGORY_BROWSABLE); component = null; selector = null }
                sc in setOf("http", "https", "mailto", "geo", "sms", "tg", "whatsapp") -> Intent(Intent.ACTION_VIEW, uri)
                else -> return
            }
            startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) { try { Toast.makeText(this, "Ochib bo'lmadi: $u", Toast.LENGTH_LONG).show() } catch (_: Exception) {} }
    }

    /* camera (attendance) and microphone (UNO AI voice): only our own site */
    private var camReq: PermissionRequest? = null
    private var camGrant: Array<String>? = null
    private var geoOrigin: String? = null
    private var geoCb: GeolocationPermissions.Callback? = null
    private fun askCamera(r: PermissionRequest) {
        val origin = r.origin?.toString().orEmpty()
        if (!site.startsWith(if (origin.endsWith("/")) origin else "$origin/")) { r.deny(); return }
        val grant = ArrayList<String>(); val need = ArrayList<String>()
        for (res in r.resources) {
            if (res == PermissionRequest.RESOURCE_VIDEO_CAPTURE) { grant += res; if (!has(Manifest.permission.CAMERA)) need += Manifest.permission.CAMERA }
            if (res == PermissionRequest.RESOURCE_AUDIO_CAPTURE) { grant += res; if (!has(Manifest.permission.RECORD_AUDIO)) need += Manifest.permission.RECORD_AUDIO }
        }
        if (grant.isEmpty()) { r.deny(); return }
        val g = grant.toTypedArray()
        if (need.isEmpty()) { r.grant(g); return }
        try {
            if (Kiosk.owner(this)) {
                val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
                need.forEach { dpm.setPermissionGrantState(ComponentName(this, AdminReceiver::class.java), packageName, it, DevicePolicyManager.PERMISSION_GRANT_STATE_GRANTED) }
                if (need.all { has(it) }) { r.grant(g); return }
            }
        } catch (_: Exception) {}
        camReq?.deny(); camReq = r; camGrant = g
        requestPermissions(need.toTypedArray(), CAM)
    }

    private var shotFile: File? = null
    private var shotUri: Uri? = null
    private fun shoot(): Boolean = try {
        val dir = File(cacheDir, "shots").apply { mkdirs(); listFiles()?.forEach { it.delete() } }
        val f = File(dir, "shot_" + System.currentTimeMillis() + ".jpg"); shotFile = f
        val u = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.files", f); shotUri = u
        val i = Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, u)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        @Suppress("DEPRECATION") startActivityForResult(i, SHOT); true
    } catch (_: Exception) { fileCb?.onReceiveValue(null); fileCb = null; false }

    override fun onRequestPermissionsResult(rq: Int, perms: Array<out String>, res: IntArray) {
        if (rq == SHOT) { if (res.isNotEmpty() && res[0] == PackageManager.PERMISSION_GRANTED) shoot() else { fileCb?.onReceiveValue(null); fileCb = null }; return }
        if (rq == GEO && geoCb != null) { geoCb?.invoke(geoOrigin, res.any { it == PackageManager.PERMISSION_GRANTED }, false); geoCb = null; geoOrigin = null; return }
        if (rq == CAM && camReq != null) {
            if (res.isNotEmpty() && res.all { it == PackageManager.PERMISSION_GRANTED }) camReq?.grant(camGrant) else camReq?.deny()
            camReq = null; camGrant = null
        } else super.onRequestPermissionsResult(rq, perms, res)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(rq: Int, rc: Int, data: Intent?) {
        if (rq == PICK && fileCb != null) { fileCb?.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(rc, data)); fileCb = null }
        else if (rq == SHOT && fileCb != null) {
            val f = shotFile; val u = shotUri
            fileCb?.onReceiveValue(if (rc == Activity.RESULT_OK && f != null && f.length() > 0 && u != null) arrayOf(u) else null); fileCb = null
        }
        else @Suppress("DEPRECATION") super.onActivityResult(rq, rc, data)
    }

    private fun showOffline() {
        web.loadDataWithBaseURL(null,
            "<!DOCTYPE html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'><style>" +
            "body{margin:0;background:#0A0908;color:#E8B04B;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;text-align:center}" +
            "h1{font-size:26px;letter-spacing:.12em;margin:0 0 14px}p{color:#bbb;font-size:17px;line-height:1.5;margin:0 0 22px}" +
            "button{height:52px;padding:0 28px;border-radius:16px;border:0;background:#E8B04B;color:#1a1306;font-size:17px;font-weight:700}" +
            "#pin{display:none;margin-top:26px}#pin input{height:48px;width:160px;border-radius:12px;border:1px solid #5a4a2a;background:#16140f;color:#fff;font-size:22px;text-align:center;letter-spacing:.3em}" +
            "#pin button{background:#3a1d1a;color:#ff9a8a;margin-left:8px}#m{color:#ff9a8a;font-size:14px;margin-top:10px;min-height:18px}</style></head><body><div>" +
            "<h1 id='t'>UNO AIRWAYS</h1><p>Internetga ulanish kutilmoqda…<br>Подключение к интернету…</p>" +
            "<button onclick='UnoKiosk.retry()'>Qayta urinish</button>" +
            "<div id='pin'><input id='v' type='password' inputmode='numeric' maxlength='8' placeholder='PIN'><button onclick=\"if(!UnoKiosk.exitWithPin(document.getElementById('v').value)){document.getElementById('m').textContent='PIN noto\\'g\\'ri';document.getElementById('v').value='';}\">Chiqish</button><div id='m'></div></div>" +
            "</div><script>var n=0,tt=null,open=false;document.getElementById('t').addEventListener('click',function(){n++;clearTimeout(tt);tt=setTimeout(function(){n=0},1500);if(n>=7){open=true;document.getElementById('pin').style.display='block';document.getElementById('v').focus();}});" +
            "setInterval(function(){if(!open)UnoKiosk.retry();},15000);</script></body></html>", "text/html", "utf-8", null)
    }

    @Suppress("DEPRECATION")
    private fun immersive() {
        /* full screen only on locked kiosk tablets; on phones the status bar stays (no "Viewing full screen" prompt) */
        if (!Kiosk.on()) {
            /* phones: the same as the menu screen — bars hidden, a swipe shows them for a moment */
            androidx.core.view.WindowCompat.setDecorFitsSystemWindows(window, false)
            androidx.core.view.WindowInsetsControllerCompat(window, window.decorView).apply {
                hide(androidx.core.view.WindowInsetsCompat.Type.systemBars())
                systemBarsBehavior = androidx.core.view.WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
            return
        }
        window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
    }

    override fun onWindowFocusChanged(f: Boolean) { super.onWindowFocusChanged(f); if (f) { immersive(); Kiosk.pin(this, force = true) } }
    override fun onResume() {
        super.onResume(); web.onResume(); web.resumeTimers(); Kiosk.screenOn(this); immersive(); Kiosk.pin(this)
        uz.uno.airways.device.Bright.apply(this); uz.uno.airways.device.Updater.resumed(this)
        if (Kiosk.on()) { h.removeCallbacks(pinLater); h.postDelayed(pinLater, 700); if (Kiosk.repin) { h.postDelayed(pinLater, 1800); Kiosk.repin = false } }
    }
    override fun dispatchTouchEvent(ev: android.view.MotionEvent?): Boolean { uz.uno.airways.device.Updater.touched(); return super.dispatchTouchEvent(ev) }
    override fun onPause() { uz.uno.airways.device.Updater.paused(this); web.onPause(); if (!Kiosk.on() && !Prefs.awake) web.pauseTimers(); super.onPause() }
    override fun onDestroy() { try { Kiosk.alarm(this, false) } catch (_: Exception) {}; try { web.destroy() } catch (_: Exception) {}; super.onDestroy() }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (web.url?.contains("davomat.html") == true) return
        if (page == "ai") { finishToMenu(); return }
        if (web.canGoBack()) { web.goBack(); return }
        web.evaluateJavascript("(window.unoBack&&window.unoBack())?1:0") { r ->
            if (r != "1") { if (page == "admin" && Prefs.deviceMode.isBlank()) finishToMenu() else if (!Kiosk.on()) moveTaskToBack(true) }
        }
    }
}
