package com.edrakteam.edrak_calls

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

internal fun vibratorOf(context: Context): Vibrator =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        context.getSystemService(VibratorManager::class.java).defaultVibrator
    } else {
        context.getSystemService(Vibrator::class.java)
    }

/** The ringing while the page of the app is in front, where a notification would only be in the way. */
internal class RingSound(
    private val context: Context,
) {
    private var tone: Ringtone? = null
    private var shakes: Vibrator? = null

    fun start() {
        if (tone != null || shakes != null) return
        val audio = context.getSystemService(AudioManager::class.java)
        if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) return
        vibrate()
        // The person talks to somebody else, with the phone at the ear.
        if (audio.mode == AudioManager.MODE_IN_CALL || audio.mode == AudioManager.MODE_IN_COMMUNICATION) return
        val address = RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_RINGTONE) ?: return
        tone =
            RingtoneManager.getRingtone(context, address)?.apply {
                audioAttributes = RING
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isLooping = true
                play()
            }
    }

    fun stop() {
        tone?.stop()
        tone = null
        shakes?.cancel()
        shakes = null
    }

    private fun vibrate() {
        val vibrator = vibratorOf(context)
        shakes = vibrator
        val effect = VibrationEffect.createWaveform(Notes.PATTERN, 0)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_RINGTONE))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(effect, RING)
        }
    }

    private companion object {
        val RING: AudioAttributes =
            AudioAttributes
                .Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
    }
}
