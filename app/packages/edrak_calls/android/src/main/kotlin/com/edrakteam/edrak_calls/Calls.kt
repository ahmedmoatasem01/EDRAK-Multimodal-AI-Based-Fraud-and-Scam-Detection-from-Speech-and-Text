package com.edrakteam.edrak_calls

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat

/** [token] can only read this call and decline it. Null when the app itself says that it rings. */
internal data class Ringing(
    val callId: String,
    val token: String?,
    val name: String?,
    val saved: Boolean,
)

internal class Talking(
    val callId: String,
    val name: String?,
    /** When they began to talk, in milliseconds. Null before that. */
    val since: Long?,
)

internal class Warning(
    val title: String,
    val line: String,
    val sound: Boolean,
    val vibrate: Boolean,
    val fill: Boolean,
)

/** The one call of this phone, for the service, the pages and Dart. Everything here runs on the main thread. */
internal object Calls {
    /** Longer than this it never rings, whatever gets lost (rule R2). */
    const val RING_TIME = 45_000L

    var ringing: Ringing? = null
        private set
    var talking: Talking? = null
        private set

    /** The page of the app, when it is open. */
    var page: Page? = null

    /** Null while no Dart runs. */
    var tellDart: ((what: String, callId: String) -> Unit)? = null

    /** What ended here. A push about it can still be on its way. */
    private val over = ArrayDeque<String>()
    private val main = Handler(Looper.getMainLooper())

    fun ring(
        context: Context,
        call: Ringing,
    ) {
        if (call.callId in over) return
        if (talking != null) {
            // The app takes an answer back that never reached the server. A push about that call is only late.
            if (talking?.callId != call.callId || call.token != null) return
            talking = null
        }
        val before = ringing
        if (before != null && before.callId != call.callId) return
        // The app and the push both tell of the same call. The names of the app are newer, the token comes with the push.
        val now = Ringing(call.callId, call.token ?: before?.token, call.name ?: before?.name, call.saved)
        ringing = now
        app = context.applicationContext
        if (asks == null && now.token != null) {
            // Not in the service: Android can refuse it, and the ringing must end all the same.
            asks =
                ServerQuestion(context.applicationContext, now.callId, now.token).apply {
                    whileItRings { main.post { stopRinging(now.callId) } }
                }
        }
        // Anything else that is new does not change what the phone shows.
        if (before != null) return
        main.postDelayed(TOO_LONG, RING_TIME)
        page?.comeOverTheLock()
        serve(context, CallService.RING)
    }

    fun talk(
        context: Context,
        call: Talking,
    ) {
        if (call.callId in over) return
        endRinging()
        talking = call
        serve(context, CallService.TALK)
    }

    /**
     * The person has to know something now, while they talk (plan, rule R4). [fill]: it is about this call, so its page
     * may lie over the lock.
     */
    fun warn(
        context: Context,
        callId: String,
        what: Warning,
    ) {
        if (what.sound) WarningSound.tone()
        if (what.vibrate) WarningSound.vibrate(context)
        if (talking?.callId == callId && page?.isSeen != true) {
            Notes(context).warn(callId, what.title, what.line, what.fill)
        }
    }

    /** The page came or went while it rings. */
    fun look(context: Context) {
        if (ringing == null || CallService.look()) return
        // Android refused the service while the app was closed. With the page open it does not.
        if (page?.isInFront == true) serve(context, CallService.RING)
    }

    /** [callId] null: whatever there is. */
    fun end(
        context: Context,
        callId: String? = null,
    ) {
        if (callId != null) {
            over.addLast(callId)
            if (over.size > 20) over.removeFirst()
        }
        if (callId == null || ringing?.callId == callId) endRinging()
        if (callId == null || talking?.callId == callId) talking = null
        if (ringing != null || talking != null) return
        CallService.stop(context)
        page?.nothingToShow()
    }

    private fun endRinging() {
        ringing = null
        asks?.stop()
        asks = null
        main.removeCallbacks(TOO_LONG)
    }

    private val TOO_LONG = Runnable { ringing?.let { stopRinging(it.callId) } }

    /** Not when it was answered in the meantime. */
    private fun stopRinging(callId: String) {
        if (ringing?.callId == callId) app?.let { end(it, callId) }
    }

    private var app: Context? = null
    private var asks: ServerQuestion? = null

    private fun serve(
        context: Context,
        what: String,
    ) {
        val intent = Intent(context, CallService::class.java).setAction(what)
        try {
            ContextCompat.startForegroundService(context, intent)
        } catch (_: RuntimeException) {
            // Android lets no service start now. The notification alone rings too, and ends by itself.
            if (what == CallService.RING) ringing?.let { Notes(context).showRing(it) }
        }
    }

    fun isLocked(context: Context) = context.getSystemService(KeyguardManager::class.java).isKeyguardLocked
}
