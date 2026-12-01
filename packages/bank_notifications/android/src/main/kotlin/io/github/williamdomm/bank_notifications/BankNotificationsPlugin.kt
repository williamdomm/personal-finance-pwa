package io.github.williamdomm.bank_notifications

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.NotificationListenerService
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Dart API: isEnabled, openSettings, getPending, remove(ids), and an event stream that fires
 * when a new notification was queued while the app is running.
 */
class BankNotificationsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private lateinit var context: Context
    private lateinit var methods: MethodChannel
    private lateinit var events: EventChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        methods = MethodChannel(binding.binaryMessenger, "io.github.williamdomm/bank_notifications")
        methods.setMethodCallHandler(this)
        events = EventChannel(binding.binaryMessenger, "io.github.williamdomm/bank_notifications/events")
        events.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        sink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "isEnabled" -> result.success(isEnabled())
                "openSettings" -> {
                    openSettings()
                    result.success(null)
                }
                "getPending" -> result.success(BankNotificationListener.load(context))
                "remove" -> {
                    BankNotificationListener.remove(context, (call.argument<List<String>>("ids") ?: emptyList()).toSet())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("bank_notifications", e.message, null)
        }
    }

    /** The notification listener service the app declares (a subclass of [BankNotificationListener]). */
    private fun component(): ComponentName {
        val found = context.packageManager
            .queryIntentServices(Intent(NotificationListenerService.SERVICE_INTERFACE).setPackage(context.packageName), 0)
            .firstOrNull()?.serviceInfo
        return if (found != null) ComponentName(found.packageName, found.name) else ComponentName(context, BankNotificationListener::class.java)
    }

    private fun isEnabled(): Boolean {
        val flat = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
        val me = component()
        return flat.split(":").mapNotNull { ComponentName.unflattenFromString(it) }.any { it == me }
    }

    /** Opens the switch for this app directly where Android allows it, else the list. */
    private fun openSettings() {
        val component = component()
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, component.flattenToString())
        } else {
            Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (_: Exception) {
            context.startActivity(Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    companion object {
        @Volatile
        private var sink: EventChannel.EventSink? = null
        private val main = Handler(Looper.getMainLooper())

        fun notifyNew() {
            main.post { sink?.success(null) }
        }
    }
}
