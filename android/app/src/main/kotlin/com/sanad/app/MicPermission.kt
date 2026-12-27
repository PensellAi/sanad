package com.sanad.app.sanad

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings

/** إذن المايك من داخل التطبيق (المقابل: lib/services/mic_permission.dart). */
class MicPermission(private val activity: Activity) {
    private var waiting: ((Boolean) -> Unit)? = null
    private var couldAskAgain = false

    fun allowed() = activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    fun ask(done: (Boolean) -> Unit) {
        waiting?.invoke(false)
        waiting = null
        if (allowed()) return done(true)
        waiting = done
        couldAskAgain = canAskAgain()
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), CODE)
    }

    fun onResult(code: Int, results: IntArray) {
        if (code != CODE) return
        val done = waiting ?: return
        waiting = null
        // رفضه قبل كده مرتين: أندرويد لا يعرض السؤال، فنفتح صفحة سند في إعدادات الموبايل مباشرة
        if (results.isNotEmpty() && !allowed() && !couldAskAgain && !canAskAgain()) openSettings()
        done(allowed())
    }

    private fun canAskAgain() = activity.shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)

    private fun openSettings() = activity.startActivity(
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
    )

    companion object {
        const val CODE = 72
    }
}
