package com.sanad.app.sanad

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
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
        // نفس معرّفات lib/models/widget_theme.dart
        private fun lookFor(theme: String?) = when (theme) {
            "emerald" -> WidgetLook(R.drawable.sanad_widget_bg_emerald, "#FAF7F0", "#F7E7C4", true)
            "gold" -> WidgetLook(R.drawable.sanad_widget_bg_gold, "#1F2D27", "#1B5E4A", false)
            "turquoise" -> WidgetLook(R.drawable.sanad_widget_bg_turquoise, "#F2FBFA", "#CDEFEA", true)
            "night" -> WidgetLook(R.drawable.sanad_widget_bg_night, "#FBF6E9", "#F3DDA6", true)
            else -> WidgetLook(R.drawable.sanad_widget_bg, "#1F2D27", "#1B5E4A", false)
        }

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, SanadWidgetProvider::class.java))
            val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
            SanadWidgetProvider().onUpdate(context, mgr, ids, prefs)
        }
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
        val playPendingIntent = WidgetAudioService.togglePendingIntent(context)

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
                setTextViewText(R.id.btn_play, if (WidgetAudioService.isPlaying) "⏹ إيقاف" else "▶ تشغيل")
                setOnClickPendingIntent(R.id.btn_memorized, reciteIntent)
                setOnClickPendingIntent(R.id.btn_play, playPendingIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
