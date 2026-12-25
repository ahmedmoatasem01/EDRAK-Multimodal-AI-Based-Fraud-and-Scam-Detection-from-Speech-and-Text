package com.edrakteam.edrak_calls

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.Person

/** The lines of a call on the screen of the phone. */
internal class Notes(
    private val context: Context,
) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /**
     * Rings until it is gone. While the app is [open] its page shows the call, so there is only a quiet line, and the
     * service makes the sound.
     */
    fun ring(
        call: Ringing,
        open: Boolean,
    ): Notification {
        makeChannels()
        val title = call.name ?: context.getString(R.string.edrak_push_call)
        val person = Person.Builder().setName(title).setImportant(true).build()
        val decline = service(CallService.DECLINE, call.callId)
        val note =
            note(if (open) QUIET else LOUD, call.callId)
                .setContentText(
                    context.getString(if (call.saved) R.string.edrak_push_call else R.string.edrak_not_in_contacts),
                ).setPriority(if (open) NotificationCompat.PRIORITY_LOW else NotificationCompat.PRIORITY_MAX)
                .setStyle(NotificationCompat.CallStyle.forIncomingCall(person, decline, page(call.callId, true)))
                .setTimeoutAfter(Calls.RING_TIME)
        if (open) return note.build()
        note.setFullScreenIntent(page(call.callId, false), true)
        return note.build().apply { flags = flags or Notification.FLAG_INSISTENT }
    }

    fun talk(call: Talking): Notification {
        makeChannels()
        val title = call.name ?: context.getString(R.string.edrak_push_call)
        val person = Person.Builder().setName(title).setImportant(true).build()
        return note(QUIET, call.callId)
            .setContentText(context.getString(R.string.edrak_running_call))
            .setStyle(NotificationCompat.CallStyle.forOngoingCall(person, service(CallService.HANG_UP, call.callId)))
            .setUsesChronometer(call.since != null)
            .setShowWhen(call.since != null)
            .setWhen(call.since ?: 0)
            .build()
    }

    /** Without the service. */
    @SuppressLint("MissingPermission")
    fun showRing(call: Ringing) = manager.notify(RING_ID, ring(call, open = false))

    fun clear() = manager.cancel(RING_ID)

    private fun note(
        channel: String,
        callId: String,
    ) = NotificationCompat
        .Builder(context, channel)
        .setSmallIcon(context.resources.getIdentifier("ic_notification", "drawable", context.packageName))
        .setCategory(NotificationCompat.CATEGORY_CALL)
        .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
        .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        .setContentIntent(page(callId, false))
        .setOngoing(true)

    private fun page(
        callId: String,
        answer: Boolean,
    ): PendingIntent {
        val open =
            context.packageManager
                .getLaunchIntentForPackage(context.packageName)!!
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(Page.CALL, callId)
                .putExtra(Page.ANSWER, answer)
        return PendingIntent.getActivity(context, if (answer) 1 else 0, open, FLAGS)
    }

    private fun service(
        what: String,
        callId: String,
    ): PendingIntent {
        val intent = Intent(context, CallService::class.java).setAction(what).putExtra(Page.CALL, callId)
        return PendingIntent.getService(context, 0, intent, FLAGS)
    }

    private fun makeChannels() {
        val loud =
            NotificationChannel(LOUD, context.getString(R.string.edrak_calls), NotificationManager.IMPORTANCE_HIGH)
        val sound =
            AudioAttributes
                .Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        loud.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE), sound)
        loud.enableVibration(true)
        loud.vibrationPattern = PATTERN
        loud.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        val quiet =
            NotificationChannel(
                QUIET,
                context.getString(R.string.edrak_running_call),
                NotificationManager.IMPORTANCE_LOW,
            )
        manager.createNotificationChannels(listOf(loud, quiet))
    }

    companion object {
        const val RING_ID = 71
        const val OPEN_ID = 72
        const val TALK_ID = 73

        /** Like a phone: one second, one second of rest. */
        val PATTERN = longArrayOf(0, 1000, 1000)

        private const val LOUD = "calls"
        private const val QUIET = "running_calls"
        private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        /** Before Android 14 every app may show a call on the whole screen. */
        fun mayFillTheScreen(context: Context) =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                context.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()
    }
}
