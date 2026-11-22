import 'dart:convert';

/// **通用内置技能**：与具体技术栈无关、对**所有助手**生效的工程方法论。
///
/// 与助手级技能（逆向助手那套 APK、开发助手那套 Android/Flutter/Web）分开管理：
/// 本文件是「通用」那一类，随包发布、只读，按需经 `get_solab_skill` 读取；
/// `SolabBuiltinSkills` 负责把「通用 + 当前助手专属」合成该助手可见的集合。
class SolabGeneralSkills {
  const SolabGeneralSkills._();

  static const activationHints = <String, String>{
    'general_task_intake':
        'Start any task with: goal / acceptance criteria / change surface / smallest implementation',
    'general_testing_discipline':
        'Write tests, run regressions, judge whether a failure was introduced by this change',
    'general_code_review':
        'Code review: an actionable checklist ordered by risk',
    'general_release_discipline':
        'Release: version, artifact verification and rollback point',
    'general_upstream_sync':
        'Discipline for syncing/merging with the upstream repo (upstream first)',
    'general_tool_workflow':
        'Tool workflow: discover what is available first, then read → analyse → plan → change → verify; delegate independent tasks',
  };

  static const activationRules = <String, List<String>>{
    'general_task_intake': [
      'Restate the goal and acceptance criteria in one or two sentences, then list the change surface (files/modules/callers/data) before touching anything.',
      'Ask only the minimal question without which you would get it wrong; do not ask just to confirm, and do not widen the change by guessing.',
      'Pick the smallest implementation that meets the acceptance criteria; opportunistically refactoring unrelated code is a common source of rework.',
    ],
    'general_testing_discipline': [
      'Run only the tests related to the change; the full suite is a release gate, not an inner loop.',
      'New behaviour gets new tests; fix a bug by first writing a failing test that reproduces it. Assert observable behaviour, not private fields.',
      'Time/random/network must be injectable (clock, seed, fake client); never use sleep-based timing.',
      'When a failure may pre-date this change, reproduce the baseline first (e.g. stash the change and re-run) before concluding; report the command and the numbers.',
    ],
    'general_code_review': [
      'Review in risk order: data integrity and migrations, auth and authorization, concurrency and races, error taxonomy, resource leaks, unbounded growth — naming and style last.',
      'Every finding must give a location, the risk, and an actionable alternative; separate "blocking" from "suggestion".',
      'Behaviour changes must come with tests; missing tests are listed as a blocking item on their own.',
    ],
    'general_release_discipline': [
      'Declare toolchain versions in one place and write the build command down, so any commit can rebuild the artifact.',
      'Evidence is "installed and exercised", not "build exit code 0"; signed artifacts must pass verification.',
      'Bump the version on every delivery and keep the previous artifact as the rollback point; release notes state only facts (what changed, what was verified, what was not).',
      'Never hand-edit generated output: fix the generator and regenerate.',
    ],
    'general_tool_workflow': [
      'Discover before acting: if you do not know what tools exist, check the tool map first (get_solab_tool_map also lists workspace/sandbox capabilities); if a tool is missing, ask the user to enable it in the assistant settings instead of assuming you have it.',
      'Edit an existing file with edit_file (precise replacement, not a full write_file rewrite); use write_file only for new files or full replacements; grep for content, glob for paths; read large files in sections.',
      'Use shell (Linux sandbox) to run commands. For missing dependencies (rg/jq/gcc/openjdk…) check with command -v first; if really absent, ask the user to install them under "Settings → Workspace → Environment presets" — do not work around it or pretend they exist.',
      'Read real content with the tools (files/search); never change code or restate conclusions from memory.',
      'For long tasks, record todos before starting; verify each step right after changing it, not all at the end.',
      'Delegate independent sub-tasks (they can run in parallel); the main thread only decides and verifies; batch/multi-stage work goes to a workflow.',
      'Do not repeat a call with the same fingerprint in one turn; if reminded about a repeat, change the arguments or switch approach.',
    ],
    'general_upstream_sync': [
      'Upstream first: adopt upstream as a whole for capabilities it already implements and delete the fork variant — re-adapting version by version is the most expensive path.',
      'Keep fork-only capabilities in dedicated files; leave only a few **stable hooks** inside upstream files (one line if possible) — those hooks are the checklist to re-apply on the next sync.',
      'Never splice old fork blocks back into a file upstream rewrote: it drags in stale dependencies and causes a compile storm.',
      'After syncing, run the wiring guards (registry consistency, host/server tests, orphan-file detection) plus each feature test file.',
    ],
  };

  static const skillNames = <String>[
    'general_task_intake',
    'general_testing_discipline',
    'general_code_review',
    'general_release_discipline',
    'general_upstream_sync',
    'general_tool_workflow',
  ];

  static String read(String skill) {
    final payload = switch (skill) {
      'general_task_intake' => {
        'name': 'Task Intake and Change Surface',
        'steps': [
          'Restate goal + acceptance criteria in one or two lines.',
          'Map the change surface: files, modules, callers, persisted data, external contracts.',
          'Pick the smallest change that meets the criteria; list what you are deliberately NOT touching.',
          'Self-review before reporting: does the change contradict an existing convention?',
        ],
        'stopConditions': [
          'Goal is ambiguous in a way that changes the implementation -> ask one minimal question.',
          'Required credentials/services are missing -> report the blocker instead of faking a result.',
        ],
        'output': ['Goal', 'Change surface', 'Change', 'Verification', 'Open risks'],
      },
      'general_testing_discipline' => {
        'name': 'Testing and Regression Discipline',
        'steps': [
          'Run only the affected tests first: `flutter test <file> --name "<pattern>"` (adapt per stack).',
          'Fix a bug starting from a failing case that reproduces it.',
          'Assert observable behaviour: public API, rendered output, persisted state, emitted events.',
          'Inject clocks/seeds/fakes for anything time-, random- or network-dependent.',
          'Golden/snapshot tests: review the diff, then update with the tool (e.g. `--update-goldens`) and commit both.',
        ],
        'whenUnsureIfPreExisting': [
          'Reproduce the baseline: stash only the source changes (`git stash push -- lib/`), re-run, compare.',
          'Report exact command, pass/fail counts, and the baseline result.',
        ],
        'output': ['Cases added', 'Command', 'Result', 'Baseline note'],
      },
      'general_code_review' => {
        'name': 'Risk-Ordered Code Review',
        'steps': [
          'Data: migrations, back-compat, partial writes, idempotency, transaction boundaries.',
          'Auth: authorization checks on every new entry point (not just authentication), tenant/owner scoping.',
          'Concurrency: races, shared mutable state, lock ordering, retry safety, cancellation.',
          'Errors: taxonomy (validation/auth/not-found/conflict/server), no empty-success masking failure.',
          'Resources: dispose/cancel subscriptions, close handles, bound caches and queues.',
          'Then: naming, structure, comments, formatting.',
        ],
        'rules': [
          'Every finding: location, risk, concrete alternative.',
          'Separate blocking findings from suggestions; list missing tests for behaviour changes.',
          'Do not rewrite the change while reviewing it - review the diff as submitted.',
        ],
        'output': ['Blocking', 'Suggestions', 'Missing tests', 'Overall verdict'],
      },
      'general_release_discipline' => {
        'name': 'Release and Artifact Discipline',
        'steps': [
          'Declare the toolchain versions and the exact build command next to the source.',
          'Build from a reviewed commit; bump version/build number for every delivered artifact.',
          'Verify by installing and exercising the artifact (or verifying the signature), not by build exit code.',
          'Keep the previous artifact/tag as the rollback point; write factual release notes.',
          'Never hand-edit generated output: fix the generator and regenerate.',
        ],
        'output': ['Version', 'Artifact + checksum', 'Verification performed', 'Rollback point'],
      },
      'general_upstream_sync' => {
        'name': 'Upstream-First Sync Method',
        'steps': [
          'Classify each capability: upstream-has-it (adopt upstream, delete fork variant) vs fork-only (keep in a dedicated file).',
          'Keep a documented list of hook points inside upstream files; replace whole fork blocks with the upstream implementation.',
          'Never splice obsolete fork blocks back into a rewritten upstream file - it pulls in dead dependencies.',
          'After syncing: run wiring guards (registry consistency, host/server tests, orphan/unreferenced-file detection) plus the feature test files.',
          'Commit per topic; record what was adopted vs kept, so the next sync re-applies the same short hook list.',
        ],
        'output': ['Adopted from upstream', 'Fork-only kept', 'Hook list', 'Guard + test results'],
      },
      'general_tool_workflow' => {
        'name': 'Tool Workflow: discover, read, plan, act, verify',
        'discovery': [
          'Tool map (get_solab_tool_map): what this assistant can call right now, grouped by capability domain (general / device / reverse).',
          'Skills (get_solab_skill, get_installed_skills): load methodology on demand - not all of them at once.',
          'Workspace policy (get_workspace_policy): which paths are writable, which actions need user confirmation, preview and result limits.',
        ],
        'loop': [
          'READ: open real content with the file/read tools and search tools before judging anything.',
          'ANALYSE: turn the goal into a change surface (files, modules, callers, data) plus acceptance criteria and open questions.',
          'PLAN: record the steps as todos; for long runs use the task status tools to track stage and budget.',
          'ACT: smallest change; ask for confirmation before irreversible or destructive operations; self-check immediately after each edit.',
          'VERIFY: run the affected checks and report exact commands plus pass/fail counts; collect deliverables (files + hashes + unverified items) and clean intermediates.',
          'DELEGATE: independent sub-tasks go to a subagent (can run in parallel); batch or multi-stage work goes to a workflow. The main thread decides and verifies.',
        ],
        'rules': [
          'On failure, read the error code and the recovery hint, then change the approach - do not replay the same call.',
          'Never repeat a call with the same fingerprint in one turn; if reminded about a repeat, change arguments or switch tools.',
          'If a needed tool is missing, ask the user to enable it in the assistant local-tools settings instead of assuming it exists.',
        ],
        'output': ['What I used', 'Steps taken', 'Verification', 'Deliverables', 'What I did not verify'],
      },
      _ => <String, dynamic>{},
    };
    return jsonEncode(payload);
  }
}
