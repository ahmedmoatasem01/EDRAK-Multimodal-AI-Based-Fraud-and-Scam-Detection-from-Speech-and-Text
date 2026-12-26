package com.edrakteam.edrak_calls

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationAttributes
import android.os.VibrationEffect
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

/**
 * What the person hears and feels of a warning while they talk (plan, rule R4). The tone is part of the sound of the
 * call: it comes out where the voice of the other person comes out, as loud as that, and the phone takes it out of what
 * its microphone hears.
 */
internal object WarningSound {
    private const val RATE = 48_000
    private const val LOUD = 0.35

    /** Height and seconds. Zero is silence. */
    private val NOTES = listOf(880.0 to 0.14, 0.0 to 0.04, 1174.7 to 0.2, 0.0 to 0.16)

    /** A sudden beginning or end would crackle. */
    private const val SOFT_S = 0.01

    private val wave: ShortArray by lazy {
        val once = NOTES.flatMap { (height, seconds) -> note(height, seconds) }
        (once + once).toShortArray()
    }

    private fun note(
        height: Double,
        seconds: Double,
    ): List<Short> {
        val count = (RATE * seconds).toInt()
        val soft = RATE * SOFT_S
        return List(count) { at ->
            val edge = min(1.0, min(at, count - at) / soft)
            (sin(2 * PI * height * at / RATE) * edge * LOUD * Short.MAX_VALUE).toInt().toShort()
        }
    }

    fun tone() {
        val sound = wave
        try {
            val track =
                AudioTrack
                    .Builder()
                    .setAudioAttributes(CALL)
                    .setAudioFormat(
                        AudioFormat
                            .Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(RATE)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build(),
                    ).setTransferMode(AudioTrack.MODE_STATIC)
                    .setBufferSizeInBytes(sound.size * 2)
                    .build()
            track.write(sound, 0, sound.size)
            track.play()
            Handler(Looper.getMainLooper()).postDelayed({ track.release() }, 1000L * sound.size / RATE + 500)
        } catch (_: RuntimeException) {
            // The phone has no place for one more sound. It still vibrates, and the card is there.
        }
    }

    /** Twice, as for a warning in a chat. */
    fun vibrate(context: Context) {
        val effect = VibrationEffect.createWaveform(longArrayOf(0, 200, 120, 200), -1)
        val vibrator = vibratorOf(context)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_NOTIFICATION))
        } else {
            val asNotification = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build()
            @Suppress("DEPRECATION")
            vibrator.vibrate(effect, asNotification)
        }
    }

    private val CALL: AudioAttributes
        get() =
            AudioAttributes
                .Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
}
