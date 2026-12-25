package com.sanad.app.sanad

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private var downloading = false

    /** تحديث التطبيق من داخله (المقابل: lib/services/update_service.dart). */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sanad/update")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "check" -> thread {
                    val build = AppUpdate.available(applicationContext)
                    UpdateCheckJob.dismiss(applicationContext) // الشريط داخل التطبيق يكفي
                    main.post { result.success(build) }
                }
                "install" -> {
                    if (downloading) return@setMethodCallHandler result.success(null)
                    downloading = true
                    thread {
                        val error = try {
                            AppUpdate.download(applicationContext) { main.post { channel.invokeMethod("progress", it) } }
                            null
                        } catch (e: Exception) {
                            e
                        }
                        main.post {
                            downloading = false
                            try {
                                if (error != null) throw error
                                startActivity(AppUpdate.installIntent(this))
                                result.success(null)
                            } catch (e: Exception) {
                                result.error("update", e.toString(), null)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        if (!AppUpdate.fromStore(this)) {
            UpdateCheckJob.schedule(this)
            askForNotificationsOnce()
        }
    }

    private fun askForNotificationsOnce() {
        val prefs = getSharedPreferences("sanad_update", MODE_PRIVATE)
        if (Build.VERSION.SDK_INT < 33 || prefs.getBoolean("asked", false)) return
        prefs.edit().putBoolean("asked", true).apply()
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 71)
        }
    }
}
