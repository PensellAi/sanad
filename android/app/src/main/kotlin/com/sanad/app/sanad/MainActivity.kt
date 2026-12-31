package com.sanad.app.sanad

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private var downloading = false
    private val mic = MicPermission(this)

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sanad/reminders").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> Reminders.set(applicationContext, call.arguments as String)
                "show" -> Reminders.show(applicationContext, JSONObject(call.arguments as String))
                "allowed" -> return@setMethodCallHandler result.success(Reminders.allowed(this))
                "batteryLimited" -> return@setMethodCallHandler result.success(Reminders.batteryLimited(this))
                "openSettings" -> openNotificationSettings()
                "openAppInfo" -> startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                )
                else -> return@setMethodCallHandler result.notImplemented()
            }
            result.success(null)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sanad/mic").setMethodCallHandler { call, result ->
            when (call.method) {
                "allowed" -> result.success(mic.allowed())
                "ask" -> mic.ask(result::success)
                "awake" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sanad/invite").setMethodCallHandler { call, result ->
            if (call.method == "take") result.success(takeInvite(intent)) else result.notImplemented()
        }
        Reminders.createChannels(this)
        askForNotificationsOnce()
        if (!AppUpdate.fromStore(this)) UpdateCheckJob.schedule(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        mic.onResult(requestCode, grantResults)
    }

    private fun openNotificationSettings() = startActivity(
        if (Build.VERSION.SDK_INT >= 26) Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
    )

    private fun askForNotificationsOnce() {
        val prefs = getSharedPreferences("sanad_update", MODE_PRIVATE)
        if (Build.VERSION.SDK_INT < 33 || prefs.getBoolean("asked", false)) return
        prefs.edit().putBoolean("asked", true).apply()
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 71)
        }
    }
}

/** كود الدعوة القادم من الموقع (sanad://invite?code=…)، مرة واحدة. */
internal fun takeInvite(intent: Intent?): String? {
    val uri = intent?.data ?: return null
    if (uri.scheme != "sanad" || uri.host != "invite") return null
    intent.data = null
    return uri.getQueryParameter("code")?.takeIf { Regex("SANAD-[A-Z0-9]{4,12}").matches(it) }
}
