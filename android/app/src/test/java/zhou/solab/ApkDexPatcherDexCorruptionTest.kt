package zhou.solab

import org.jf.dexlib2.AccessFlags
import org.jf.dexlib2.DexFileFactory
import org.jf.dexlib2.Opcode
import org.jf.dexlib2.Opcodes
import org.jf.dexlib2.iface.instruction.Instruction
import org.jf.dexlib2.iface.instruction.NarrowLiteralInstruction
import org.jf.dexlib2.iface.instruction.WideLiteralInstruction
import org.jf.dexlib2.immutable.ImmutableClassDef
import org.jf.dexlib2.immutable.ImmutableDexFile
import org.jf.dexlib2.immutable.ImmutableMethod
import org.jf.dexlib2.immutable.ImmutableMethodImplementation
import org.jf.dexlib2.immutable.ImmutableMethodParameter
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction10x
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction21c
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction21ih
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction21lh
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction31i
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction35c
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction3rc
import org.jf.dexlib2.immutable.reference.ImmutableMethodReference
import org.jf.dexlib2.immutable.reference.ImmutableStringReference
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

// Stage 4 batch 1: silent DEX corruption items M-17 and M-18.
// M-17: range-form loadLibrary NOP padding used 5 NOPs for a 3-code-unit
// instruction (and the range opcode was never matched at all).
// M-18: makeMaskedConst shifted HIGH16 values as if dexlib2 used raw hat
// literals; the pinning test below proves it uses real values.
class ApkDexPatcherDexCorruptionTest {

    private fun method(
        classType: String,
        name: String,
        registerCount: Int,
        insns: List<ImmutableInstruction>,
    ): ImmutableMethod = ImmutableMethod(
        classType,
        name,
        emptyList<ImmutableMethodParameter>(),
        "V",
        AccessFlags.PUBLIC.value or AccessFlags.STATIC.value,
        emptySet<org.jf.dexlib2.iface.Annotation>(),
        emptySet<org.jf.dexlib2.HiddenApiRestriction>(),
        ImmutableMethodImplementation(registerCount, insns, emptyList(), emptyList()),
    )

    private fun writeDex(classType: String, methods: List<ImmutableMethod>): File {
        val classDef = ImmutableClassDef(
            classType,
            AccessFlags.PUBLIC.value,
            "Ljava/lang/Object;",
            emptyList(),
            null,
            emptySet(),
            emptyList(),
            methods,
        )
        val root = Files.createTempDirectory("dexcorruption").toFile()
        val out = File(root, "classes.dex")
        DexFileFactory.writeDexFile(
            out.absolutePath,
            ImmutableDexFile(Opcodes.getDefault(), listOf(classDef)),
        )
        return out
    }

    private fun readInsns(dexFile: File): List<Instruction> {
        val dex = DexFileFactory.loadDexFile(dexFile, Opcodes.getDefault())
        val impl = dex.classes.first().methods.first().implementation!!
        return impl.instructions.toList()
    }

    // M-18 pin: dexlib2 2.5.2 constructors and narrowLiteral/wideLiteral
    // carry the REAL value for 21ih/21lh, not the raw 16-bit hat field.
    // A raw hat literal is rejected by the constructor. This verdict is
    // what makes the FLAG_SECURE and splash-delay value checks correct
    // as-is, and the old ushr 12 / ushr 48 write side wrong.
    @Test
    fun high16LiteralSemanticsAreRealValues() {
        val narrow = ImmutableInstruction21ih(Opcode.CONST_HIGH16, 0, 0x20000000)
        assertEquals(0x20000000, narrow.narrowLiteral)
        val wide = ImmutableInstruction21lh(
            Opcode.CONST_WIDE_HIGH16,
            2,
            0x1234000000000000L,
        )
        assertEquals(0x1234000000000000L, wide.wideLiteral)
        assertThrows(IllegalArgumentException::class.java) {
            ImmutableInstruction21ih(Opcode.CONST_HIGH16, 0, 0x2000)
        }
        assertThrows(IllegalArgumentException::class.java) {
            ImmutableInstruction21lh(Opcode.CONST_WIDE_HIGH16, 0, 0x1234L)
        }

        val dexFile = writeDex(
            "Lcom/x/High16;",
            listOf(
                method(
                    "Lcom/x/High16;",
                    "load",
                    4,
                    listOf(narrow, wide, ImmutableInstruction10x(Opcode.RETURN_VOID)),
                ),
            ),
        )
        try {
            val insns = readInsns(dexFile)
            assertEquals(
                0x20000000,
                (insns[0] as NarrowLiteralInstruction).narrowLiteral,
            )
            assertEquals(
                0x1234000000000000L,
                (insns[1] as WideLiteralInstruction).wideLiteral,
            )
        } finally {
            dexFile.parentFile.deleteRecursively()
        }
    }

    // M-18 fix, narrow: masking a HIGH16 const must preserve the real
    // value. The old ushr 12 turned 0x20000000 into 0x20000.
    @Test
    fun makeMaskedConstPreservesHigh16Value() {
        val ins = ImmutableInstruction21ih(Opcode.CONST_HIGH16, 0, 0x20000000)
        val masked = ApkDexPatcher.makeMaskedConst(ins, 0x2000L.inv())
        assertEquals(Opcode.CONST_HIGH16, masked.opcode)
        assertEquals(
            0x20000000,
            (masked as NarrowLiteralInstruction).narrowLiteral,
        )
        val cleared = ApkDexPatcher.makeMaskedConst(ins, 0x20000000L.inv())
        assertEquals(0, (cleared as NarrowLiteralInstruction).narrowLiteral)
    }

    // M-18 fix, wide: const-wide/high16 is format 21lh. The old code
    // built a 21ih with that opcode, which dexlib2 rejects outright, so
    // the branch could only throw. Round-trip through a real DEX.
    @Test
    fun makeMaskedConstWideHigh16RoundTrips() {
        val ins = ImmutableInstruction21lh(
            Opcode.CONST_WIDE_HIGH16,
            2,
            0x1234000000000000L,
        )
        val masked = ApkDexPatcher.makeMaskedConst(ins, 0x2000L.inv())
        assertEquals(Opcode.CONST_WIDE_HIGH16, masked.opcode)
        assertEquals(
            0x1234000000000000L,
            (masked as WideLiteralInstruction).wideLiteral,
        )

        val dexFile = writeDex(
            "Lcom/x/WideHigh16;",
            listOf(
                method(
                    "Lcom/x/WideHigh16;",
                    "load",
                    4,
                    listOf(masked, ImmutableInstruction10x(Opcode.RETURN_VOID)),
                ),
            ),
        )
        try {
            val insns = readInsns(dexFile)
            assertEquals(Opcode.CONST_WIDE_HIGH16, insns[0].opcode)
            assertEquals(
                0x1234000000000000L,
                (insns[0] as WideLiteralInstruction).wideLiteral,
            )
        } finally {
            dexFile.parentFile.deleteRecursively()
        }
    }

    // M-18 same-shape defect in makeZeroConst, reachable for real: a
    // const-wide/high16 splash delay. The old 21ih construction threw,
    // the per-class catch swallowed it, and the whole class was skipped.
    @Test
    fun splashCountdownZeroesWideHigh16Delay() {
        val insns = listOf(
            ImmutableInstruction21lh(
                Opcode.CONST_WIDE_HIGH16,
                2,
                0x4000000000000000L,
            ),
            ImmutableInstruction35c(
                Opcode.INVOKE_VIRTUAL,
                4, 0, 1, 2, 3, 0,
                ImmutableMethodReference(
                    "Landroid/os/Handler;",
                    "postDelayed",
                    listOf("Ljava/lang/Runnable;", "J"),
                    "Z",
                ),
            ),
            ImmutableInstruction10x(Opcode.RETURN_VOID),
        )
        val dexFile = writeDex(
            "Lcom/x/SplashActivity;",
            listOf(method("Lcom/x/SplashActivity;", "splashStart", 4, insns)),
        )
        try {
            val result = ApkDexPatcher.patch(
                dexFile = dexFile,
                voidMethodNames = emptySet(),
                trueMethodNames = emptySet(),
                falseMethodNames = emptySet(),
                shortenSplashCountdown = true,
            )
            assertEquals(1, result.splashCountdownShortened)
            val after = readInsns(dexFile)
            assertEquals(Opcode.CONST_WIDE_HIGH16, after[0].opcode)
            assertEquals(0L, (after[0] as WideLiteralInstruction).wideLiteral)
        } finally {
            dexFile.parentFile.deleteRecursively()
        }
    }

    private fun loadLibraryDex(range: Boolean): File {
        val invoke: ImmutableInstruction = if (range) {
            // 3rc constructor order is (startRegister, registerCount),
            // unlike 35c which takes registerCount first.
            ImmutableInstruction3rc(
                Opcode.INVOKE_STATIC_RANGE,
                0,
                1,
                ImmutableMethodReference(
                    "Ljava/lang/System;",
                    "loadLibrary",
                    listOf("Ljava/lang/String;"),
                    "V",
                ),
            )
        } else {
            ImmutableInstruction35c(
                Opcode.INVOKE_STATIC,
                1, 0, 0, 0, 0, 0,
                ImmutableMethodReference(
                    "Ljava/lang/System;",
                    "loadLibrary",
                    listOf("Ljava/lang/String;"),
                    "V",
                ),
            )
        }
        val insns = listOf(
            ImmutableInstruction21c(
                Opcode.CONST_STRING,
                0,
                ImmutableStringReference("adsdk"),
            ),
            invoke,
            ImmutableInstruction31i(Opcode.CONST, 1, 0x12345678),
            ImmutableInstruction10x(Opcode.RETURN_VOID),
        )
        return writeDex(
            "Lcom/x/Loader;",
            listOf(method("Lcom/x/Loader;", "loadAds", 2, insns)),
        )
    }

    private fun assertLoadLibraryNoppedExactly(range: Boolean) {
        val dexFile = loadLibraryDex(range)
        try {
            val beforeUnits = readInsns(dexFile).sumOf { it.codeUnits }
            val result = ApkDexPatcher.patch(
                dexFile = dexFile,
                voidMethodNames = emptySet(),
                trueMethodNames = emptySet(),
                falseMethodNames = emptySet(),
                libKeywords = setOf("adsdk"),
            )
            assertEquals(1, result.nopLoadLibrary)
            val after = readInsns(dexFile)
            // Total code units unchanged: tryBlocks/debugItems offsets and
            // every following instruction stay where they were.
            assertEquals(beforeUnits, after.sumOf { it.codeUnits })
            assertEquals(
                listOf(
                    Opcode.CONST_STRING,
                    Opcode.NOP,
                    Opcode.NOP,
                    Opcode.NOP,
                    Opcode.CONST,
                    Opcode.RETURN_VOID,
                ),
                after.map { it.opcode },
            )
            assertEquals(
                0x12345678,
                (after[4] as NarrowLiteralInstruction).narrowLiteral,
            )
        } finally {
            dexFile.parentFile.deleteRecursively()
        }
    }

    // M-17: invoke-static/range is 3 code units, so exactly 3 NOPs.
    // Before the fix the range opcode was not matched at all, and the
    // padding count behind it was 5.
    @Test
    fun rangeLoadLibraryNoppedWithExactCodeUnits() {
        assertLoadLibraryNoppedExactly(range = true)
    }

    @Test
    fun plainLoadLibraryNoppedWithExactCodeUnits() {
        assertLoadLibraryNoppedExactly(range = false)
    }
}
