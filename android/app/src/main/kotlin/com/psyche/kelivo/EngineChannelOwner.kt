package com.psyche.kelivo

import android.util.Log
import io.flutter.plugin.common.BinaryMessenger

// E-M14: the shared singletons (workspace, background runtime, scheduled
// tasks) live on KelivoApplication, but two Flutter engines can exist in one
// process: the persistent UI engine and the lazy KelivoApplication.engine
// forced by the generation service for scheduled runs. Both used to call
// configure(messenger) on the same singleton, so the second engine stole
// the single event sink and the native-to-Dart channel, and both isolates
// could drive the same exec/pty session maps.
//
// Ownership rule: the first messenger to configure owns the channels.
// Re-configuring with the same messenger is idempotent (Activity recreate
// on the persistent engine). A different messenger is rejected and logged,
// unless it is authoritative (the UI engine), which takes over from a
// background owner that configured first in a headless process start; the
// previous owner's handlers are cleared through onTakeover so the losing
// isolate gets MissingPlugin instead of silently sharing state.
class EngineChannelOwner(private val tag: String) {
    private var owner: BinaryMessenger? = null

    // Returns true when the caller may register its handlers on messenger.
    // onTakeover runs with the previous owner before ownership moves, so the
    // caller can unregister the old engine's handlers first.
    @Synchronized
    fun claim(
        messenger: BinaryMessenger,
        authoritative: Boolean,
        onTakeover: (BinaryMessenger) -> Unit = {},
    ): Boolean {
        val current = owner
        if (current == null || current === messenger) {
            owner = messenger
            return true
        }
        if (!authoritative) {
            Log.w(
                "EngineChannelOwner",
                "$tag: ignoring configure from a second engine; " +
                    "the first engine keeps the channels (E-M14)",
            )
            return false
        }
        Log.w(
            "EngineChannelOwner",
            "$tag: UI engine taking over channels from the background engine (E-M14)",
        )
        onTakeover(current)
        owner = messenger
        return true
    }
}
