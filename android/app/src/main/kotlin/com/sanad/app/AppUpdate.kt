package com.sanad.app.sanad

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/** ملف التحديث يُسلَّم لشاشة التثبيت من خلاله. */
class UpdateFileProvider : FileProvider()

/** التحديث من إصدارات GitHub، للنسخة المثبتة من الموقع فقط: نسخة المتجر يحدّثها المتجر. */
object AppUpdate {
    internal var releases = "https://github.com/PensellAi/sanad/releases"

    /**
     * نسخة Google Play مبنية من غير إذن تثبيت التطبيقات (build_apk.yml)، فلا تبحث عن تحديث أبداً،
     * حتى لو ثبّتها فريق المراجعة من غير المتجر.
     */
    fun fromStore(context: Context): Boolean = @Suppress("DEPRECATION") context.packageManager
        .getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
        .requestedPermissions.orEmpty().none { it == Manifest.permission.REQUEST_INSTALL_PACKAGES }

    /** رقم الإصدار الجديد، أو null لو لا يوجد أحدث أو لا يوجد إنترنت. */
    fun available(context: Context): Int? {
        if (fromStore(context)) return null
        return try {
            // الرابط يحوّل إلى ‎/tag/v1.2.N‎، وN هو رقم البناء نفسه (build-apk.yml)
            val connection = open("$releases/latest").apply { instanceFollowRedirects = false }
            val location = try {
                connection.getHeaderField("Location")
            } finally {
                connection.disconnect()
            }
            val latest = location?.substringAfterLast('.')?.toIntOrNull() ?: return null
            if (latest > installed(context)) latest else null.also { file(context).delete() }
        } catch (_: IOException) {
            null
        }
    }

    fun download(context: Context, onProgress: (Int) -> Unit) {
        val connection = open("$releases/latest/download/sanad.apk")
        try {
            if (connection.responseCode != 200) throw IOException("HTTP ${connection.responseCode}")
            val total = connection.contentLength
            var done = 0L
            var shown = -1
            connection.inputStream.use { input ->
                file(context).outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        output.write(buffer, 0, n)
                        done += n
                        val percent = if (total > 0) (done * 100 / total).toInt() else 0
                        if (percent != shown) onProgress(percent.also { shown = it })
                    }
                }
            }
            if (total > 0 && done != total.toLong()) throw IOException("incomplete download")
        } finally {
            connection.disconnect()
        }
    }

    /** شاشة التثبيت الرسمية: أندرويد نفسه يرفض أي ملف غير موقّع بمفتاح سند. */
    fun installIntent(context: Context): Intent = Intent(Intent.ACTION_VIEW)
        .setDataAndType(
            FileProvider.getUriForFile(context, "${context.packageName}.updates", file(context)),
            "application/vnd.android.package-archive"
        )
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun file(context: Context) = File(File(context.cacheDir, "update").apply { mkdirs() }, "sanad.apk")

    private fun installed(context: Context): Int =
        @Suppress("DEPRECATION") context.packageManager.getPackageInfo(context.packageName, 0).versionCode

    private fun open(url: String) = (URL(url).openConnection() as HttpURLConnection).apply {
        connectTimeout = 15000
        readTimeout = 30000
    }
}
