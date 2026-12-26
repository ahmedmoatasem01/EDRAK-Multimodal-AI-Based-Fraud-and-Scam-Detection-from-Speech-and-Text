package com.edrakteam.edrak_calls

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/** The other side is `AndroidCalls` in lib/edrak_calls.dart. */
class EdrakCallsPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.NewIntentListener {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var binding: ActivityPluginBinding? = null
    private val tell: (String, String) -> Unit = { what, callId -> channel.invokeMethod(what, callId) }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "edrak_calls/calls")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        if (Calls.tellDart === tell) Calls.tellDart = null
    }

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        val callId = call.argument<String>("call_id")
        val name = call.argument<String>("name")
        when (call.method) {
            "listen" -> {
                Calls.tellDart = tell
                // Null, or the call that was answered before Dart was there.
                result.success(Calls.page?.first?.first)
                Calls.page?.first = null
                return
            }
            "know" -> Names(context).write(call.argument<Map<String, Any>>("what")!!)
            "forget" -> {
                Names(context).forget()
                Notes(context).clearWarning()
                Calls.end(context)
            }
            "ring" -> Calls.ring(context, Ringing(callId!!, null, name, call.argument<Boolean>("saved")!!))
            "talk" -> Calls.talk(context, Talking(callId!!, name, call.argument<Number>("since")?.toLong()))
            "end" -> Calls.end(context, callId)
            "warn" -> {
                fun has(what: String) = call.argument<Boolean>(what)!!
                val warning =
                    Warning(
                        call.argument<String>("title")!!,
                        call.argument<String>("line")!!,
                        has("sound"),
                        has("vibrate"),
                        has("fill"),
                    )
                Calls.warn(context, callId!!, warning)
            }
            "showCall" -> Calls.page?.showCall()
            "leaveCall" -> Calls.page?.leaveCall(call.argument<Boolean>("ask")!!)
            "hide" -> Calls.page?.activity?.moveTaskToBack(true)
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding
        binding.addOnNewIntentListener(this)
        Calls.page = Page(binding.activity).also { it.open(binding.activity.intent) }
    }

    override fun onNewIntent(intent: android.content.Intent): Boolean {
        Calls.page?.open(intent)
        // The others may want to see it too.
        return false
    }

    override fun onDetachedFromActivity() {
        binding?.removeOnNewIntentListener(this)
        binding = null
        Calls.page?.close()
        Calls.page = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
}
