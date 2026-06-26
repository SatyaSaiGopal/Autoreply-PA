package com.autopa.autopa

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Singleton event bus: bridges Android services → Flutter EventChannel.
 * Since NotificationListenerService runs in the same process as MainActivity,
 * a static reference to the EventSink is safe and efficient.
 */
object AutoPAEvents {
    private var sink: EventChannel.EventSink? = null
    private val handler = Handler(Looper.getMainLooper())

    fun register(eventSink: EventChannel.EventSink?) {
        sink = eventSink
    }

    /** Emit an event to Flutter. Always dispatched on the main thread. */
    fun emit(data: Map<String, Any?>) {
        handler.post {
            sink?.success(data)
        }
    }
}
