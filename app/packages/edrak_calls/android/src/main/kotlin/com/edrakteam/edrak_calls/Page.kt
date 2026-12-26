package com.edrakteam.edrak_calls

import android.app.Activity
import android.app.Application
import android.app.KeyguardManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager

/**
 * The page of the app, and when it may show over the lock of the phone: only for a call, and only the page of the call.
 * Whoever holds the phone must not get to the chats that way. So a cover lies over the page until Dart says that the
 * page of the call is there, and the page goes back behind the lock before Dart leaves it.
 */
internal class Page(
    val activity: Activity,
) : Application.ActivityLifecycleCallbacks {
    private val main = Handler(Looper.getMainLooper())
    private var cover: View? = null
    private var resumed = false

    /** The page of the call may lie there now. */
    private var callShows = false

    val isInFront get() = resumed && !Calls.isLocked(activity)

    /** Also over the lock. Not with a dark screen. At the ear it only looks dark. */
    val isSeen get() = resumed && activity.getSystemService(PowerManager::class.java).isInteractive

    /** Dart was not there yet. It asks for it. */
    var first: Pair<String, Boolean>? = null

    init {
        activity.application.registerActivityLifecycleCallbacks(this)
    }

    fun close() {
        activity.application.unregisterActivityLifecycleCallbacks(this)
        main.removeCallbacksAndMessages(null)
    }

    /** Somebody touched the line of a call, or Android opened the page over the lock. */
    fun open(intent: Intent) {
        val callId = intent.getStringExtra(CALL) ?: return
        val answer = intent.getBooleanExtra(ANSWER, false)
        intent.removeExtra(CALL)
        if (intent.getBooleanExtra(WARNED, false)) {
            if (Calls.talking?.callId == callId) showWarning()
            return
        }
        // The page can be opened from outside. Only the call that rings here counts.
        if (Calls.ringing?.callId != callId) return
        comeOverTheLock()
        if (!answer) return
        first = callId to true
        Calls.tellDart?.let {
            first = null
            it("answered", callId)
        }
    }

    /** With the cover. It does nothing on an open phone, or when the person did not allow calls on the whole screen. */
    fun comeOverTheLock() {
        if (!Calls.isLocked(activity) || !Notes.mayFillTheScreen(activity)) return
        putCover()
        overLock(true, wake = true)
        main.removeCallbacksAndMessages(null)
        main.postDelayed({ goBehindTheLock() }, WAIT_FOR_DART)
    }

    /** Dart has opened the page of the call, or does it now. What lay there before must not shine through. */
    private fun showWarning() {
        comeOverTheLock()
        if (cover != null && callShows) main.postDelayed({ showCall() }, PAGE_COMES)
    }

    private fun putCover() {
        if (cover != null) return
        cover =
            View(activity).apply {
                val look = activity.resources.getIdentifier("launch_background", "drawable", activity.packageName)
                if (look != 0) setBackgroundResource(look)
                isClickable = true
            }
        val full = ViewGroup.LayoutParams.MATCH_PARENT
        activity.addContentView(cover, ViewGroup.LayoutParams(full, full))
    }

    /** The page of the call is there. It stays over the lock for as long as it is open, but wakes no phone. */
    fun showCall() {
        main.removeCallbacksAndMessages(null)
        callShows = true
        overLock(true, wake = false)
        uncover()
    }

    /** The call was over before Dart could show it. */
    fun nothingToShow() {
        if (cover != null) leaveCall(ask = false)
    }

    /** [ask]: the person wants to go on from the call into the app, so the phone asks for its PIN. */
    fun leaveCall(ask: Boolean) {
        main.removeCallbacksAndMessages(null)
        if (!ask || !Calls.isLocked(activity)) return goBehindTheLock()
        putCover()
        val lock = activity.getSystemService(KeyguardManager::class.java)
        lock.requestDismissKeyguard(
            activity,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissError() = goBehindTheLock()

                override fun onDismissSucceeded() = goBehindTheLock()

                override fun onDismissCancelled() = goBehindTheLock()
            },
        )
    }

    private fun goBehindTheLock() {
        callShows = false
        overLock(false, wake = false)
        uncover()
    }

    private fun uncover() {
        cover?.let { (it.parent as? ViewGroup)?.removeView(it) }
        cover = null
    }

    private fun overLock(
        on: Boolean,
        wake: Boolean,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            activity.setShowWhenLocked(on)
            activity.setTurnScreenOn(wake)
        } else {
            activity.window.run {
                setFlags(if (on) SHOW else 0, SHOW)
                setFlags(if (wake) WAKE else 0, WAKE)
            }
        }
    }

    override fun onActivityResumed(who: Activity) {
        if (who !== activity) return
        resumed = true
        // Whoever sees the app sees the card.
        Notes(activity).clearWarning()
        Calls.look(activity)
    }

    override fun onActivityStopped(who: Activity) {
        if (who !== activity) return
        resumed = false
        // Still ringing: now the phone has to show it.
        Calls.look(activity)
    }

    override fun onActivityPaused(who: Activity) = Unit

    override fun onActivityStarted(who: Activity) = Unit

    override fun onActivityCreated(
        who: Activity,
        state: Bundle?,
    ) = Unit

    override fun onActivitySaveInstanceState(
        who: Activity,
        state: Bundle,
    ) = Unit

    override fun onActivityDestroyed(who: Activity) = Unit

    companion object {
        const val CALL = "edrak_call"
        const val ANSWER = "edrak_answer"
        const val WARNED = "edrak_warned"

        @Suppress("DEPRECATION")
        private const val SHOW = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED

        @Suppress("DEPRECATION")
        private const val WAKE = WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON

        /** A closed app needs a while to start. */
        private const val WAIT_FOR_DART = 20_000L

        /** A page of the app moves in that long, `EdrakMotions.settle`. */
        private const val PAGE_COMES = 700L
    }
}
