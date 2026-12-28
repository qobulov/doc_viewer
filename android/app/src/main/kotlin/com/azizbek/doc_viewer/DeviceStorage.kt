package com.azizbek.doc_viewer

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.storage.StorageManager
import android.provider.Settings
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** The access to the whole storage, which Android has since version 11. */
class DeviceStorage(private val activity: Activity) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return result.success(null)
        when (call.method) {
            "isAllowed" -> result.success(Environment.isExternalStorageManager())
            "volumes" -> result.success(volumes())
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun volumes(): List<Map<String, String>> =
        activity.getSystemService(StorageManager::class.java).storageVolumes.mapNotNull { volume ->
            val path = volume.directory?.path ?: return@mapNotNull null
            mapOf("path" to path, "name" to volume.getDescription(activity))
        }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun openSettings() {
        val app = Uri.parse("package:${activity.packageName}")
        try {
            activity.startActivity(
                Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, app)
            )
        } catch (_: ActivityNotFoundException) {
            // Some devices only have the list of all apps.
            activity.startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
        }
    }
}
