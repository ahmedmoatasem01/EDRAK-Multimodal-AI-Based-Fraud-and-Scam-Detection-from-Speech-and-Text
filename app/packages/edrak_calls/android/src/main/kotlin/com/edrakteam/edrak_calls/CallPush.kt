package com.edrakteam.edrak_calls

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * The push that lets a closed phone ring. Google's service on the phone sends it to every receiver of the app, so the
 * Firebase package is not needed for it, and no Dart has to run.
 */
class CallPush : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.getStringExtra("type") != "call") return
        val callId = intent.getStringExtra("call_id") ?: return
        val chatId = intent.getStringExtra("conversation_id") ?: return
        // Without the names nobody is signed in here any more.
        val names = Names(context)
        if (!names.exist) return
        val known = names.of(chatId)
        Calls.ring(context, Ringing(callId, intent.getStringExtra("ring_token"), known?.name, known?.saved ?: true))
    }
}
