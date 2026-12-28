package zhou.solab.engine

import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

data class Workspace(
    val id: String,
    val source: SoSource,
    val data: ByteArray,
    val elf: ElfFile,
    val temporary: Boolean,
    val originalSha256: String,
    val analysisInputSource: String,
    val structureRecovery: JSONObject,
    val edits: MutableMap<String, EditSession> = ConcurrentHashMap(),
    var lastAccessMillis: Long = System.currentTimeMillis(),
    // U1 (2026-12-04): owning Dart workspace/project id ("" = default/unbound
    // scope) + isolation flag, tagged at open time. A workspace is visible
    // only to calls from its owner scope (see EngineRuntimeScope.kt).
    val ownerWorkspaceId: String = "",
    val ownerIsolated: Boolean = false,
    // Canonical engine work-dir root the workspace was opened under ("" when
    // opened with no path-mode work directory). Isolated scopes re-validate
    // the source against this root on every use.
    val ownerRootCanonical: String = "",
)

internal data class SourceSummary(
    val architecture: String,
    val bits: Int,
    val endian: String,
    val hasDebugInfo: Boolean,
    val stripped: Boolean,
)

internal data class DisasmCursorState(
    val workspaceId: String,
    val editSessionId: String,
    val locator: String,
    val byteOffset: Int,
    val limit: Int,
    val maxBytes: Int,
    val vaEnd: Long = 0,
    val includePseudocode: Boolean = false,
)

data class EditSession(
    val id: String,
    val data: ByteArray,
    var revision: Int = 0,
    val patches: MutableList<PatchRecord> = mutableListOf(),
    val snapshots: MutableList<Snapshot> = mutableListOf(),
    val undone: MutableList<PatchRecord> = mutableListOf(),
    // U1 (2026-12-04): inherited from the parent Workspace at creation.
    // Enforcement happens at workspace resolution (a session is never
    // reached without its parent), this records the owner for the record.
    val ownerWorkspaceId: String = "",
    val ownerIsolated: Boolean = false,
    val createdAtMillis: Long = System.currentTimeMillis(),
    // m-65: parsed ELF cache keyed by revision; edit paths re-parsed
    // the whole session data on every call.
    var cachedElf: ElfFile? = null,
    var cachedElfRevision: Int = -1,
)

internal data class EmulatorSession(
    val id: String,
    val workspaceId: String,
    val editSessionId: String,
    val architecture: String,
    val data: ByteArray,
    val live: UnidbgEmulator.LiveSession? = null,
    val createdAt: Long = System.currentTimeMillis(),
)

data class Snapshot(
    val revision: Int,
    val sha256: String,
    val timeMillis: Long,
    val patchCount: Int,
    val file: File,
    val id: String = UUID.randomUUID().toString(),
    val protected: Boolean = false,
)

data class PatchRecord(
    val timeMillis: Long,
    val kind: String,
    val locator: String,
    val fileOffset: Int,
    val oldHex: String,
    val newHex: String,
    val asm: String = "",
)
