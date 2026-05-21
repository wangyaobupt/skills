---
name: implement-from-doc
description: Implement from doc (handoff mode) — unattended phased implementation of a design or bug doc using a dedicated worktree, codex-in-docker in handoff mode for TDD per phase under Claude-authored unit tests, multi-level integration tests on the host, and a dual-review deviation report at the end
argument-hint: <path_to_design_or_bug_doc>
---

# Implement-from-Doc Skill (Handoff Mode)

You are running an **unattended phased implementation session** driven by a design or bug document.

User is OFFLINE.
You must NOT wait for approval.
After the plan is settled (Phase 2), proceed in full-auto mode through to the final report.

---

## Input

The document path is: `$ARGUMENTS`

If `$ARGUMENTS` is a file path, read it first and treat it as the source of truth for scope and acceptance criteria. If `$ARGUMENTS` is empty or not a readable file, stop and report — this skill requires a doc.

This skill handles two doc shapes:

* **Design doc** — describes new behavior or refactor; usually decomposes into multiple phases.
* **Bug doc** — describes a defect; may or may not include a solution. Single-phase outcomes are valid.

---

## Workflow Map

```
Phase 0: Pre-flight checks (host)
Phase 1: Create worktree (defer to git-worktree skill)
Phase 2: Doc analysis → phase manifest
   ├─ Design doc → extract phases from doc
   └─ Bug doc → if no solution, draft design + Codex review (≤3 rounds), then phase
Phase 3: For EACH phase, TDD loop
   ├─ 3a Claude writes failing unit tests (NEVER implementation)
   ├─ 3b Codex-in-docker (handoff mode) implements until L0 green
   │     iteration cap = 3 codex rounds; on bust → Claude implements + alarm user
   ├─ 3c Claude runs L1 mocks/cassettes integration tests
   └─ 3d Claude runs L2 small-fixture live-LLM if phase touches LLM-calling code
Phase 4: After all phases — L3 module smoke (host)
Phase 5: Dual-review deviation report
   ├─ Claude analyzes diff + logs vs original doc
   ├─ Codex (fresh, via codex:codex-rescue --fresh) analyzes independently
   └─ Combine → submit final report
```

Stop conditions, forbidden actions, and the report contract are at the end.

---

## Phase 0: Pre-flight Checks (CRITICAL)

Codex-in-docker is fragile. Run these checks before launching any container. Abort with a clear message if any fail — do **not** start phase work on a host that will corrupt the build.

```bash
# Disk: <2GB free corrupts Docker overlay2 when codex re-runs pip install -e .[all]
diskutil info / | grep -i "free space"      # require ≥ 2 GB

# Docker daemon up
docker info >/dev/null

# Codex image responds
docker compose run --rm codex codex --version

# Stale broker socket from a prior suspended laptop session
ls ~/.codex/companion 2>/dev/null            # if broker.json exists with dead PID, clean it
```

If broker state is stale, remove `broker.json` and the socket dir before continuing. Do NOT skip pre-flight. Memory entries on these failure modes:

* `feedback_codex_docker_disk_full_recovery.md`
* `feedback_codex_broker_dies_on_suspend.md`
* `feedback_codex_docker_no_bypass.md` (no `--dangerously-bypass-approvals-and-sandbox`)
* `feedback_codex_docker_conda_path.md` (`bash -lc` loses conda; use `bash -c` or absolute `/opt/conda/envs/cot-<slug>/bin/python`)

---

## Phase 1: Create Worktree

Defer to the **`git-worktree`** skill. Pass a slug derived from the doc filename.

The skill creates:

* `.worktrees/<slug>/`
* a feature branch
* a cloned conda env named `cot-<slug>`
* shared config links

Do NOT bypass and roll your own worktree. Do NOT modify `.worktrees/` outside the skill.

After creation, all subsequent file edits, tests, and runs happen **inside** `.worktrees/<slug>/`.

---

## Phase 2: Doc Analysis → Phase Manifest

### 2.1 Read the doc and classify

Read the doc fully. Classify as **design** or **bug**. Extract:

* objective (what behavior should exist after this is done)
* affected modules (paths under `src/cot/...`) — used later for L3 smoke selection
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
* whether L2 live-LLM tests apply (yes if the phase touches code that calls Bedrock/LiteLLM/Anthropic SDK)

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

### 3b. Codex implements until L0 green (handoff mode)

You are now the **orchestrator**, not the developer. Hand off to Codex-in-docker.

**Handoff mode** = detached `codex exec` inside Docker with `-s danger-full-access` (full network so live-LLM unit tests, pip, and conda operations all work). The mounted `~/.codex` trust config provides approval; do NOT add `--dangerously-bypass-approvals-and-sandbox`.

Launch pattern (from the **main tree**, not the worktree — see `docs/tooling/run-agents-in-docker.md`):

```bash
CODEX_PROMPT="$(cat docs/.scratch/codex-phase-<N>-prompt.md)" \
docker compose run -T --interactive=false -d \
  --name codex-phase-<N> \
  -e CODEX_PROMPT \
  codex \
  codex exec --ephemeral \
    -s danger-full-access \
    -C /workspace/CoT/.worktrees/<slug> \
    -o /workspace/CoT/docs/.scratch/codex-phase-<N>-report.md
```

The prompt file `docs/.scratch/codex-phase-<N>-prompt.md` must contain:

* the doc path (relative to repo root)
* the phase manifest entry for phase N
* the exact `pytest` command(s) Codex must make green (the L0 gate from step 3a)
* the rule: **Codex MUST NOT modify any test files**; if a test seems wrong, Codex records the concern and stops, does not edit the test
* the rule: Codex commits each green attempt on the feature branch

Compose the prompt using the **`codex:gpt-5-4-prompting`** patterns: `<task>`, `<verification_loop>` (with the pytest command), `<completeness_contract>`, `<missing_context_gating>`, `<action_safety>` (no unrelated refactors).

#### Iteration budget — 3 rounds

Round = one container invocation that ends in either green tests or a failed handoff.

After Codex hands back, Claude:

1. Pulls Codex's commits in the worktree.
2. Re-runs the L0 pytest command on the host (in the worktree's conda env: `conda activate cot-<slug>`).
3. If green → proceed to 3c.
4. If still red → re-launch Codex with a follow-up prompt that includes the failure output.

After **3 failed rounds**, stop delegating. Claude implements the phase manually + raise an alarm:

* Write a clear note in the final report: "Phase <N>: Codex unable to make tests pass after 3 rounds; Claude completed implementation manually."
* Surface this in the final report's executive summary so the user knows to investigate.

### 3c. L1 integration tests (Claude, on host, in worktree env)

L1 = mocks / cassettes / fixtures. Should run in seconds.

Look for cassette adapters and existing integration test files in `tests/`. If the phase changed code paths exercised by an existing L1 test, run that test. If no L1 test covers the changed path, **author one** — this is exactly the situation step 5 of the user's procedure exists to prevent ("instead of running full end2end test for hours only to find a bug").

Run from the worktree:

```bash
cd .worktrees/<slug>
conda run -n cot-<slug> --no-capture-output pytest tests/test_<affected>.py -v
```

If L1 fails → record output → loop back to step 3b within the remaining iteration budget. If the budget is exhausted, fall through to manual implementation.

### 3d. L2 live-LLM small-fixture (only if phase touches LLM-calling code)

Skip if the phase changed only schema, pure-function, or non-LLM code.

L2 = real LLM call on **one** patient or one tiny fixture. Should run in 1-3 minutes. Examples: run anchor detection on one stay, run CG diagnosis on one patient, run Phase B on one parquet file.

```bash
cd .worktrees/<slug>
conda run -n cot-<slug> --no-capture-output pytest tests/test_<module>.py -m llm -v
```

Or a targeted `make` target if the project provides one. Check `make help` first; do not invent commands.

If L2 fails → same iteration loop as 3c.

After 3a-3d are all green, commit a phase boundary marker on the feature branch (e.g. `phase <N> complete`) and continue to phase N+1.

---

## Phase 4: Module Smoke Test (L3)

Run **once** after all phases pass.

### 4.1 Determine the affected module

Inferred from changed file paths in this branch (vs `main`). Map:

* `src/cot/cg/...` → `make run-cg`
* `src/cot/cs/...` → `make run-cs`
* `src/cot/episode/...` → `make run-episode-builder`
* `src/cot/ioc/...` (Phase B) → `make run-phase-b`
* `src/cot/ioc/conclusion_extractor.py` → `make run-conclusion-extractor`
* multi-module change → run smoke for each touched module **separately**, NOT the full `make run-icu` pipeline

The user's rule: smoke = run the affected module, NOT a full Phase A → end run.

### 4.2 Run the smoke

In the worktree, with the dedicated env:

```bash
cd .worktrees/<slug>
make run-<module> CONDA_ENV=cot-<slug> INPUT=<smallest reasonable real input>
```

Capture stdout + stderr to `.worktrees/<slug>/docs/smoke-<module>.log`. Do not interpret yet — that's Phase 5.

If the smoke crashes outright (Python error, import failure), loop back: identify which phase regressed, treat as a 3c-equivalent failure, fix in a new phase if needed.

If the smoke runs to completion but produces suspicious output, **do not loop yet** — that's exactly what Phase 5 evaluates.

---

## Phase 5: Dual-Review Deviation Report (CRITICAL)

This step matches `feedback_dual_independent_review.md`: when the procedure asks for Codex to cross-check, Claude must also analyze in parallel; both verdicts feed the final report.

### 5.1 Claude's analysis

Inputs (read fresh — don't rely on conversation memory):

* the original doc at `$ARGUMENTS`
* the full diff: `git diff main...feature-<slug>`
* the phase manifest at `.worktrees/<slug>/docs/phase-manifest.md`
* the smoke log at `.worktrees/<slug>/docs/smoke-<module>.log`

Produce: implemented-vs-spec table per phase, list of deviations (intentional + unintentional), unresolved gaps.

### 5.2 Codex's independent analysis

Use **`codex:codex-rescue`** with `--fresh` (NOT `--resume-last`) so the review Codex has no memory of the implementation Codex's runs. The review Codex must be context-clean.

Pass it:

* the original doc path
* the diff (or instructions to read it via `git diff`)
* the smoke log
* explicit ask: "Compare the diff to the doc. List what was implemented, what deviates, what is missing. Do NOT propose fixes — just identify gaps."

Use the `codex:gpt-5-4-prompting` skill to write the prompt: `<task>`, `<grounding_rules>` (claims must cite specific lines or commits), `<structured_output_contract>` (matched-vs-deviation table).

### 5.3 Combine and submit

Merge Claude's verdict and Codex's verdict into one report at:

```
.worktrees/<slug>/docs/build-report-<doc-slug>.md
```

Report sections (in order):

1. **Executive summary** — green / yellow / red, one paragraph.
2. **Worktree info** — path, branch name, conda env name, commit range.
3. **Phase manifest summary** — phase count, ordering, codex iteration counts, any phases where Claude took over after the 3-round bust.
4. **Test results** — L0 / L1 / L2 / L3 status per phase + final smoke.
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
* DO NOT delete the worktree, branch, or conda env at the end. Memory: `feedback_output_dir_not_git_managed.md` and CLAUDE.md `.worktrees/` rule.
* DO NOT run the full end-to-end pipeline (`make run-icu` etc.) as a smoke test — only the affected module.
* DO NOT let Codex modify test files during phase implementation. Tests are Claude's domain.
* DO NOT let the review Codex resume the implementation Codex's session. `--fresh` is mandatory.
* DO NOT pass `--dangerously-bypass-approvals-and-sandbox` to codex in any form. Use `-s danger-full-access` only.
* DO NOT use `bash -lc` for conda-dependent commands inside the codex container. Use `bash -c` or `/opt/conda/envs/cot-<slug>/bin/python` directly.

---

## Stop Conditions

Stop when ANY is true:

* All phases green + L3 smoke completed + report submitted (success path).
* A phase exceeded the 3-round Codex budget AND Claude implemented manually AND tests are green — continue, but flag in the report.
* Pre-flight (Phase 0) failed — abort before starting work. Report what failed and what the user must fix.
* Doc cannot be parsed into at least one phase — abort and ask the user (not from inside the run; leave a stub report with the question).
* Solution-design loop for a bug doc cannot reach consensus in 3 rounds — record disagreement, proceed with Claude's version, flag in report.
* Smoke test reveals a regression that no L0/L1/L2 test caught and the implementing Codex budget is exhausted — stop, write the report, surface the gap.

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

* `git-worktree` skill — worktree + cloned env creation (Phase 1)
* `tdd` skill — single-phase TDD loop reference (this skill orchestrates many of these)
* `async_explore` skill — different shape (divergent N-method comparison); use when the goal is exploring alternatives, not implementing a spec
* `docs/tooling/run-agents-in-docker.md` — full handoff-mode docker recipe
* `codex:codex-rescue`, `codex:gpt-5-4-prompting`, `codex:codex-cli-runtime` — codex plugin entrypoints
