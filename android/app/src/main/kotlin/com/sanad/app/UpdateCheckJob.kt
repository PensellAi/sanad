package com.sanad.app.sanad

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import kotlin.concurrent.thread

/** يبحث عن تحديث كل ١٢ ساعة والتطبيق مغلق، وينبّه مرة واحدة لكل إصدار. */
class UpdateCheckJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        thread {
            AppUpdate.available(this)?.let { notifyOnce(this, it) }
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters) = false

    companion object {
        private const val ID = 72
        private const val CHANNEL = "sanad_updates"

        private fun notifications(context: Context) =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        fun schedule(context: Context) {
            val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            if (scheduler.getPendingJob(ID) != null) return
            scheduler.schedule(
                JobInfo.Builder(ID, ComponentName(context, UpdateCheckJob::class.java))
                    .setPeriodic(12 * 60 * 60 * 1000L)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .build()
            )
        }

        fun dismiss(context: Context) = notifications(context).cancel(ID)

        fun notifyOnce(context: Context, build: Int) {
            val prefs = context.getSharedPreferences("sanad_update", Context.MODE_PRIVATE)
            if (prefs.getInt("notified", 0) >= build) return
            val manager = notifications(context)
            if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL, "تحديثات سند", NotificationManager.IMPORTANCE_DEFAULT)
                )
                Notification.Builder(context, CHANNEL)
            } else {
                @Suppress("DEPRECATION") Notification.Builder(context)
            }
            manager.notify(
                ID,
                builder.setSmallIcon(android.R.drawable.stat_sys_download_done)
                    .setContentTitle("فيه تحديث جديد لسند")
                    .setContentText("اضغط هنا وحدّث التطبيق")
                    .setAutoCancel(true)
                    .setContentIntent(
                        PendingIntent.getActivity(
                            context, ID, Intent(context, MainActivity::class.java),
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                        )
                    )
                    .build()
            )
            prefs.edit().putInt("notified", build).apply()
        }
    }
}
