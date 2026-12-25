package com.edrakteam.edrak_calls

import android.Manifest
import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.ServiceCompat

/** Keeps the app alive while a phone rings and while two people talk. Without it Android ends the call in the pocket. */
class CallService : Service() {
    private var awake: PowerManager.WakeLock? = null
    private val sound by lazy { RingSound(this) }
    private val around by lazy { Around(this) { Calls.talking?.let { hangUp(it.callId) } } }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = this
    }

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        val callId = intent?.getStringExtra(Page.CALL)
        when (intent?.action) {
            DECLINE -> decline(callId)
            HANG_UP -> callId?.let { hangUp(it) }
        }
        show()
        return START_NOT_STICKY
    }

    /** What there is now. */
    fun show() {
        val ringing = Calls.ringing
        val talking = Calls.talking
        when {
            ringing != null -> ring(ringing)
            talking != null -> talk(talking)
            else -> {
                // Whoever starts this service promises Android a notification, also when the call is over already.
                if (!shown) front(Notes.OPEN_ID, Notes(this).talk(Talking("", null, null)), CALL)
                leave()
            }
        }
    }

    private var shown = false

    /** Which line of a ringing call stands there: the quiet one of an open page, or the loud one. */
    private var ringsOpen: Boolean? = null

    private fun ring(call: Ringing) {
        val open = Calls.page?.isInFront == true
        // Never the same line again: Android 12 ends the sound of a line that comes a second time.
        if (ringsOpen != open) {
            ringsOpen = open
            front(if (open) Notes.OPEN_ID else Notes.RING_ID, Notes(this).ring(call, open), CALL)
        }
        if (open) {
            // It may stand there from the time before this service ran.
            Notes(this).clear()
            sound.start()
        } else {
            sound.stop()
        }
        stayAwake()
    }

    private fun hangUp(callId: String) {
        Calls.tellDart?.invoke("hungUp", callId) ?: Calls.end(this, callId)
    }

    private fun talk(call: Talking) {
        quiet()
        if (call.since != null) around.start()
        val listens = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        front(Notes.TALK_ID, Notes(this).talk(call), if (listens) CALL or MICROPHONE else CALL)
    }

    private fun decline(callId: String?) {
        val call = Calls.ringing?.takeIf { it.callId == callId } ?: return
        // The app may know nothing of this call. The server hears of it either way, and twice is once.
        if (call.token != null) ServerQuestion(this, call.callId, call.token).decline()
        Calls.tellDart?.invoke("declined", call.callId)
        Calls.end(this, call.callId)
    }

    private fun front(
        id: Int,
        note: Notification,
        kinds: Int,
    ) {
        try {
            ServiceCompat.startForeground(this, id, note, if (Build.VERSION.SDK_INT >= 30) kinds else kinds and CALL)
            shown = true
        } catch (_: RuntimeException) {
            // Refused, for example without the microphone. The call itself does not end because of it.
            if (id == Notes.RING_ID) Calls.ringing?.let { Notes(this).showRing(it) }
        }
    }

    /** The screen may be off, and the phone has to hear when the caller gives up. */
    private fun stayAwake() {
        if (awake != null) return
        awake =
            getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "edrak:ring")
                .apply { acquire(Calls.RING_TIME) }
    }

    private fun quiet() {
        ringsOpen = null
        sound.stop()
        awake?.let { if (it.isHeld) it.release() }
        awake = null
        Notes(this).clear()
    }

    private fun leave() {
        quiet()
        around.stop()
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    /** The person threw the app away in the middle of a call. Dart is gone, and with it the sound. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        Calls.talking?.let { Calls.end(this, it.callId) }
    }

    override fun onDestroy() {
        running = null
        quiet()
        around.stop()
        super.onDestroy()
    }

    companion object {
        const val RING = "ring"
        const val TALK = "talk"
        const val DECLINE = "decline"
        const val HANG_UP = "hang_up"
        private const val CALL = ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL
        private const val MICROPHONE = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE

        private var running: CallService? = null

        /** False when it does not run. */
        fun look(): Boolean {
            running?.show()
            return running != null
        }

        fun stop(context: Context) {
            running?.leave() ?: Notes(context).clear()
        }
    }
}
