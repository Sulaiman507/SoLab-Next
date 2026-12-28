package com.psyche.kelivo.workspace

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import java.util.ArrayDeque

/**
 * Broadcast sink for `app.workspace/events`. Events are always posted to the
 * main looper. Until a listener attaches, payloads are queued so a late
 * Dart subscription does not drop the first extract/exec chunks.
 */
class WorkspaceEvents : EventChannel.StreamHandler {
    private companion object {
        /** Cap on the pre-subscription queue. A session that keeps emitting with
         *  no listener (dropped session, app backgrounded) used to grow this
         *  queue without bound — each entry holds up to one 8 KB output chunk. */
        const val MAX_PENDING = 256
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val lock = Any()
    private var sink: EventChannel.EventSink? = null
    private val pending = ArrayDeque<Map<String, Any?>>()

    fun emit(event: Map<String, Any?>) {
        mainHandler.post {
            // E-m37: never call the sink while holding the lock; a
            // throwing sink must not lose queued events or propagate.
            val current = synchronized(lock) {
                val current = sink
                if (current == null) {
                    pending.addLast(event)
                    while (pending.size > MAX_PENDING) pending.removeFirst()
                }
                current
            }
            if (current != null) runCatching { current.success(event) }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        val queued = synchronized(lock) {
            sink = events
            val snapshot = pending.toList()
            pending.clear()
            snapshot
        }
        queued.forEach { event ->
            runCatching { events?.success(event) }
        }
    }

    // E-M14: ownership moved to another engine; the old sink belongs to the
    // losing isolate and must not receive further events. Queued payloads
    // stay for the new owner's first listen.
    fun resetSink() {
        synchronized(lock) {
            sink = null
        }
    }

    override fun onCancel(arguments: Any?) {
        synchronized(lock) {
            sink = null
        }
    }
}
