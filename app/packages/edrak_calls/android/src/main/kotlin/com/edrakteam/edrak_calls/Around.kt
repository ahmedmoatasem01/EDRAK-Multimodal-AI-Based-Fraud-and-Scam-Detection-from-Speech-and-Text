package com.edrakteam.edrak_calls

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager

/**
 * What happens around the phone while two people talk. The screen goes dark at the ear, so that no cheek hangs up, but
 * only while the sound comes out there. A normal phone call that is answered ends the call of EDRAK, as on an iPhone:
 * Android gives the microphone to the phone call, and the other person would hear nothing and not know why.
 */
internal class Around(
    context: Context,
    private val phoneCall: () -> Unit,
) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val power = context.getSystemService(PowerManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var dark: PowerManager.WakeLock? = null
    private var looks = false

    private val look =
        object : Runnable {
            override fun run() {
                if (audio.mode == AudioManager.MODE_IN_CALL) {
                    stop()
                    return phoneCall()
                }
                if (isAtTheEar()) darken() else brighten()
                main.postDelayed(this, LOOK_EVERY)
            }
        }

    fun start() {
        if (looks) return
        looks = true
        main.post(look)
    }

    fun stop() {
        looks = false
        main.removeCallbacks(look)
        brighten()
    }

    private fun isAtTheEar(): Boolean {
        if (audio.mode != AudioManager.MODE_IN_COMMUNICATION) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return audio.communicationDevice?.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
        }
        @Suppress("DEPRECATION")
        return !audio.isSpeakerphoneOn && !audio.isBluetoothScoOn && !audio.isWiredHeadsetOn
    }

    private fun darken() {
        if (dark != null || !power.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) return
        // It ends by itself when the app dies. No call of EDRAK is longer than a day.
        dark =
            power
                .newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "edrak:ear")
                .apply { acquire(DAY) }
    }

    /** Waits until the phone is away from the ear: the screen must not light up there. */
    private fun brighten() {
        dark?.let { if (it.isHeld) it.release(PowerManager.RELEASE_FLAG_WAIT_FOR_NO_PROXIMITY) }
        dark = null
    }

    private companion object {
        const val LOOK_EVERY = 500L
        const val DAY = 24 * 60 * 60 * 1000L
    }
}
