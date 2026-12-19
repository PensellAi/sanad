package com.sanad.app.sanad
import android.appwidget.AppWidgetManager
import android.content.Context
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
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.sanad_widget).apply {
                setTextViewText(R.id.wird_header, widgetData.getString("wird_header", "سند · ٤ سطور يومياً"))
                setTextViewText(R.id.wird_line_1, widgetData.getString("wird_line_1", "تَبَارَكَ الَّذِي بِيَدِهِ الْمُلْكُ..."))
                setTextViewText(R.id.wird_line_2, widgetData.getString("wird_line_2", ""))
                setTextViewText(R.id.wird_line_3, widgetData.getString("wird_line_3", ""))
                setTextViewText(R.id.wird_line_4, widgetData.getString("wird_line_4", ""))
                setTextViewText(R.id.sync_status, widgetData.getString("sync_status", "متزامن"))
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
