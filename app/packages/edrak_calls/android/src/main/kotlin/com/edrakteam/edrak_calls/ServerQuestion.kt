package com.edrakteam.edrak_calls

import android.content.Context
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/** What a closed phone asks the server about a call that rings, with the token of the push. */
internal class ServerQuestion(
    context: Context,
    private val callId: String,
    private val token: String,
) {
    private val names = Names(context)

    @Volatile
    private var stopped = false

    fun stop() {
        stopped = true
    }

    /** Calls [over] once, when the caller gave up. Without a network it goes on ringing. */
    fun whileItRings(over: () -> Unit) {
        thread(name = "edrak-ring") {
            while (!stopped) {
                val rings =
                    try {
                        ask("GET", "")?.let { it.optString("state") != "ended" } ?: false
                    } catch (_: Exception) {
                        true
                    }
                if (!rings && !stopped) {
                    over()
                    return@thread
                }
                Thread.sleep(LOOK_EVERY)
            }
        }
    }

    fun decline() {
        thread(name = "edrak-decline") {
            repeat(TRIES) {
                try {
                    ask("POST", "/decline")
                    return@thread
                } catch (_: Exception) {
                    Thread.sleep(LOOK_EVERY)
                }
            }
        }
    }

    /** Null when the server knows no such call. Throws when there is no answer. */
    private fun ask(
        method: String,
        what: String,
    ): JSONObject? {
        val server = names.server ?: throw IOException("no address")
        val line = URL("$server/v1/calls/$callId$what").openConnection() as HttpURLConnection
        try {
            line.requestMethod = method
            line.connectTimeout = WAIT
            line.readTimeout = WAIT
            line.instanceFollowRedirects = false
            line.setRequestProperty("Authorization", "Bearer $token")
            return when (line.responseCode) {
                200 -> JSONObject(line.inputStream.bufferedReader().readText())
                401, 403, 404 -> null
                else -> throw IOException("${line.responseCode}")
            }
        } finally {
            line.disconnect()
        }
    }

    private companion object {
        const val LOOK_EVERY = 2_000L
        const val WAIT = 5_000
        const val TRIES = 5
    }
}
