package com.sanad.app.sanad

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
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

        private const val ACTION_PREV = "com.sanad.app.sanad.WIRD_PREV"
        private const val ACTION_NEXT = "com.sanad.app.sanad.WIRD_NEXT"
        private const val ACTION_TODAY = "com.sanad.app.sanad.WIRD_TODAY"

        private fun moveIntent(context: Context, action: String) = PendingIntent.getBroadcast(
            context, 1005,
            Intent(context, SanadWidgetProvider::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, SanadWidgetProvider::class.java))
            SanadWidgetProvider().onUpdate(context, mgr, ids, WidgetWirds.prefs(context))
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val prefs = WidgetWirds.prefs(context)
        val wirds = WidgetWirds.load(prefs)
        val target = when (intent.action) {
            ACTION_PREV -> wirds.index - 1
            ACTION_NEXT -> wirds.index + 1
            ACTION_TODAY -> wirds.today
            else -> return super.onReceive(context, intent)
        }
        if (target !in wirds.list.indices) return
        WidgetWirds.select(prefs, wirds, target)
        WidgetAudioService.switchTo(wirds.list[target]) // لو الصوت شغال يكمل من الورد الجديد
        refreshAll(context)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        runCatching { Reminders.fire(context) } // احتياطي: لو الموبايل ضيّع موعد الإشعار
        val wirds = WidgetWirds.load(widgetData)
        val wird = wirds.shown
        val reciteIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse(if (wirds.isToday) "sanad://recite" else "sanad://recite?ayah=${wird.firstAyah}")
        )
        val playPendingIntent = WidgetAudioService.togglePendingIntent(context)

        val look = lookFor(widgetData.getString("widget_theme", null))

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.sanad_widget).apply {
                setTextViewText(R.id.wird_header, wird.header)
                setTextViewText(R.id.sync_status, widgetData.getString("sync_status", "محلي"))
                setTextViewText(R.id.wird_basmalah, wird.basmalah)
                setViewVisibility(R.id.wird_basmalah, if (wird.basmalah.isNotEmpty()) View.VISIBLE else View.GONE)
                setTextViewText(R.id.wird_text, wird.text)
                // مكان حالة المزامنة يظهر زر الرجوع لورد اليوم
                setViewVisibility(R.id.sync_status, if (wirds.isToday) View.VISIBLE else View.GONE)
                setViewVisibility(R.id.btn_today, if (wirds.isToday) View.GONE else View.VISIBLE)
                setViewVisibility(R.id.btn_prev, if (wirds.index > 0) View.VISIBLE else View.INVISIBLE)
                setViewVisibility(R.id.btn_next, if (wirds.index < wirds.list.lastIndex) View.VISIBLE else View.INVISIBLE)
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
                setTextViewText(R.id.btn_memorized, "حفظته")
                setTextViewText(R.id.btn_play, if (WidgetAudioService.isPlaying) "⏹ إيقاف" else "▶ تشغيل")
                setOnClickPendingIntent(R.id.btn_memorized, reciteIntent)
                setOnClickPendingIntent(R.id.btn_play, playPendingIntent)
                setOnClickPendingIntent(R.id.btn_prev, moveIntent(context, ACTION_PREV))
                setOnClickPendingIntent(R.id.btn_next, moveIntent(context, ACTION_NEXT))
                setOnClickPendingIntent(R.id.btn_today, moveIntent(context, ACTION_TODAY))
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
