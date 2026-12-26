package com.edrakteam.edrak

import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    /** Kept, because a sound that nobody holds can end in the middle. */
    private var sound: Ringtone? = null

    // Every app on the phone can open this page and send something along. None of it says where EDRAK begins.
    override fun getInitialRoute(): String = "/"

    override fun getDartEntrypointFunctionName(): String = "main"

    override fun shouldHandleDeeplinking(): Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // What no package tells the app. The other side is lib/platform/phone_access.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "edrak/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "maker" -> result.success(Build.MANUFACTURER)
                "fullScreenAllowed" -> result.success(fullScreenAllowed())
                "openFullScreenSettings" -> result.success(openFullScreenSettings())
                "warn" -> {
                    if (call.argument<Boolean>("vibrate") == true) vibrate()
                    if (call.argument<Boolean>("sound") == true) play()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Twice, as a notification: the person's own settings for it count. */
    private fun vibrate() {
        val effect = VibrationEffect.createWaveform(longArrayOf(0, 200, 120, 200), -1)
        val vibrator =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                getSystemService(VibratorManager::class.java).defaultVibrator
            } else {
                getSystemService(Vibrator::class.java)
            }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_NOTIFICATION))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(effect, notification)
        }
    }

    /** The sound that this phone has for notifications. In silent mode there is none. */
    private fun play() {
        sound?.stop()
        val address = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        sound =
            RingtoneManager.getRingtone(this, address)?.apply {
                audioAttributes = notification
                play()
            }
    }

    private val notification: AudioAttributes
        get() =
            AudioAttributes
                .Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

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
