package com.sanad.app.sanad

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class SanadWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val launchIntent = Intent(context, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.sanad_widget).apply {
                setTextViewText(R.id.wird_header, widgetData.getString("wird_header", "سند · ٤ سطور يومياً"))
                setTextViewText(R.id.wird_line_1, widgetData.getString("wird_line_1", "قُلْ هُوَ اللَّهُ أَحَدٌ (١)"))
                setTextViewText(R.id.wird_line_2, widgetData.getString("wird_line_2", "اللَّهُ الصَّمَدُ (٢)"))
                setTextViewText(R.id.wird_line_3, widgetData.getString("wird_line_3", "لَمْ يَلِدْ وَلَمْ يُولَدْ (٣)"))
                setTextViewText(R.id.wird_line_4, widgetData.getString("wird_line_4", "وَلَمْ يَكُن لَهُ كُفُوًا أَحَدٌ (٤)"))
                setTextViewText(R.id.sync_status, widgetData.getString("sync_status", "متزامن"))
                setOnClickPendingIntent(R.id.btn_memorized, pendingIntent)
                setOnClickPendingIntent(R.id.wird_header, pendingIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
