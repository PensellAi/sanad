package com.sanad.app.sanad

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class SanadWidgetProvider : HomeWidgetProvider() {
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
        val playIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("sanad://play")
        )
        appWidgetIds.forEach { widgetId ->
            val basmalah = widgetData.getString("wird_basmalah", "") ?: ""
            val views = RemoteViews(context.packageName, R.layout.sanad_widget).apply {
                setTextViewText(R.id.wird_header, widgetData.getString("wird_header", "ورد اليوم"))
                setTextViewText(R.id.sync_status, widgetData.getString("sync_status", "متزامن"))
                setTextViewText(R.id.wird_basmalah, basmalah)
                setViewVisibility(R.id.wird_basmalah, if (basmalah.isNotEmpty()) View.VISIBLE else View.GONE)
                setTextViewText(
                    R.id.wird_text,
                    widgetData.getString("wird_text", "قُلْ هُوَ اللَّهُ أَحَدٌ (١)")
                )
                setOnClickPendingIntent(R.id.btn_memorized, reciteIntent)
                setOnClickPendingIntent(R.id.btn_play, playIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
