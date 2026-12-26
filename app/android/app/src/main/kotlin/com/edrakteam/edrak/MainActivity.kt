package com.edrakteam.edrak

import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // What no package tells the app. The other side is lib/platform/phone_access.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "edrak/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "maker" -> result.success(Build.MANUFACTURER)
                "fullScreenAllowed" -> result.success(fullScreenAllowed())
                "openFullScreenSettings" -> result.success(openFullScreenSettings())
                else -> result.notImplemented()
            }
        }
    }

    /** Before Android 14 every app may show a call on the whole screen. */
    private fun fullScreenAllowed(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
            getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

    private fun openFullScreenSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return false
        return try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")),
            )
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
