package zhou.solab.tools

import android.content.Context
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

// A-M2: accessToken, apkMcpToken and aiApiKey were dead properties (no
// reader anywhere; snapshot and applyPatch had no callers) stored as
// plaintext in SharedPreferences. The surface is removed; constructing
// SettingsStore must scrub legacy values left on disk by older installs
// without touching live settings and without regenerating any token.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class SettingsStoreLegacySecretScrubTest {

    @Test
    fun legacyPlaintextSecretsAreScrubbedAndLiveSettingsSurvive() {
        val context = RuntimeEnvironment.getApplication()
        val prefs = context.getSharedPreferences("solab_so_engine", Context.MODE_PRIVATE)
        prefs.edit()
            .putString("accessToken", "legacy-access-token")
            .putString("apkMcpToken", "legacy-apk-token")
            .putString("aiApiKey", "legacy-ai-key")
            .putInt("port", 8123)
            .commit()

        val store = SettingsStore(context)

        assertFalse(prefs.contains("accessToken"))
        assertFalse(prefs.contains("apkMcpToken"))
        assertFalse(prefs.contains("aiApiKey"))
        assertEquals(8123, store.port)

        // A second construction (the store is built all over the engine)
        // must not resurrect any of the scrubbed keys.
        SettingsStore(context)
        assertFalse(prefs.contains("accessToken"))
        assertFalse(prefs.contains("apkMcpToken"))
        assertFalse(prefs.contains("aiApiKey"))
    }
}
