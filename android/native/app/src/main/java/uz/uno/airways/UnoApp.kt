package uz.uno.airways

import android.app.Application
import coil.ImageLoader
import coil.ImageLoaderFactory
import coil.disk.DiskCache
import coil.memory.MemoryCache
import uz.uno.airways.data.Net
import uz.uno.airways.data.Prefs
import uz.uno.airways.data.Repo

class UnoApp : Application(), ImageLoaderFactory {
    override fun onCreate() {
        super.onCreate()
        Prefs.init(this); uz.uno.airways.device.Bright.init()
        Repo.init(this)
    }

    /** dish photos: kept on disk (works offline), small memory cache on weak tablets */
    override fun newImageLoader(): ImageLoader = ImageLoader.Builder(this)
        .okHttpClient(Net.client)
        .memoryCache { MemoryCache.Builder(this).maxSizePercent(if (Repo.light) 0.15 else 0.25).build() }
        .diskCache { DiskCache.Builder().directory(cacheDir.resolve("img")).maxSizeBytes(250L * 1024 * 1024).build() }
        .crossfade(true)
        .respectCacheHeaders(false)
        .build()
}
