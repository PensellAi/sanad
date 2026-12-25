package com.sanad.app.sanad

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray

/** ورد كما كتبه التطبيق للودجت (lib/services/sync_service.dart). */
class WidgetWird(val header: String, val basmalah: String, val text: String, urls: String) {
    val urls = urls.split(",").map { it.trim() }.filter { it.startsWith("http") }

    /** رقم أول آية: يميّز الورد حتى لو أعاد التطبيق كتابة القائمة. */
    val firstAyah = this.urls.firstOrNull()?.substringAfterLast('/')?.substringBefore('.') ?: ""
}

/** الأوراد التي يتنقل بينها الودجت، والمختار منها. */
class WidgetWirds private constructor(val list: List<WidgetWird>, val today: Int, val index: Int) {
    val shown get() = list[index]
    val isToday get() = index == today

    companion object {
        // المختار مرتبط بورد اليوم وقت الاختيار: لو تغيّر ورد اليوم يرجع الودجت إليه
        private const val SELECTED = "widget_selected"
        private const val SELECTED_ON = "widget_selected_on"

        fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)

        fun load(prefs: SharedPreferences): WidgetWirds {
            val current = WidgetWird(
                prefs.getString("wird_header", null) ?: "سند · ورد اليوم",
                prefs.getString("wird_basmalah", null) ?: "",
                prefs.getString("wird_text", null) ?: "قُلْ هُوَ اللَّهُ أَحَدٌ (١)",
                prefs.getString("wird_audio_urls", null)?.ifEmpty { null }
                    ?: (6222..6225).joinToString(",") { "https://cdn.islamic.network/quran/audio/128/ar.alafasy/$it.mp3" }
            )
            var list = listOf(current)
            try {
                val json = JSONArray(prefs.getString("wird_list", null) ?: "[]")
                val saved = (0 until json.length()).map { json.getJSONObject(it) }.map {
                    WidgetWird(it.getString("header"), it.getString("basmalah"), it.getString("text"), it.getString("urls"))
                }
                // قائمة لم تُحدَّث بعد تغيّر ورد اليوم لا تُستخدم
                if (saved.any { it.firstAyah == current.firstAyah }) list = saved
            } catch (_: Exception) {
            }
            val today = list.indexOfFirst { it.firstAyah == current.firstAyah }
            val playing = WidgetAudioService.playingAyah
            val wanted = when {
                playing != null -> playing
                prefs.getString(SELECTED_ON, null) == current.firstAyah -> prefs.getString(SELECTED, null)
                else -> null
            }
            val index = list.indexOfFirst { it.firstAyah == wanted }
            return WidgetWirds(list, today, if (index >= 0) index else today)
        }

        fun select(prefs: SharedPreferences, wirds: WidgetWirds, index: Int) {
            prefs.edit()
                .putString(SELECTED, wirds.list[index].firstAyah)
                .putString(SELECTED_ON, wirds.list[wirds.today].firstAyah)
                .commit()
        }
    }
}
