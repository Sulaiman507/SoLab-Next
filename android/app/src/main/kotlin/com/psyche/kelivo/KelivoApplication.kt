package com.psyche.kelivo

import android.app.Application
import com.psyche.kelivo.background.BackgroundRuntime
import com.psyche.kelivo.workspace.WorkspacePlugin
import com.psyche.kelivo.scheduled.ScheduledTasks
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

// One Dart isolate and database owner per process, independent of its UI.
class KelivoApplication : Application() {
    val backgroundRuntime by lazy { BackgroundRuntime(this) }
    val scheduledTasks by lazy { ScheduledTasks(this) }
    val workspace by lazy { WorkspacePlugin(this) }
    val deviceTools by lazy { DeviceLocalToolsHandler(this) }

    override fun onCreate() {
        super.onCreate()
        // E-M15: memory-pressure cleanup must also work with no Activity
        // (service-only mode: cached engine and MCP alive, UI destroyed),
        // so MemPressure is initialized and fed from the Application, which
        // the system always calls, instead of only from MainActivity.
        // init is idempotent; MainActivity still calls it on the UI path.
        zhou.solab.tools.MemPressure.init(this)
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        // E-M15: forward here, not from the Activity. Android dispatches
        // onTrimMemory to both Application and Activities, so forwarding in
        // both places would run every cleanup hook twice; the Activity
        // override was removed and this is the single entry point. It also
        // fires when no Activity exists, which the old Activity-only
        // forwarding missed entirely.
        zhou.solab.tools.MemPressure.onTrimMemory(level)
    }

    private val engineHolder = lazy {
        FlutterEngine(this).also { engine ->
            val messenger = engine.dartExecutor.binaryMessenger
            // 手建引擎不会走 FlutterActivity.configureFlutterEngine 的
            // GeneratedPluginRegistrant（release 版对宿主提供的引擎还直接短路），
            // 必须**在 Dart 入口前**显式注册，否则这条 isolate 上的
            // shared_preferences 等通道全部 MissingPluginException。
            io.flutter.plugins.GeneratedPluginRegistrant.registerWith(engine)
            // E-M14: this background engine is not authoritative. If the UI
            // engine already configured the shared singletons, these calls
            // are ignored instead of stealing their channels and event sink;
            // if this engine runs first (headless start), the UI engine
            // takes ownership over when it appears.
            backgroundRuntime.configure(messenger)
            scheduledTasks.configure(messenger)
            workspace.configure(messenger)
            deviceTools.configure(messenger)
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        }
    }

    val hasEngine get() = engineHolder.isInitialized()
    val engine: FlutterEngine get() = engineHolder.value
}
