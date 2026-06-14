---

name: git-worktree
description: Create a git worktree for parallel development inside .worktrees/ with isolated branch, shared project config, and a dedicated conda environment
disable-model-invocation: false
argument-hint: <task_description>
---

# Skill: Create Git Worktree for Parallel Development

## When to Use

When the user wants to work on a separate task/branch in parallel — e.g., running two Codex / Claude Code sessions simultaneously on different features.

This version is designed to work well with tools that operate inside a single workspace folder.

## Procedure

### 1. Check Current Status

```bash
git status          # Warn user if there are uncommitted changes (they won't carry over)
git branch -va      # Show existing branches to avoid naming conflicts
pwd                 # Confirm repo root / current workspace
```

Warn the user if there are uncommitted changes in the current working tree:

* they will NOT automatically carry over into the new worktree
* either commit/stash them first, or accept that the new worktree starts from current HEAD only

### 2. Derive Safe Names

Sanitize the task description into a short slug:

* lowercase
* replace spaces / punctuation with `-`
* keep it concise and filesystem-safe

Use that slug for:

* worktree path
* branch name
* conda env name

Example:

* task description: `response structure 4.1`
* slug: `response-structure-41`

### 3. Create the Worktree Directory

Create worktrees **inside the repo workspace** under `.worktrees/`:

```bash
mkdir -p .worktrees
git worktree add .worktrees/<task-slug> -b feature-<task-slug>
```

Example:

```bash
git worktree add .worktrees/response-structure-41 -b feature-response-structure-41
```

Rules:

* Worktree path must be inside `.worktrees/`
* Use one branch per worktree
* Do NOT reuse a branch already checked out elsewhere

### 4. Verify

```bash
git worktree list
```

Confirm the new worktree appears and is attached to the intended branch.

### 5. Set Up Shared Resources

Inside the new worktree, share config but keep mutable runtime artifacts separate.

#### 5.1 Config & agent files — real, per-worktree (no symlinks)

**Do NOT symlink `conf/` or `.claude/`.** Both are git-tracked, so `git worktree add` already
checks them out as **real, independent files** in the new worktree — each worktree gets its own
copy, which is what we want. Symlinking them back to the main repo is now actively wrong:

* git refuses to write a tracked file through a leading symlink, so any later merge/checkout
  that touches a tracked file (`conf/config.yaml`, `.claude/settings.json`) breaks; and
* because the path already exists from checkout, `ln -s ../../conf .../conf` (or `.../.claude`)
  drops a broken nested `conf/conf` (or `.claude/.claude`) loop link inside the real dir.

Provided per-worktree automatically by checkout (treat as ordinary tracked files; if one
diverges it's just a normal edit on that branch — they rarely change):

* `conf/config.yaml` — model selection only. The secret VALUE is an env var (e.g.
  `COT_OPENROUTER_API_KEY`, named in the file via `api_key_name_in_env`), inherited automatically.
* `.claude/settings.json`, `CLAUDE.md` / `AGENTS.md`.

**Gitignored local files are NOT checked out.** A new worktree starts clean (e.g. fresh
permission prompts, no local-only skills). Copy them in *only if this worktree needs them* —
copy, don't symlink, so the worktree stays independent:

```bash
cp conf/*.local.yaml conf/secrets.yaml .worktrees/<task-slug>/conf/    2>/dev/null || true  # local secret overrides
cp .claude/settings.local.json         .worktrees/<task-slug>/.claude/ 2>/dev/null || true  # local permission allowlist
cp -r .claude/skills                   .worktrees/<task-slug>/.claude/ 2>/dev/null || true  # untracked project-local skills
```

#### 5.2 Copy mutable runtime directories

Copy `data/` and `output/` into the worktree so the session can modify them independently:

```bash
cp -r data .worktrees/<task-slug>/data
cp -r output .worktrees/<task-slug>/output
```

If either directory does not exist, skip it safely.

Rules:

* `data/` and `output/` must be copied, NOT symlinked
* worktree runs must not overwrite the main tree’s artifacts by accident
* `output/` has three zones — apply the right rule to each:
  - **Flat pipeline products** (`phase_*.json`, `*_diagnostic_trace.{json,md}`, `episode_case_*.json`, `cs_*`, `conclusion_*.json`, `audit/`) — compare 1:1 against main during cleanup; preserve worktree-newer copies.
  - **`output/runs/<UTC-ts>_<patient>_<stage>_<rand>/`** — immutable per-run archives. Never modify or diff them; preserve every new directory the worktree produced (they are the audit trail for expensive runs).
  - **Scratch is NOT in `output/`** — agent task reports, exploration notes, debugging writeups belong in `docs/.scratch/` (gitignored, see CLAUDE.md "File Organization"). If the worktree wrote scratch into its own `output/`, treat it as misplaced and either move to `docs/.scratch/` or discard.

### 6. Create Dedicated Conda Environment

**Critical**: If the repo uses editable install (`pip install -e .`) in a shared conda env, multiple worktrees will silently import from whichever worktree last ran the editable install.

That breaks isolation.

Fix by creating a **dedicated conda env per worktree**:

```bash
conda create -n cot-<task-slug> --clone cot
conda activate cot-<task-slug>
cd .worktrees/<task-slug> && pip install -e . && pip install -e /Users/wangyao/PycharmProjects/FoundationOne && cd -
```

Example:

```bash
conda create -n cot-response-structure-41 --clone cot
conda activate cot-response-structure-41
cd .worktrees/response-structure-41 && pip install -e . && pip install -e /Users/wangyao/PycharmProjects/FoundationOne && cd -
```

Rules:

* each worktree must have its own conda env
* env name should match the task slug
* re-run editable install from inside that worktree
* do NOT reuse the main repo env for parallel worktrees

### 7. Hand Off to User

After creating the worktree, tell the user:

> Worktree created at `.worktrees/<task-slug>` on branch `feature-<task-slug>`.
> Conda env `cot-<task-slug>` created (cloned from `cot`).
>
> To start working there, open a **new terminal** and run:
>
> ```bash
> conda activate cot-<task-slug>
> cd .worktrees/<task-slug>
> claude
> ```
>
> When you're done and have merged the branch, come back here and ask me to **clean up the worktree**.

## Key Rules

* **Warn about uncommitted changes** before creating — they won't transfer automatically.
* **One branch per worktree** — git enforces this.
* **Worktree path must stay inside `.worktrees/`** for workspace compatibility.
* Do NOT attempt to start Claude / Codex for the user unless the surrounding tool explicitly supports it.
* Do NOT silently fall back to a sibling directory layout.

---

# Skill: Cleanup Git Worktree After Merging

## When to Use

When the user has finished working in a parallel worktree and wants to clean up the worktree, its branch, and its dedicated conda environment after merging.

## Procedure

### 1. Identify What to Clean

```bash
git worktree list
git branch -va
conda env list
```

Confirm with the user which worktree / branch to remove.

Expected path format:

```bash
.worktrees/<task-slug>
```

Expected branch format:

```bash
feature-<task-slug>
```

Expected env format:

```bash
cot-<task-slug>
```

### 2. Triage Worktree Output

Before removing the worktree, compare its `output/` against the main tree's `output/` so multi-hour runtime artifacts (e.g., CG runs that take hours of LLM time) are not silently deleted:

```bash
diff -rq output/ .worktrees/<task-slug>/output/
```

The output has three categories:

* `Only in .worktrees/<slug>/output: <path>` — artifacts the worktree produced that do not exist in main
* `Files output/<path> and .worktrees/<slug>/output/<path> differ` — files the worktree re-ran on top of a baseline
* `Only in output: <path>` — main produced these after the worktree was created; ignore

Special handling for the three-zone layout (see CLAUDE.md "File Organization"):

* **`output/runs/`** — diff entries here are immutable per-run archives. Always preserve the worktree's new ones into main; never overwrite a main archive with a worktree copy of the same name (timestamp+random suffix should make collisions impossible — investigate if you see one). Skip `runs/` from the `differ` triage by filtering with `grep -v '^.* runs/'`.
* **`output/audit/`** — audit-pipeline artifacts. Treat like flat products: 1:1 compare, prompt before overwriting.
* If the worktree wrote scratch into its `output/` (codex/claude task reports etc.) — that violates the new rule. Don't preserve into main's `output/`; either move to `docs/.scratch/` or discard.

Do NOT dump raw `diff -rq` output to the user — for a long pipeline run it can be hundreds of lines. Instead, **summarize** it in a few human-readable lines, e.g.:

> Worktree produced 47 new files (~124 MB), mostly under `output/cg/run_2026_05_04/` and `output/logs/`.
> Worktree re-ran on top of 3 baseline files: `output/phase_c_10002428.json`, 2 files in `output/cs/`.
> Main produced 2 files after the worktree was created (will be ignored).

Grouping rules for the summary:

* collapse runs of files under the same directory into `N files in <dir>/`
* list explicit paths only when there are ≤3 in a group
* include byte counts via `du -sh` on the new-file set so the user knows whether they're saving 5 MB or 5 GB
* list `differ` files individually — there are usually few, and each is a real decision

Then ask the user, in plain language, what to do per group or per file:

* copy new files into main's `output/`
* overwrite main's copy with the worktree's version
* skip (let `git worktree remove` delete it)

Hard rules:

* nothing is preserved by default — always prompt
* preserved files go back into main's `output/`, never into a sibling archive — archives under `.worktree-archive/` or similar become unfindable after weeks
* if the user says "skip everything" or `output/` does not exist in the worktree, fall straight through to step 3
* edge case: if main also re-ran a file while the worktree was alive, the `differ` line cannot tell which side is newer — surface this explicitly and let the user decide

### 3. Remove the Worktree

```bash
git worktree remove .worktrees/<task-slug>
```

If it fails because of uncommitted changes:

* warn the user
* ask whether to force with `--force`

### 4. Delete the Local Branch

```bash
git branch -d feature-<task-slug>
```

If safe delete fails because the branch is not fully merged:

* explain why
* ask user whether to force:

```bash
git branch -D feature-<task-slug>
```

### 5. Delete Remote Branch

Always attempt to delete the remote branch during cleanup:

```bash
git push origin --delete feature-<task-slug>
```

If the branch was never pushed, this may fail harmlessly.

### 6. Remove Dedicated Conda Environment

If a dedicated conda env was created for the worktree, remove it:

```bash
conda deactivate
conda env remove -n cot-<task-slug>
```

Make sure the shell is not currently using that environment before removal.

### 7. Verify Cleanup

```bash
git worktree list
git branch -va
conda env list
```

Confirm:

* worktree is gone
* branch is gone (local, and remote if applicable)
* conda env is gone

## Key Rules

* **Always confirm** with the user before force-deleting anything.
* **Triage `output/` before removal** — diff against main, summarize in human-readable form, and prompt; never preserve by default, never route to a sibling archive directory. Runtime artifacts (e.g., CG runs) take hours of LLM time to regenerate.
* **Use safe delete first** (`git branch -d`), then force only with approval.
* **Always attempt remote branch deletion** during cleanup.
* **Remove the dedicated conda env** to avoid env sprawl.
* Do NOT remove unrelated worktrees or envs.
