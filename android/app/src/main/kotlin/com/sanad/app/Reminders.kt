package com.sanad.app.sanad

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import org.json.JSONArray
import org.json.JSONObject

/** يعرض إشعارات الورد والاختبار في مواعيدها والتطبيق مغلق. المواعيد من lib/services/reminders.dart. */
object Reminders {
    private const val CHANNEL = "sanad_reminders_2" // أهمية القناة لا تتغير بعد إنشائها، فالاسم جديد
    private const val OLD_CHANNEL = "sanad_reminders" // كانت تنزل في صمت من غير ما تظهر على الشاشة
    const val NEWS_CHANNEL = "sanad_news" // رسائل صاحب التطبيق، ونفس الاسم في AndroidManifest
    private const val LATE = 3 * 60 * 60 * 1000L // الموبايل كان مقفولاً: لا نعرض تذكيراً فات وقته

    private fun prefs(context: Context) = context.getSharedPreferences("sanad_reminders", Context.MODE_PRIVATE)
    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun allowed(context: Context) = (Build.VERSION.SDK_INT < 24 || manager(context).areNotificationsEnabled()) &&
        (Build.VERSION.SDK_INT < 26 || manager(context).getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)

    /** توفير البطارية قد يمنع المواعيد والتطبيق مقفول. */
    fun batteryLimited(context: Context) = Build.VERSION.SDK_INT >= 23 &&
        !(context.getSystemService(Context.POWER_SERVICE) as PowerManager).isIgnoringBatteryOptimizations(context.packageName)

    fun createChannels(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val old = manager(context).getNotificationChannel(OLD_CHANNEL)
        // من قفل القناة القديمة بنفسه: تبقى مقفولة
        val level = if (old?.importance == NotificationManager.IMPORTANCE_NONE) NotificationManager.IMPORTANCE_NONE
        else NotificationManager.IMPORTANCE_HIGH
        manager(context).createNotificationChannel(NotificationChannel(CHANNEL, "تذكير الورد والاختبار", level))
        if (old != null) manager(context).deleteNotificationChannel(OLD_CHANNEL)
        manager(context).createNotificationChannel(
            NotificationChannel(NEWS_CHANNEL, "رسائل سند", NotificationManager.IMPORTANCE_DEFAULT)
        )
    }

    /** [list] مرتبة بالموعد، وتلغي كل ما قبلها. */
    fun set(context: Context, list: String) {
        prefs(context).edit().putString("list", list).apply()
        scheduleNext(context)
    }

    /** يعرض آخر موعد حان، ثم يضبط الذي بعده. */
    fun fire(context: Context, now: Long = System.currentTimeMillis()) {
        val all = JSONArray(prefs(context).getString("list", "[]"))
        val (due, next) = (0 until all.length()).map { all.getJSONObject(it) }.partition { it.getLong("at") <= now }
        prefs(context).edit().putString("list", JSONArray(next).toString()).apply()
        due.lastOrNull()?.takeIf { now - it.getLong("at") < LATE }?.let { show(context, it) }
        scheduleNext(context)
    }

    private fun scheduleNext(context: Context) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = PendingIntent.getBroadcast(
            context, 80, Intent(context, ReminderReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val next = JSONArray(prefs(context).getString("list", "[]")).optJSONObject(0)
        if (next == null) return alarms.cancel(intent)
        // حتى أندرويد ١١ الموعد الدقيق متاح من غير إذن. بعده يتأخر شوية، والإذن مخصص لتطبيقات المنبّه
        if (Build.VERSION.SDK_INT in 23..30) alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.getLong("at"), intent)
        else if (Build.VERSION.SDK_INT >= 23) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.getLong("at"), intent)
        else alarms.set(AlarmManager.RTC_WAKEUP, next.getLong("at"), intent)
    }

    fun show(context: Context, message: JSONObject) {
        if (!allowed(context)) return
        createChannels(context)
        val uri = message.getString("uri")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(context)
        manager(context).notify(
            uri, 80, // إشعار جديد من نفس النوع يحل محل القديم
            builder.setSmallIcon(R.drawable.ic_notification)
                .setColor(0xFF1B5E4A.toInt())
                .setContentTitle(message.getString("title"))
                .setContentText(message.getString("body"))
                .setStyle(Notification.BigTextStyle().bigText(message.getString("body")))
                .setAutoCancel(true)
                .setContentIntent(HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri)))
                .build()
        )
    }
}

/** موعد إشعار، أو الموبايل اتقفل واتفتح، أو التطبيق اتحدّث: أندرويد يمسح المواعيد في الحالتين. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Reminders.fire(context)
}
