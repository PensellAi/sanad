package com.sanad.app.sanad

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

private class WidgetLook(val background: Int, text: String, accent: String, val dark: Boolean) {
    val textColor = Color.parseColor(text)
    val accentColor = Color.parseColor(accent)
}

class SanadWidgetProvider : HomeWidgetProvider() {

    companion object {
        const val ACTION_TOGGLE_PLAY = "com.sanad.app.sanad.ACTION_TOGGLE_PLAY"
        private var mediaPlayer: MediaPlayer? = null
        private var isPlayingNow: Boolean = false
        private var playlist: List<String> = emptyList()
        private var playIdx: Int = 0

        // نفس معرّفات lib/models/widget_theme.dart
        private fun lookFor(theme: String?) = when (theme) {
            "emerald" -> WidgetLook(R.drawable.sanad_widget_bg_emerald, "#FAF7F0", "#F7E7C4", true)
            "gold" -> WidgetLook(R.drawable.sanad_widget_bg_gold, "#1F2D27", "#1B5E4A", false)
            "turquoise" -> WidgetLook(R.drawable.sanad_widget_bg_turquoise, "#F2FBFA", "#CDEFEA", true)
            "night" -> WidgetLook(R.drawable.sanad_widget_bg_night, "#FBF6E9", "#F3DDA6", true)
            else -> WidgetLook(R.drawable.sanad_widget_bg, "#1F2D27", "#1B5E4A", false)
        }

        private fun stopAudio() {
            isPlayingNow = false
            try {
                mediaPlayer?.stop()
                mediaPlayer?.release()
            } catch (_: Exception) {}
            mediaPlayer = null
        }

        private fun playCurrent(context: Context) {
            if (!isPlayingNow || playlist.isEmpty()) return
            val url = playlist[playIdx % playlist.size]
            try {
                mediaPlayer?.release()
                mediaPlayer = MediaPlayer().apply {
                    setAudioAttributes(
                        AudioAttributes.Builder()
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .build()
                    )
                    setDataSource(url)
                    setOnPreparedListener { it.start() }
                    setOnCompletionListener {
                        if (isPlayingNow && playlist.isNotEmpty()) {
                            playIdx = (playIdx + 1) % playlist.size
                            playCurrent(context)
                        }
                    }
                    setOnErrorListener { _, _, _ ->
                        stopAudio()
                        refreshAllWidgets(context)
                        true
                    }
                    prepareAsync()
                }
            } catch (_: Exception) {
                stopAudio()
                refreshAllWidgets(context)
            }
        }

        private fun refreshAllWidgets(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, SanadWidgetProvider::class.java))
            val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
            SanadWidgetProvider().onUpdate(context, mgr, ids, prefs)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_TOGGLE_PLAY) {
            if (isPlayingNow) {
                stopAudio()
            } else {
                val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
                val rawUrls = prefs.getString("wird_audio_urls", "") ?: ""
                playlist = rawUrls.split(",").map { it.trim() }.filter { it.startsWith("http") }
                if (playlist.isEmpty()) {
                    playlist = listOf("https://cdn.islamic.network/quran/audio/128/ar.alafasy/6222.mp3")
                }
                playIdx = 0
                isPlayingNow = true
                playCurrent(context)
            }
            refreshAllWidgets(context)
            return
        }
        super.onReceive(context, intent)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val reciteIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("sanad://recite")
        )
        val playBroadcastIntent = Intent(context, SanadWidgetProvider::class.java).apply {
            action = ACTION_TOGGLE_PLAY
        }
        val playPendingIntent = PendingIntent.getBroadcast(
            context,
            1002,
            playBroadcastIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val look = lookFor(widgetData.getString("widget_theme", null))

        appWidgetIds.forEach { widgetId ->
            val basmalah = widgetData.getString("wird_basmalah", "") ?: ""
            val views = RemoteViews(context.packageName, R.layout.sanad_widget).apply {
                setTextViewText(R.id.wird_header, widgetData.getString("wird_header", "سند · ورد اليوم"))
                setTextViewText(R.id.sync_status, widgetData.getString("sync_status", "محلي"))
                setTextViewText(R.id.wird_basmalah, basmalah)
                setViewVisibility(R.id.wird_basmalah, if (basmalah.isNotEmpty()) View.VISIBLE else View.GONE)
                setTextViewText(
                    R.id.wird_text,
                    widgetData.getString("wird_text", "قُلْ هُوَ اللَّهُ أَحَدٌ (١)")
                )
                setInt(R.id.widget_root, "setBackgroundResource", look.background)
                setTextColor(R.id.wird_header, look.accentColor)
                setTextColor(R.id.sync_status, look.accentColor)
                setTextColor(R.id.wird_basmalah, look.accentColor)
                setTextColor(R.id.wird_text, look.textColor)
                // الزر الأخضر لا يظهر على الخلفيات الداكنة، فنستخدم الزر الفاتح
                setInt(
                    R.id.btn_memorized, "setBackgroundResource",
                    if (look.dark) R.drawable.sanad_btn_secondary else R.drawable.sanad_btn_primary
                )
                setTextColor(R.id.btn_memorized, if (look.dark) Color.parseColor("#1B5E4A") else Color.WHITE)
                // Always explicitly re-set button labels & intents so RemoteViews never renders blank!
                setTextViewText(R.id.btn_memorized, "حفظتها")
                setTextViewText(R.id.btn_play, if (isPlayingNow) "⏹ إيقاف" else "▶ تشغيل")
                setOnClickPendingIntent(R.id.btn_memorized, reciteIntent)
                setOnClickPendingIntent(R.id.btn_play, playPendingIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
