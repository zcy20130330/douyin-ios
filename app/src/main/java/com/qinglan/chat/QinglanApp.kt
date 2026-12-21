package com.qinglan.chat

import android.app.Application
import coil.Coil
import coil.ImageLoader
import com.qinglan.chat.data.HttpClient

class QinglanApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Coil.setImageLoader(
            ImageLoader.Builder(this)
                .okHttpClient(HttpClient.client)
                .crossfade(false)
                .respectCacheHeaders(false)
                .build()
        )
    }
}