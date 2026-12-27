package com.sanad.app.sanad

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import java.io.File

/**
 * صوت الودجت. لازم يكون خدمة أمامية: أندرويد يجمّد التطبيق المغلق، فكانت الآية الأولى فقط
 * تُسمع ولا يعمل أحد على تشغيل التي بعدها.
 */
class WidgetAudioService : Service() {

    companion object {
        private const val ACTION_STOP = "com.sanad.app.sanad.STOP_AUDIO"
        private const val CHANNEL = "sanad_audio"
        private const val NOTIFICATION_ID = 41

        private var instance: WidgetAudioService? = null

        /** أول آية في الورد الشغال، أو null لو متوقف. */
        val playingAyah: String? get() = instance?.wird?.firstAyah
        val isPlaying get() = playingAyah != null

        /** ينقل الصوت لورد آخر لو كان شغالاً. */
        fun switchTo(wird: WidgetWird) {
            if (isPlaying) instance?.playWird(wird)
        }

        /** يشغّل لو متوقف، ويوقف لو شغّال. */
        fun togglePendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, WidgetAudioService::class.java)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            return if (Build.VERSION.SDK_INT >= 26) {
                PendingIntent.getForegroundService(context, 1003, intent, flags)
            } else {
                PendingIntent.getService(context, 1003, intent, flags)
            }
        }
    }

    private val attributes = AudioAttributes.Builder()
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .build()
    private lateinit var audioManager: AudioManager
    private var focusRequest: AudioFocusRequest? = null
    private var player: MediaPlayer? = null
    private var wird: WidgetWird? = null
    private val playlist get() = wird?.urls ?: emptyList()
    private var index = 0
    private var failures = 0

    // التطبيق أو المايك أو أي برنامج آخر بدأ صوتاً: نقف حتى لا يعمل صوتان معاً
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change == AudioManager.AUDIOFOCUS_LOSS || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) stopSelf()
    }
    private val headphonesUnplugged = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = stopSelf()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        registerReceiver(headphonesUnplugged, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // أندرويد يشترط إظهار الإشعار مع كل بدء، حتى لو سنتوقف فوراً
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIFICATION_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, notification())
        }
        if (isPlaying || intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        failures = 0
        if (!requestFocus()) {
            stopSelf()
            return START_NOT_STICKY
        }
        instance = this
        playWird(WidgetWirds.load(WidgetWirds.prefs(this)).shown)
        SanadWidgetProvider.refreshAll(this)
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        wird = null
        player?.release()
        player = null
        abandonFocus()
        unregisterReceiver(headphonesUnplugged)
        SanadWidgetProvider.refreshAll(this)
        super.onDestroy()
    }

    private fun playWird(next: WidgetWird) {
        wird = next
        index = 0
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(NOTIFICATION_ID, notification())
        playCurrent()
    }

    /** الورد خلص: ندخل على الذي بعده ونعرضه في الودجت، أو نكرره لو المستخدم اختار ذلك من التطبيق. */
    private fun playNextWird() {
        val prefs = WidgetWirds.prefs(this)
        val wirds = WidgetWirds.load(prefs)
        val target = when {
            prefs.getBoolean("repeat_one", false) -> wirds.index
            wirds.index < wirds.list.lastIndex -> wirds.index + 1
            else -> wirds.today
        }
        WidgetWirds.select(prefs, wirds, target)
        playWird(wirds.list[target])
        SanadWidgetProvider.refreshAll(this)
    }

    private fun playCurrent() {
        player?.release()
        val next = MediaPlayer()
        player = next
        try {
            next.setAudioAttributes(attributes)
            next.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
            next.setDataSource(savedFile(playlist[index]) ?: playlist[index])
            next.setOnPreparedListener { if (it === player) it.start() }
            next.setOnCompletionListener {
                if (it === player) {
                    failures = 0
                    playNext()
                }
            }
            next.setOnErrorListener { mp, _, _ ->
                if (mp === player) skipBroken()
                true
            }
            next.prepareAsync()
        } catch (_: Exception) {
            skipBroken()
        }
    }

    /** نفس الملفات التي ينزّلها التطبيق (audio_store.dart) للتشغيل بدون إنترنت. */
    private fun savedFile(url: String): String? =
        url.split('/').takeLast(2).let { (reciter, file) ->
            File(filesDir, if (reciter == "ar.alafasy") "quran_audio/$file" else "quran_audio/$reciter/$file")
        }.takeIf { it.exists() }?.path

    private fun playNext() {
        if (index + 1 >= playlist.size) return playNextWird()
        index++
        playCurrent()
    }

    /** آية لم تُحمّل: نكمل بالتي بعدها، ونتوقف لو لم تعمل أي آية (لا يوجد إنترنت). */
    private fun skipBroken() {
        failures++
        if (failures >= playlist.size) stopSelf() else playNext()
    }

    @Suppress("DEPRECATION")
    private fun requestFocus(): Boolean {
        val result = if (Build.VERSION.SDK_INT >= 26) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(attributes)
                .setOnAudioFocusChangeListener(focusListener)
                .build()
            focusRequest = request
            audioManager.requestAudioFocus(request)
        } else {
            audioManager.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
        }
        return result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    @Suppress("DEPRECATION")
    private fun abandonFocus() {
        if (Build.VERSION.SDK_INT >= 26) {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
        } else {
            audioManager.abandonAudioFocus(focusListener)
        }
    }

    @Suppress("DEPRECATION")
    private fun notification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(
                NotificationChannel(CHANNEL, "تشغيل الورد", NotificationManager.IMPORTANCE_LOW)
            )
            Notification.Builder(this, CHANNEL)
        } else {
            Notification.Builder(this)
        }
        val stop = PendingIntent.getService(
            this, 1004,
            Intent(this, WidgetAudioService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val open = HomeWidgetLaunchIntent.getActivity(this, MainActivity::class.java, Uri.parse("sanad://home"))
        return builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("بيشغّل القرآن")
            .setContentText(wird?.header ?: "")
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(null, "إيقاف", stop).build())
            .build()
    }
}
