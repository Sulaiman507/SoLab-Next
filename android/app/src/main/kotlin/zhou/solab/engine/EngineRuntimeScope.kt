package zhou.solab.engine

import java.io.File

/**
 * U1 (2026-12-04): owner scope of one so_analyze call, threaded from Dart.
 *
 * Dart resolves the calling conversation's workspace/project once per tool
 * call (ProjectScope: id + isolated flag) and passes it down the channel as
 * `ownerWorkspaceId` / `ownerIsolated`. The dispatch layer installs it here
 * for the duration of that one call; every workspace/job lookup below reads
 * it back. No lookup trusts a bare id anymore.
 *
 * A ThreadLocal (not a plain var): each MethodChannel dispatch runs
 * synchronously on its executor thread (SolabChannel.runAsync), so the scope
 * cannot leak into a concurrent call. Anything outside a dispatch
 * (background runner threads, unit tests) sees the default scope ("", not
 * isolated) — the legacy unowned behavior. Internal store writes
 * (BlutterResultStore.update/commit) deliberately do NOT read this: the
 * runner backends call them from background threads, and ownership is
 * enforced at the coordinator's entry points instead.
 */
internal data class SoOwnerScope(val workspaceId: String, val isolated: Boolean)

internal object SoScopeHolder {
    private val local = ThreadLocal<SoOwnerScope>()

    fun current(): SoOwnerScope = local.get() ?: SoOwnerScope("", false)

    fun <T> run(scope: SoOwnerScope, block: () -> T): T {
        val previous = local.get()
        local.set(scope)
        try {
            return block()
        } finally {
            if (previous == null) local.remove() else local.set(previous)
        }
    }
}

/**
 * Scoped workspace lookup: null when missing, foreign-owned, or failing
 * path re-validation. Callers treat null as "gone" — the same
 * WORKSPACE_NOT_FOUND either way, so a foreign id is indistinguishable
 * from a nonexistent one (no existence leak).
 */
internal fun EngineRuntime.scopedWorkspace(id: String): Workspace? {
    val ws = workspaces[id] ?: return null
    if (!isWorkspaceVisible(ws)) return null
    ws.lastAccessMillis = System.currentTimeMillis()
    return ws
}

/** Create an edit session on an already-validated workspace, inheriting its owner. */
internal fun EngineRuntime.createEditSession(workspaceId: String, sessionId: String, data: ByteArray): EditSession {
    val ws = workspace(workspaceId)
    val session = EditSession(sessionId, data, ownerWorkspaceId = ws.ownerWorkspaceId, ownerIsolated = ws.ownerIsolated)
    registerEditSession(ws, session)
    return session
}

// m-64: each edit session holds a full .so copy; cap sessions per
// workspace, evicting the oldest (and its snapshot files).
internal const val MAX_EDIT_SESSIONS_PER_WORKSPACE = 8

internal fun EngineRuntime.registerEditSession(ws: Workspace, session: EditSession) {
    ws.edits[session.id] = session
    while (ws.edits.size > MAX_EDIT_SESSIONS_PER_WORKSPACE) {
        val oldest = ws.edits.values
            .filter { it.id != session.id }
            .minByOrNull { it.createdAtMillis } ?: break
        ws.edits.remove(oldest.id)
        clearSessionSnapshots(oldest)
    }
}

/** Scoped emulator-session lookup: null when missing or when its workspace belongs to another scope. */
internal fun EngineRuntime.scopedEmulatorSession(id: String): EmulatorSession? {
    val session = emulatorSessions[id] ?: return null
    return if (scopedWorkspace(session.workspaceId) != null) session else null
}

/** Workspace ids visible to the current call — rich "gone" errors must list only these, never foreign ids. */
internal fun EngineRuntime.visibleWorkspaceIds(): List<String> =
    workspaces.values.filter { isWorkspaceVisible(it) }.map { it.id }

internal fun EngineRuntime.isWorkspaceVisible(ws: Workspace): Boolean {
    val scope = SoScopeHolder.current()
    // Strict owner match: a workspace opened in another project/workspace is
    // invisible here, isolated or not (2026-10-03: different projects must
    // never interoperate). The default/unbound scope owns "".
    if (ws.ownerWorkspaceId != scope.workspaceId) return false
    // Isolated scopes additionally re-validate the source against the root
    // the workspace was opened under (setWorkDirectoryPath never clears live
    // workspaces, so a workDir switch is exactly how a foreign root would
    // reach one).
    if (scope.isolated && !isSourcePathValidForScope(ws)) return false
    return true
}

internal fun EngineRuntime.isSourcePathValidForScope(ws: Workspace): Boolean {
    val ownerRoot = ws.ownerRootCanonical.takeIf { it.isNotBlank() }
        // No root was recorded at open (engine workDir was not a plain path
        // yet — e.g. never synced): nothing to compare against, so the
        // owner-match in isWorkspaceVisible is the gate. Failing closed
        // here would make the workspace unusable forever.
        ?: return true
    // The engine work directory must still point at the root this workspace
    // was opened under. setWorkDirectoryPath never clears live workspaces,
    // so a root switch is exactly how a stale workspace from another root
    // would linger — reject it in isolated scopes.
    // Deliberately NOT requiring the source APK/.so itself to live under
    // the root: APKs legitimately live outside the project dir (Downloads,
    // the workbench dir), and the owner-match already blocks cross-scope
    // access — the source path adds no isolation, only false rejections.
    val currentRoot = workDir?.takeIf { it.isPathMode }?.rootPath
        ?.let { runCatching { File(it).canonicalPath }.getOrNull() }
        // WorkDir absent / not a plain path: cannot compare roots, owner
        // match is the gate.
        ?: return true
    return currentRoot == ownerRoot
}
