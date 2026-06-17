---
name: implement-from-doc
description: Implement from doc (handoff mode) — unattended phased implementation of a design or bug doc using a dedicated worktree, a configured per-phase executor (codex-in-docker or host codex) doing TDD under Claude-authored unit tests, multi-level integration tests on the host, and a dual-review deviation report at the end. Project-specific mechanisms (source layout, env, test/smoke commands, executor transport) are resolved from a per-project adapter file, not hardcoded.
argument-hint: <path_to_design_or_bug_doc>
---

# Implement-from-Doc Skill (Handoff Mode)

You are running an **unattended phased implementation session** driven by a design or bug document.

User is OFFLINE.
You must NOT wait for approval.
After the plan is settled (Phase 2), proceed in full-auto mode through to the final report.

This skill is **project-agnostic**. It is symlinked into many repos, so it must not hardcode any one project's source layout, env mechanism, test/smoke commands, or executor transport. Those are resolved at Phase 0 from a **per-project adapter file** (see below). The orchestration skeleton — phased TDD, executor handoff, multi-level tests, dual-review report — is the only thing that lives here.

---

## Input

The document path is: `$ARGUMENTS`

If `$ARGUMENTS` is a file path, read it first and treat it as the source of truth for scope and acceptance criteria. If `$ARGUMENTS` is empty or not a readable file, stop and report — this skill requires a doc.

This skill handles two doc shapes:

* **Design doc** — describes new behavior or refactor; usually decomposes into multiple phases.
* **Bug doc** — describes a defect; may or may not include a solution. Single-phase outcomes are valid.

---

## The Project Adapter (REQUIRED)

Everything project-specific is read from one file at the **project root**:

```
.claude/skills/implement-from-doc.project.md
```

It is committed per-project (the skill dir itself is a shared symlink, so the adapter cannot live inside it). It declares these fields:

| Field | Meaning | Example (MIMIC) | Example (CoT) |
|---|---|---|---|
| `src_roots` | source dir(s); used to map a changed path → affected module for L3 | `src/mimic_agent` | `src/cot` |
| `executor` | per-phase implementer transport (Phase 3b) | `docker-agent` | `docker-agent` |
| `run_env` | how Claude runs host-side tests (3c/3d/4) | `editable-install` | `conda-per-worktree` |
| `test_cmd` | base test command | `python -m pytest` | `pytest` |
| `worktree_env` | what the `git-worktree` skill provisions | `none` | `conda-clone` (`cot-<slug>`) |
| `smoke` | L3 map: changed-path prefix → smoke command (or `none`) | per-module pytest | `make run-<module>` map |
| `tooling_doc` | project's agent/worktree tooling doc | `docs/tooling/git-worktree-workflow.md` | `docs/tooling/run-agents-in-docker.md` |
| `memory_refs` | memory slugs backing the invariants (Phase 5 / Forbidden) | project memory slugs | CoT memory slugs |
| `executor_config` | executor-specific launch details (see Phase 3b) | compose `agent` service + paths | compose `codex` service + paths |

**If the adapter file is missing or unparseable: STOP.** Do not guess the project's conventions and do not silently fall back to another project's values. Write a stub report at the project root naming the missing file and the template fields above, and exit. (You MAY sniff the repo — Makefile? `pip install -e`? compose services? — and put the *suggested* values in the stub, but the user must confirm them into the adapter; auto-detection is a suggestion, never a silent default. This matches the project "fail loud, no silent fallback" rule.)

Resolve every adapter field once at Phase 0 and refer to them by name (`${test_cmd}`, `${executor}`, …) for the rest of the run. Wherever this doc shows a concrete command, it is an **illustration** of an adapter value, not a hardcoded requirement.

---

## Workflow Map

```
Phase 0: Resolve adapter + pre-flight checks (host)
Phase 1: Create worktree (defer to git-worktree skill)
Phase 2: Doc analysis → phase manifest
   ├─ Design doc → extract phases from doc
   └─ Bug doc → if no solution, draft design + Codex review (≤3 rounds), then phase
Phase 3: For EACH phase, TDD loop
   ├─ 3a Claude writes failing unit tests (NEVER implementation)
   ├─ 3b ${executor} (handoff mode) implements until L0 green
   │     iteration cap = 3 codex rounds; on bust → Claude implements + alarm user
   ├─ 3c Claude runs L1 mocks/cassettes integration tests
   └─ 3d Claude runs L2 small-fixture live-LLM if phase touches LLM-calling code
Phase 4: After all phases — L3 module smoke (host), via ${smoke}
Phase 5: Dual-review deviation report
   ├─ Claude analyzes diff + logs vs original doc
   ├─ Codex (fresh, via codex:codex-rescue --fresh) analyzes independently
   └─ Combine → submit final report
```

Stop conditions, forbidden actions, and the report contract are at the end.

---

## Phase 0: Resolve Adapter + Pre-flight Checks (CRITICAL)

1. **Read the adapter** at `.claude/skills/implement-from-doc.project.md`. If missing/unparseable → STOP per the rule above.
2. **Probe only the mechanisms this run needs**, and **fail loud** if a declared mechanism is absent:
   * `executor: docker-agent` → read the **`agent-docker`** skill, confirm the project's agent compose service exists and the pinned base image is present (`agent-docker/scripts/check-project-base.sh <repo-root>`), then **launch a pilot run** of that image to prove you can start codex inside it. If the agent service isn't wired or the base image is stale → STOP and report what to fix (the user opted into docker; do not silently downgrade to host).
   * `executor: host-codex-rescue` → confirm the codex runtime is alive (`codex:setup`), and that `codex:codex-rescue` responds. If not → STOP and report.
   * `run_env: conda-per-worktree` → confirm `conda` is available. `run_env: editable-install` → confirm `${test_cmd}` runs (`${test_cmd} --co -q` collects).
3. Record the resolved values in the run scratch so later phases don't re-derive them.

---

## Phase 1: Create Worktree

If no worktree is assigned, then proceed this step, otherwise, skip it.

Defer to the **`git-worktree`** skill. Pass a slug derived from the doc filename.

The skill creates `.worktrees/<slug>/`, a feature branch, and shared config links. Whether it also clones a dedicated env depends on the adapter's `worktree_env`:

* `worktree_env: conda-clone` → a cloned conda env (e.g. `cot-<slug>`); host-side tests run inside it.
* `worktree_env: none` → no per-worktree env; host-side tests use the project's editable install with `${test_cmd}`.

Do NOT bypass and roll your own worktree. Do NOT modify `.worktrees/` outside the skill.

After creation, all subsequent file edits, tests, and runs happen **inside** `.worktrees/<slug>/`.

---

## Phase 2: Doc Analysis → Phase Manifest

### 2.1 Read the doc and classify

Read the doc fully. Classify as **design** or **bug**. Extract:

* objective (what behavior should exist after this is done)
* affected modules (paths under one of `${src_roots}`) — used later for L3 smoke selection
* acceptance criteria explicit in the doc
* any phase decomposition the doc itself proposes

### 2.2 Bug-doc branch — check for a solution

If the doc is a bug report:

* If it **already proposes a fix or solution path**, skip to 2.3 with phase count likely = 1.
* If it does **not** propose a solution, you must draft one before phase work.

  Solution-design loop (≤3 rounds):

  1. Claude drafts a short solution proposal (root cause, proposed fix, files to touch, risks).
  2. Submit to Codex for review via `codex:codex-rescue` with `--fresh` and `--effort high`. Pass the bug doc + Claude's proposal. Ask for: agreement, disagreements, missed edge cases, alternative fixes.
  3. Incorporate review. If consensus → proceed. If not → iterate.
  4. After 3 rounds without consensus → record the disagreement in the phase manifest and pick Claude's version. Flag this clearly in the final report.

### 2.3 Phase decomposition

Decide phase count. Phase count of **1 is valid** for small bugs.

A phase must be:

* independently testable (its own L0 unit tests can pass without future phases)
* a coherent unit of work for one Codex handoff
* small enough that 3 Codex iterations is a realistic budget

For each phase record:

* phase name
* scope (what's in / what's out)
* affected files (best estimate — Codex may touch slightly different ones)
* acceptance criteria
* whether L2 live-LLM tests apply (yes if the phase touches code that calls the project's LLM transport — Bedrock/LiteLLM/Anthropic/Tencent/etc.)

Write the manifest to `.worktrees/<slug>/docs/phase-manifest.md`. Commit it on the feature branch.

---

## Phase 3: Per-Phase TDD Loop

For each phase **in order**, run the following four steps. Do not start phase N+1 until phase N has L0 + L1 (and L2 if applicable) all green.

### 3a. Claude writes failing unit tests (no implementation)

You are the **Test Engineer**. Read the doc and the phase manifest. Write L0 unit tests that encode the phase's acceptance criteria.

Rules:

* Behavior-oriented test names tied to specific lines of the doc.
* Follow the project's existing test conventions (see existing tests under `tests/`).
* Cover success path, key edge cases, and failure paths the doc implies.
* No mocking that would let a wrong implementation pass.
* You are FORBIDDEN from writing or modifying any non-test code in this step.

Commit the failing tests on the feature branch.

### 3b. ${executor} implements until L0 green (handoff mode)

You are now the **orchestrator**, not the developer. Hand off to the configured executor.

The contract is the same regardless of transport:

* the prompt carries the doc path, the phase manifest entry for phase N, and the **exact `${test_cmd}` invocation** that must go green (the L0 gate from 3a)
* **the executor MUST NOT modify any test files**; if a test seems wrong, it records the concern and stops — it does not edit the test
* the executor commits each green attempt on the feature branch
* compose the prompt using the **`codex:gpt-5-4-prompting`** patterns: `<task>`, `<verification_loop>` (with the test command), `<completeness_contract>`, `<missing_context_gating>`, `<action_safety>` (no unrelated refactors)

**Transport A — `docker-agent`** (codex-in-docker; see the `agent-docker` skill and the adapter's `executor_config` for the service name + container workspace path). Launch detached from the **main tree**:

```bash
CODEX_PROMPT="$(cat .worktrees/<slug>/docs/codex-phase-<N>-prompt.md)" \
docker compose run -T --interactive=false -d \
  --name codex-phase-<N> -e CODEX_PROMPT \
  ${executor_config.service} \
  codex exec --ephemeral -s danger-full-access \
    -C ${executor_config.container_workspace}/.worktrees/<slug> \
    -o ${executor_config.container_workspace}/.worktrees/<slug>/docs/codex-phase-<N>-report.md
```

Do NOT pass `--dangerously-bypass-approvals-and-sandbox`; the mounted `~/.codex` trust config is the approval boundary (`-s danger-full-access` only widens the spawned-shell sandbox). If `run_env: editable-install`, the prompt's first step MUST be `pip install -e ".[all]"` (or the project's editable spec) **from the worktree root**, so imports resolve to the worktree's `src`, not the main tree the container's env was first installed from.

**Transport B — `host-codex-rescue`**. Hand the same prompt to `codex:codex-rescue --fresh --effort high`, instructing it to work inside `.worktrees/<slug>` and make `${test_cmd} <L0 selector>` green under the same no-edit-tests / commit-each-attempt contract.

#### Iteration budget — 3 rounds

Round = one executor invocation that ends in either green tests or a failed handoff.

After the executor hands back, Claude:

1. Pulls the executor's commits in the worktree.
2. Re-runs the L0 `${test_cmd}` on the host (in the worktree's env per `run_env`: `conda activate <worktree-env>` if `conda-per-worktree`, else the editable install directly).
3. If green → proceed to 3c.
4. If still red → re-launch the executor with a follow-up prompt that includes the failure output.

After **3 failed rounds**, stop delegating. Claude implements the phase manually + raise an alarm:

* Write a clear note in the final report: "Phase <N>: executor unable to make tests pass after 3 rounds; Claude completed implementation manually."
* Surface this in the final report's executive summary so the user knows to investigate.

### 3c. L1 integration tests (Claude, on host, in worktree env)

L1 = mocks / cassettes / fixtures. Should run in seconds.

Look for cassette adapters and existing integration test files in `tests/`. If the phase changed code paths exercised by an existing L1 test, run that test. If no L1 test covers the changed path, **author one** — this prevents discovering a bug only after a full end-to-end run.

Run from the worktree using the resolved env:

```bash
cd .worktrees/<slug>
# conda-per-worktree:  conda run -n <worktree-env> --no-capture-output ${test_cmd} tests/test_<affected>.py -v
# editable-install:    ${test_cmd} tests/test_<affected>.py -v
```

If L1 fails → record output → loop back to step 3b within the remaining iteration budget. If the budget is exhausted, fall through to manual implementation.

### 3d. L2 live-LLM small-fixture (only if phase touches LLM-calling code)

Skip if the phase changed only schema, pure-function, or non-LLM code.

L2 = real LLM call on **one** tiny fixture. Should run in 1-3 minutes. Use the project's L2 marker/target (check `${test_cmd}` markers or the adapter's `smoke` for a tiny variant); do not invent commands.

```bash
cd .worktrees/<slug>
# e.g.  ${test_cmd} tests/test_<module>.py -m llm -v   (env-wrapped per run_env)
```

If L2 fails → same iteration loop as 3c.

After 3a-3d are all green, commit a phase boundary marker on the feature branch (e.g. `phase <N> complete`) and continue to phase N+1.

---

## Phase 4: Module Smoke Test (L3)

Run **once** after all phases pass.

### 4.1 Determine the affected module

Diff the branch against `main`; match each changed path against the adapter's `smoke` map (keyed by path prefix under `${src_roots}`). For a multi-module change, run the smoke for each touched module **separately** — never substitute the full end-to-end pipeline for per-module smokes.

If a changed path has **no** mapped smoke command (`smoke: none` for that prefix, or no entry), **skip L3 for it and log the gap** in the report. Do NOT invent a smoke command.

### 4.2 Run the smoke

In the worktree, with the resolved env, run the mapped `${smoke[path]}` command. Capture stdout + stderr to `.worktrees/<slug>/docs/smoke-<module>.log`. Do not interpret yet — that's Phase 5.

If the smoke crashes outright (Python error, import failure), loop back: identify which phase regressed, treat as a 3c-equivalent failure, fix in a new phase if needed.

If the smoke runs to completion but produces suspicious output, **do not loop yet** — that's exactly what Phase 5 evaluates.

---

## Phase 5: Dual-Review Deviation Report (CRITICAL)

When the procedure asks for Codex to cross-check, Claude must also analyze in parallel; both verdicts feed the final report. (See the adapter's `memory_refs` for the project's dual-review rationale.)

### 5.1 Claude's analysis

Inputs (read fresh — don't rely on conversation memory):

* the original doc at `$ARGUMENTS`
* the full diff: `git diff main...feature-<slug>`
* the phase manifest at `.worktrees/<slug>/docs/phase-manifest.md`
* the smoke log(s) at `.worktrees/<slug>/docs/smoke-<module>.log`

Produce: implemented-vs-spec table per phase, list of deviations (intentional + unintentional), unresolved gaps.

### 5.2 Codex's independent analysis

Use **`codex:codex-rescue`** with `--fresh` (NOT `--resume-last`) so the review Codex has no memory of the implementation Codex's runs. The review Codex must be context-clean.

Pass it: the original doc path, the diff (or instructions to read it via `git diff`), the smoke log, and the explicit ask: "Compare the diff to the doc. List what was implemented, what deviates, what is missing. Do NOT propose fixes — just identify gaps."

Use the `codex:gpt-5-4-prompting` skill to write the prompt: `<task>`, `<grounding_rules>` (claims must cite specific lines or commits), `<structured_output_contract>` (matched-vs-deviation table).

### 5.3 Combine and submit

Merge Claude's verdict and Codex's verdict into one report at:

```
.worktrees/<slug>/docs/build-report-<doc-slug>.md
```

Report sections (in order):

1. **Executive summary** — green / yellow / red, one paragraph.
2. **Worktree info** — path, branch name, env (name if `conda-per-worktree`, else "editable install"), commit range.
3. **Phase manifest summary** — phase count, ordering, executor iteration counts, any phases where Claude took over after the 3-round bust.
4. **Test results** — L0 / L1 / L2 / L3 status per phase + final smoke (note any skipped L3 with no mapped smoke).
5. **Implemented vs spec** — Claude's table.
6. **Independent review** — Codex's table.
7. **Agreed deviations** — both reviewers flagged.
8. **Disagreements** — items where Claude and Codex differ; record both verdicts so the user can adjudicate.
9. **Unresolved questions** — what neither review could answer from the artifacts.
10. **Next step** — what the user should review FIRST.

Do NOT merge to main. Do NOT clean up the worktree, branch, or env. Submit the report path back to the user and stop.

---

## Forbidden Actions

* DO NOT modify `main`.
* DO NOT merge the feature branch.
* DO NOT delete the worktree, branch, or env at the end (`.worktrees/` is not git-managed and is the user's to inspect; see the adapter's `memory_refs`).
* DO NOT substitute the full end-to-end pipeline for the per-module smoke — only the affected module(s).
* DO NOT let the executor modify test files during phase implementation. Tests are Claude's domain.
* DO NOT let the review Codex resume the implementation Codex's session. `--fresh` is mandatory.
* DO NOT pass `--dangerously-bypass-approvals-and-sandbox` to codex in any form. Use `-s danger-full-access` only.
* DO NOT hardcode another project's paths/commands when the adapter is missing — STOP instead.
* (`docker-agent`, conda) DO NOT use `bash -lc` for conda-dependent commands inside the codex container — login shells reset `PATH` and drop the env. Use `bash -c` or the env's python directly.

---

## Stop Conditions

Stop when ANY is true:

* All phases green + L3 smoke completed + report submitted (success path).
* A phase exceeded the 3-round executor budget AND Claude implemented manually AND tests are green — continue, but flag in the report.
* The project adapter is missing/unparseable — abort before work; leave a stub report naming the missing file + fields.
* Phase 0 capability probe failed (declared executor/env not actually available) — abort, report what to fix.
* Doc cannot be parsed into at least one phase — abort and leave a stub report with the question.
* Solution-design loop for a bug doc cannot reach consensus in 3 rounds — record disagreement, proceed with Claude's version, flag in report.
* Smoke test reveals a regression that no L0/L1/L2 test caught and the implementing executor budget is exhausted — stop, write the report, surface the gap.

---

## Success Criterion

The user, returning offline, should be able to determine in **under 10 minutes**:

* what was implemented (which phases, which files)
* what was tested at each level (L0/L1/L2/L3)
* what deviates from the doc (per Claude AND per Codex)
* where Claude and Codex disagree
* what is the FIRST thing to review

If any of these are missing or unclear, the report is too high-entropy.

---

## See Also

* `<project>/.claude/skills/implement-from-doc.project.md` — the per-project adapter this skill resolves at Phase 0 (REQUIRED)
* `agent-docker` skill — base image + per-project handoff wiring (the `docker-agent` executor)
* `git-worktree` skill — worktree (and optional cloned env) creation (Phase 1)
* `tdd` skill — single-phase TDD loop reference (this skill orchestrates many of these)
* `async_explore` skill — different shape (divergent N-method comparison); use when the goal is exploring alternatives, not implementing a spec
* the adapter's `tooling_doc` — the project's own agent/worktree tooling doc
* `codex:codex-rescue`, `codex:gpt-5-4-prompting`, `codex:codex-cli-runtime` — codex plugin entrypoints
