package com.psyche.kelivo

import android.os.Looper
import com.psyche.kelivo.background.BackgroundRuntime
import com.psyche.kelivo.scheduled.ScheduledTasks
import com.psyche.kelivo.workspace.WorkspaceEvents
import com.psyche.kelivo.workspace.WorkspacePlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicInteger

// E-M14/E-M15: a second engine must not steal the shared singletons'
// channels or the workspace event sink, the UI engine takes over from a
// background owner, and Application.onTrimMemory reaches MemPressure with
// no Activity involved.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = KelivoApplication::class)
class EngineChannelOwnerTest {
    private class Messenger : BinaryMessenger {
        val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler>()
        val sent = mutableListOf<Pair<String, Any?>>()
        override fun setMessageHandler(
            channel: String,
            handler: BinaryMessenger.BinaryMessageHandler?,
        ) {
            if (handler == null) handlers.remove(channel) else handlers[channel] = handler
        }
        override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)
        override fun send(
            channel: String,
            message: ByteBuffer?,
            callback: BinaryMessenger.BinaryReply?,
        ) {
            if (message != null) {
                message.flip()
                sent += channel to StandardMethodCodec.INSTANCE.decodeEnvelope(message)
            }
            val reply = StandardMethodCodec.INSTANCE.encodeSuccessEnvelope(null)
            reply.flip()
            callback?.reply(reply)
        }
        fun listen(channel: String) {
            val data = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("listen", null))
            data.flip()
            handlers.getValue(channel).onMessage(data) { }
        }
    }

    private val app get() = RuntimeEnvironment.getApplication() as KelivoApplication

    @Test fun firstEngineOwnsAndSecondIsRejected() {
        val owner = EngineChannelOwner("test")
        val ui = Messenger()
        val background = Messenger()
        assertTrue(owner.claim(ui, authoritative = true))
        // Same messenger again: Activity recreate on the persistent engine.
        assertTrue(owner.claim(ui, authoritative = true))
        assertFalse(owner.claim(background, authoritative = false))
        // The rejected claim did not move ownership.
        assertTrue(owner.claim(ui, authoritative = false))
    }

    @Test fun authoritativeEngineTakesOverFromBackgroundOwner() {
        val owner = EngineChannelOwner("test")
        val background = Messenger()
        val ui = Messenger()
        assertTrue(owner.claim(background, authoritative = false))
        var previous: BinaryMessenger? = null
        assertTrue(owner.claim(ui, authoritative = true) { previous = it })
        assertTrue(previous === background)
        // After takeover the background engine cannot claim back.
        assertFalse(owner.claim(background, authoritative = false))
    }

    @Test fun workspaceSecondEngineGetsNoHandlersAndUiTakeoverClearsBackground() {
        val plugin = WorkspacePlugin(app)
        val background = Messenger()
        val ui = Messenger()
        // Headless start: background engine configures first.
        plugin.configure(background)
        assertTrue(background.handlers.containsKey(WorkspacePlugin.CHANNEL_NAME))
        assertTrue(background.handlers.containsKey(WorkspacePlugin.EVENT_CHANNEL_NAME))
        // UI appears and takes over; background handlers are cleared.
        plugin.configure(ui, authoritative = true)
        assertFalse(background.handlers.containsKey(WorkspacePlugin.CHANNEL_NAME))
        assertFalse(background.handlers.containsKey(WorkspacePlugin.EVENT_CHANNEL_NAME))
        assertTrue(ui.handlers.containsKey(WorkspacePlugin.CHANNEL_NAME))
        assertTrue(ui.handlers.containsKey(WorkspacePlugin.EVENT_CHANNEL_NAME))
        // A later background engine is rejected outright: no sink to steal.
        val late = Messenger()
        plugin.configure(late)
        assertTrue(late.handlers.isEmpty())
        plugin.dispose()
    }

    @Test fun backgroundAndScheduledChannelsAreNotStolen() {
        val runtime = BackgroundRuntime(app)
        val scheduled = ScheduledTasks(app)
        val ui = Messenger()
        val background = Messenger()
        runtime.configure(ui, authoritative = true)
        scheduled.configure(ui, authoritative = true)
        runtime.configure(background)
        scheduled.configure(background)
        assertTrue(background.handlers.isEmpty())
        assertTrue(ui.handlers.containsKey("app.mobile_background"))
        assertTrue(ui.handlers.containsKey("app.scheduled_tasks"))
    }

    @Test fun eventSinkResetQueuesForNewOwnerInsteadOfFeedingOldSink() {
        val events = WorkspaceEvents()
        val delivered = mutableListOf<Any?>()
        val oldSink = object : EventChannel.EventSink {
            override fun success(event: Any?) { delivered += "old" to event }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun endOfStream() {}
        }
        val newSink = object : EventChannel.EventSink {
            override fun success(event: Any?) { delivered += "new" to event }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun endOfStream() {}
        }
        events.onListen(null, oldSink)
        events.resetSink()
        events.emit(mapOf("type" to "chunk"))
        shadowOf(Looper.getMainLooper()).idle()
        // Nothing went to the losing isolate's sink; the payload queued.
        assertTrue(delivered.isEmpty())
        events.onListen(null, newSink)
        assertEquals(1, delivered.size)
        assertTrue(delivered.single().toString().startsWith("(new,"))
    }

    @Test fun applicationTrimMemoryReachesMemPressureWithoutActivity() {
        val runs = AtomicInteger(0)
        zhou.solab.tools.MemPressure.registerCleanup("e-m15-test") { runs.incrementAndGet() }
        // Below the cleanup threshold nothing runs.
        app.onTrimMemory(5)
        assertEquals(0, runs.get())
        // RUNNING_LOW and above run the hooks exactly once per callback.
        app.onTrimMemory(20)
        assertEquals(1, runs.get())
    }
}
