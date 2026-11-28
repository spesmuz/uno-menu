@file:OptIn(androidx.media3.common.util.UnstableApi::class)

package uz.uno.airways.ui

import android.content.Context
import android.view.LayoutInflater
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import java.io.File

/** dish videos are kept on the device (up to 400 MB): a swipe back plays at once, without downloading again */
object VideoCache {
    @Volatile private var cache: SimpleCache? = null
    fun get(c: Context): SimpleCache = cache ?: synchronized(this) {
        cache ?: SimpleCache(File(c.cacheDir, "video"), LeastRecentlyUsedCacheEvictor(400L * 1024 * 1024), StandaloneDatabaseProvider(c)).also { cache = it }
    }
}

/**
 * Every dish video is fetched once in the background (on Wi-Fi, one at a time) into the same cache the player reads,
 * so a video never stutters while it is still downloading — it plays from the tablet's memory from the first time.
 */
object VideoPreload {
    @Volatile private var running = false
    fun start(c: Context, urls: List<String>) {
        if (running || urls.isEmpty()) return
        val cm = c.getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
        if (cm.isActiveNetworkMetered) return          // mobile data: no
        running = true
        Thread({
            try {
                val ds = CacheDataSource.Factory().setCache(VideoCache.get(c)).setUpstreamDataSourceFactory(DefaultDataSource.Factory(c)).createDataSource()
                for (u in urls.distinct()) {
                    try { androidx.media3.datasource.cache.CacheWriter(ds, androidx.media3.datasource.DataSpec(android.net.Uri.parse(u)), null, null).cache() }
                    catch (_: Exception) {}
                }
            } finally { running = false }
        }, "video-preload").apply { priority = Thread.MIN_PRIORITY; isDaemon = true }.start()
    }
}

/** the dish detail's player lives as long as the app: releasing a player blocks the screen until its decoder is freed */
object DetailPlayer {
    @Volatile private var p: ExoPlayer? = null
    fun get(c: Context): ExoPlayer = p ?: synchronized(this) { p ?: buildPlayer(c.applicationContext).also { p = it } }
}

fun buildPlayer(ctx: Context): ExoPlayer {
    val ds = CacheDataSource.Factory().setCache(VideoCache.get(ctx)).setUpstreamDataSourceFactory(DefaultDataSource.Factory(ctx))
        .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
    val lc = DefaultLoadControl.Builder().setBufferDurationsMs(2500, 15000, 400, 1000).build()
    return ExoPlayer.Builder(ctx).setMediaSourceFactory(DefaultMediaSourceFactory(ds)).setLoadControl(lc).build().apply {
        repeatMode = Player.REPEAT_MODE_ONE; volume = 0f; playWhenReady = true
    }
}

/** one player for the whole menu: only the dish in the middle plays (cheap tablets cannot decode several videos) */
@Composable
fun rememberPlayer(): ExoPlayer {
    val ctx = LocalContext.current.applicationContext
    val player = remember {
        val ds = CacheDataSource.Factory().setCache(VideoCache.get(ctx)).setUpstreamDataSourceFactory(DefaultDataSource.Factory(ctx))
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
        val lc = DefaultLoadControl.Builder().setBufferDurationsMs(2500, 15000, 400, 1000).build()
        ExoPlayer.Builder(ctx).setMediaSourceFactory(DefaultMediaSourceFactory(ds)).setLoadControl(lc).build().apply {
            repeatMode = Player.REPEAT_MODE_ONE; volume = 0f; playWhenReady = true
        }
    }
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val obs = LifecycleEventObserver { _, e ->
            when (e) {
                Lifecycle.Event.ON_PAUSE -> player.pause()
                Lifecycle.Event.ON_RESUME -> if (player.mediaItemCount > 0) player.play()
                else -> {}
            }
        }
        owner.lifecycle.addObserver(obs)
        onDispose { owner.lifecycle.removeObserver(obs); player.release() }
    }
    return player
}

fun ExoPlayer.playUrl(url: String) {
    val cur = currentMediaItem?.localConfiguration?.uri?.toString()
    if (cur == url) { if (!isPlaying) play(); return }
    setMediaItem(MediaItem.fromUri(url)); prepare(); play()
}

/** the video surface; [onFirstFrame] lets the photo stay visible until the first frame is drawn (no black flash) */
@Composable
fun VideoSurface(player: ExoPlayer, modifier: Modifier = Modifier, crop: Boolean = true, onFirstFrame: () -> Unit = {}) {
    val cb = rememberUpdatedState(onFirstFrame)
    DisposableEffect(player) {
        // some MediaTek tablets report the first frame a moment before it is really on the TextureView: wait 150 ms
        val h = android.os.Handler(android.os.Looper.getMainLooper())
        val l = object : Player.Listener { override fun onRenderedFirstFrame() { h.postDelayed({ cb.value() }, 150) } }
        player.addListener(l)
        onDispose { player.removeListener(l) }
    }
    AndroidView(
        factory = { c ->
            (LayoutInflater.from(c).inflate(uz.uno.airways.R.layout.texture_player, null) as PlayerView).apply {
                useController = false
                resizeMode = if (crop) AspectRatioFrameLayout.RESIZE_MODE_ZOOM else AspectRatioFrameLayout.RESIZE_MODE_FIT
                setShutterBackgroundColor(android.graphics.Color.TRANSPARENT)
                this.player = player
            }
        },
        update = { v -> if (v.player !== player) v.player = player },
        onRelease = { v -> v.player = null },
        modifier = modifier,
    )
}
