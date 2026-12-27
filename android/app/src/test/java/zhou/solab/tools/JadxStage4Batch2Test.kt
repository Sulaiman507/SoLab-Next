package zhou.solab.tools

import org.jf.dexlib2.AccessFlags
import org.jf.dexlib2.DexFileFactory
import org.jf.dexlib2.Opcode
import org.jf.dexlib2.Opcodes
import org.jf.dexlib2.immutable.ImmutableClassDef
import org.jf.dexlib2.immutable.ImmutableDexFile
import org.jf.dexlib2.immutable.ImmutableMethod
import org.jf.dexlib2.immutable.ImmutableMethodImplementation
import org.jf.dexlib2.immutable.ImmutableMethodParameter
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction10x
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

// Stage 4 batch 2: M-16 (failed jadx action / failed save must not
// destroy the previous save output), M-02 (workaround text must match
// the failure classification), M-15 diagnostics only (load-failure
// evidence preserved, message corrected, three-state separation;
// CLASS_NOT_FOUND code and error mapping unchanged).
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class JadxStage4Batch2Test {
    private lateinit var dir: File

    @Before
    fun setUp() {
        TaskCancel.reset()
        dir = kotlin.io.path.createTempDirectory("jadx-stage4-batch2").toFile()
    }

    @After
    fun tearDown() {
        TaskCancel.reset()
        dir.deleteRecursively()
    }

    private fun validDexBytes(classType: String = "Lcom/example/Present;"): ByteArray {
        val method = ImmutableMethod(
            classType,
            "noop",
            emptyList<ImmutableMethodParameter>(),
            "V",
            AccessFlags.PUBLIC.value or AccessFlags.STATIC.value,
            emptySet<org.jf.dexlib2.iface.Annotation>(),
            emptySet<org.jf.dexlib2.HiddenApiRestriction>(),
            ImmutableMethodImplementation(
                0,
                listOf(ImmutableInstruction10x(Opcode.RETURN_VOID)),
                emptyList(),
                emptyList(),
            ),
        )
        val classDef = ImmutableClassDef(
            classType,
            AccessFlags.PUBLIC.value,
            "Ljava/lang/Object;",
            emptyList<String>(),
            null,
            emptySet<org.jf.dexlib2.iface.Annotation>(),
            emptyList<org.jf.dexlib2.immutable.ImmutableField>(),
            listOf(method),
        )
        val out = File(dir, "seed-${System.nanoTime()}.dex")
        DexFileFactory.writeDexFile(
            out.absolutePath,
            ImmutableDexFile(Opcodes.getDefault(), listOf(classDef)),
        )
        return out.readBytes()
    }

    private fun apkWith(entries: List<Pair<String, ByteArray>>): File {
        val apk = File(dir, "test-${System.nanoTime()}.apk")
        ZipOutputStream(apk.outputStream()).use { zip ->
            for ((name, bytes) in entries) {
                zip.putNextEntry(ZipEntry(name))
                zip.write(bytes)
                zip.closeEntry()
            }
        }
        return apk
    }

    // A truncated second dex with a corrupted recorded CRC. Measured
    // in CI: neither ZipFile (stored entry) nor jadx load throws for
    // this - jadx silently loads 0 classes - so the fallback's dex
    // header check (declared size vs actual) is what must count it
    // as failed instead of searched.
    private fun apkWithCorruptSecondDex(): File {
        val valid = validDexBytes()
        val truncated = valid.copyOf(valid.size / 2)
        val apk = File(dir, "corrupt-${System.nanoTime()}.apk")
        ZipOutputStream(apk.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("classes.dex"))
            zip.write(valid)
            zip.closeEntry()
            val crc = CRC32().apply { update(truncated) }.value
            val entry = ZipEntry("classes2.dex").apply {
                method = ZipEntry.STORED
                size = truncated.size.toLong()
                compressedSize = truncated.size.toLong()
                this.crc = crc
            }
            zip.putNextEntry(entry)
            zip.write(truncated)
            zip.closeEntry()
        }
        // ZipOutputStream refuses to write a wrong CRC, so corrupt the
        // recorded CRC in both headers after the fact.
        val bytes = apk.readBytes()
        val name = "classes2.dex".toByteArray()
        var patched = 0
        for (i in 0..bytes.size - name.size) {
            if (!bytes.copyOfRange(i, i + name.size).contentEquals(name)) {
                continue
            }
            // Local header: signature at name-30, CRC at signature+14.
            // Central header: signature at name-46, CRC at signature+16.
            for ((sigOffset, crcOffset) in listOf(30 to 14, 46 to 16)) {
                val sig = i - sigOffset
                if (sig < 0) continue
                val isLocal = sigOffset == 30 &&
                    bytes[sig] == 'P'.code.toByte() &&
                    bytes[sig + 3] == 4.toByte()
                val isCentral = sigOffset == 46 &&
                    bytes[sig] == 'P'.code.toByte() &&
                    bytes[sig + 3] == 2.toByte()
                if (isLocal || isCentral) {
                    for (k in 0 until 4) {
                        bytes[sig + crcOffset + k] =
                            (bytes[sig + crcOffset + k].toInt() xor 0xFF)
                                .toByte()
                    }
                    patched++
                }
            }
        }
        check(patched == 2) { "expected 2 CRC fields patched, got $patched" }
        apk.writeBytes(bytes)
        return apk
    }

    private fun appCache(): File = File(dir, "app-cache-${System.nanoTime()}")
        .apply { mkdirs() }

    // ---- M-15: three-state separation with preserved evidence ----

    @Test
    fun absentAfterSearchingEveryDexIsConclusive() {
        val apk = apkWith(listOf("classes.dex" to validDexBytes()))
        val outcome = SolabJadxTool.decompileClassFromDexes(
            apk, appCache(), "com.example.Missing",
        )
        assertTrue(outcome is SolabJadxTool.DexClassSearchOutcome.Absent)
        val diag = (outcome as SolabJadxTool.DexClassSearchOutcome.Absent)
            .diagnostics
        assertEquals(1, diag.dexesSearched)
        assertEquals(0, diag.dexesFailed)
        assertTrue(diag.conclusive)
    }

    @Test
    fun failedDexMakesAbsenceInconclusiveWithEvidence() {
        val apk = apkWithCorruptSecondDex()
        val outcome = SolabJadxTool.decompileClassFromDexes(
            apk, appCache(), "com.example.Missing",
        )
        assertTrue(
            outcome is SolabJadxTool.DexClassSearchOutcome.Inconclusive,
        )
        val diag = (outcome as SolabJadxTool.DexClassSearchOutcome.Inconclusive)
            .diagnostics
        assertEquals(1, diag.dexesSearched)
        assertEquals(1, diag.dexesFailed)
        assertNotNull(diag.firstLoadError)
        assertFalse(diag.conclusive)
    }

    @Test
    fun noDexAtAllIsInconclusiveNotAbsent() {
        val apk = apkWith(listOf("AndroidManifest.xml" to byteArrayOf(1, 2, 3)))
        val outcome = SolabJadxTool.decompileClassFromDexes(
            apk, appCache(), "com.example.Missing",
        )
        assertTrue(
            outcome is SolabJadxTool.DexClassSearchOutcome.Inconclusive,
        )
        val diag = (outcome as SolabJadxTool.DexClassSearchOutcome.Inconclusive)
            .diagnostics
        assertEquals(0, diag.dexesSearched)
        assertEquals(0, diag.dexesFailed)
    }

    @Test
    fun foundClassStillReturnsCodeAndSourceDex() {
        val apk = apkWith(listOf("classes.dex" to validDexBytes()))
        val outcome = SolabJadxTool.decompileClassFromDexes(
            apk, appCache(), "com.example.Present",
        )
        assertTrue(outcome is SolabJadxTool.DexClassSearchOutcome.Found)
        val result = (outcome as SolabJadxTool.DexClassSearchOutcome.Found)
            .result
        assertTrue(result.optBoolean("ok", false))
        assertEquals("classes.dex", result.optString("sourceDex"))
        assertTrue(result.optString("code").contains("Present"))
    }

    @Test
    fun classNotFoundMessageMatchesEvidence() {
        val inconclusive = SolabJadxTool.classNotFoundMessage(
            "com.example.Missing",
            SolabJadxTool.JadxSearchDiagnostics(
                dexesSearched = 1,
                dexesFailed = 2,
                firstLoadError = "java.io.IOException: bad crc",
            ),
        )
        assertTrue(inconclusive.contains("结果不确定"))
        assertTrue(inconclusive.contains("bad crc"))

        // Over the whole-APK limit the whole load was never attempted,
        // so the message must not claim it failed.
        val overLimit = SolabJadxTool.classNotFoundMessage(
            "com.example.Missing",
            SolabJadxTool.JadxSearchDiagnostics(
                dexesSearched = 3,
                overWholeApkLimit = true,
            ),
        )
        assertTrue(overLimit.contains("未尝试整包"))
        assertFalse(overLimit.contains("整包 load 失败"))

        val wholeFailed = SolabJadxTool.classNotFoundMessage(
            "com.example.Missing",
            SolabJadxTool.JadxSearchDiagnostics(
                dexesSearched = 2,
                wholeApkAttempted = true,
                wholeApkLoadError = "jadx.core.utils.exceptions.JadxException: x",
            ),
        )
        assertTrue(wholeFailed.contains("整包 load 失败"))
        assertTrue(wholeFailed.contains("JadxException"))
    }

    // ---- M-02: workaround text follows the classification ----

    @Test
    fun workaroundTextMatchesClassification() {
        val poisoned = SolabJadxTool.jadxFailureWorkaround(
            wholeApk = true, initFailure = true, poisonedClass = true,
        )
        assertTrue(poisoned.contains("重启 App"))
        assertFalse(poisoned.contains("精准反编译"))

        val init = SolabJadxTool.jadxFailureWorkaround(
            wholeApk = true, initFailure = true, poisonedClass = false,
        )
        assertTrue(init.contains("初始化失败"))

        // Unclassified failure must not assert an init failure or that
        // the APK is undamaged; the cause chain is the evidence.
        val unclassified = SolabJadxTool.jadxFailureWorkaround(
            wholeApk = true, initFailure = false, poisonedClass = false,
        )
        assertFalse(unclassified.contains("非 APK 损坏"))
        assertTrue(unclassified.contains("不能断定"))
        assertTrue(unclassified.contains("根因链"))

        val unclassifiedDex = SolabJadxTool.jadxFailureWorkaround(
            wholeApk = false, initFailure = false, poisonedClass = false,
        )
        assertTrue(unclassifiedDex.contains("不能断定"))
    }

    // ---- M-16: temp dir + rename publish, previous output survives ----

    @Test
    fun publishReplacesPreviousOutputOnlyOnSuccess() {
        val parent = File(dir, "output/jadx").apply { mkdirs() }
        val finalDir = File(parent, "app").apply { mkdirs() }
        File(finalDir, "old.java").writeText("old")
        val tempDir = File(parent, ".jadx-save-tmp-app-1").apply { mkdirs() }
        File(tempDir, "new.java").writeText("new")

        SolabJadxTool.publishSaveOutput(tempDir, finalDir)

        assertFalse(File(finalDir, "old.java").exists())
        assertEquals("new", File(finalDir, "new.java").readText())
        assertFalse(tempDir.exists())
        assertTrue(
            parent.listFiles()!!.none {
                it.name.startsWith(".jadx-save-backup-")
            },
        )
    }

    @Test
    fun publishFailureKeepsPreviousOutput() {
        val parent = File(dir, "output/jadx").apply { mkdirs() }
        val finalDir = File(parent, "app").apply { mkdirs() }
        File(finalDir, "old.java").writeText("old")
        val missingTemp = File(parent, ".jadx-save-tmp-app-gone")

        try {
            SolabJadxTool.publishSaveOutput(missingTemp, finalDir)
            throw AssertionError("publish of a missing temp dir must fail")
        } catch (expected: IllegalStateException) {
            // expected
        }
        assertEquals("old", File(finalDir, "old.java").readText())
    }

    @Test
    fun recoverRestoresBackupWhenFinalMissingAndCleansStaleTemp() {
        val parent = File(dir, "output/jadx").apply { mkdirs() }
        val backup = File(parent, ".jadx-save-backup-app-42")
            .apply { mkdirs() }
        File(backup, "kept.java").writeText("kept")
        val staleTemp = File(parent, ".jadx-save-tmp-app-42")
            .apply { mkdirs() }
        File(staleTemp, "partial.java").writeText("partial")

        SolabJadxTool.recoverSaveOutput(parent, "app")

        assertEquals(
            "kept",
            File(parent, "app/kept.java").readText(),
        )
        assertFalse(staleTemp.exists())
        assertFalse(backup.exists())
    }

    @Test
    fun recoverKeepsFinalAndDropsStaleBackupAndTemp() {
        val parent = File(dir, "output/jadx").apply { mkdirs() }
        val finalDir = File(parent, "app").apply { mkdirs() }
        File(finalDir, "current.java").writeText("current")
        val backup = File(parent, ".jadx-save-backup-app-7")
            .apply { mkdirs() }
        File(backup, "older.java").writeText("older")
        val staleTemp = File(parent, ".jadx-save-tmp-app-7")
            .apply { mkdirs() }

        SolabJadxTool.recoverSaveOutput(parent, "app")

        assertEquals(
            "current",
            File(finalDir, "current.java").readText(),
        )
        assertFalse(backup.exists())
        assertFalse(staleTemp.exists())
    }

    @Test
    fun failedListActionDoesNotDeletePreviousSaveOutput() {
        val workDir = File(dir, "work").apply { mkdirs() }
        val previous = File(workDir, "SoLab/output/jadx/broken")
            .apply { mkdirs() }
        File(previous, "kept.java").writeText("kept")
        val broken = File(dir, "broken.dex")
        broken.writeBytes("not a real dex".toByteArray())

        val result = SolabJadxTool.handle(
            RuntimeEnvironment.getApplication(),
            JSONObject()
                .put("path", broken.absolutePath)
                .put("action", "list")
                .put("workDir", workDir.absolutePath),
        )

        // Whether jadx throws (JADX_*) or returns an empty list, the
        // previous save output is not this action's to delete.
        assertEquals("kept", File(previous, "kept.java").readText())
        if (!result.optBoolean("ok", false)) {
            val code = result.getJSONObject("error").optString("code")
            assertTrue(code.startsWith("JADX_"))
        }
    }
}
