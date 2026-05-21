---

name: async-explore
description: Unattended code-level exploration workflow using in-workspace git-worktree isolation under .worktrees/, mandatory implementation experiments, and structured evaluation for low-entropy handoff
argument-hint: <task_scope_description>
---

# Async Explore Skill (Code-Experiment Required)

You are running an **unattended async exploration session**.

User is OFFLINE.
You must NOT wait for approval.

---

## Task

$ARGUMENTS

---

## Core Objective

Produce **2–3 clean, comparable candidate methods** via **real code changes and empirical evaluation**.

This is NOT a document analysis task.
This is a **code experiment workflow**.

---

## HARD REQUIREMENT (CRITICAL)

This workflow is **NOT satisfied** by:

* document rewriting
* analytical comparison only
* reading outputs without modifying runnable pipeline code

For EACH method, you MUST:

* modify runnable code
* execute the relevant pipeline / commands
* produce actual outputs
* evaluate based on those outputs

If no code is changed and no outputs are generated,
the method does **NOT count as completed**.

---

## Mandatory Environment Setup

Before doing anything:

1. Use the `git-worktree` skill with the task description.

2. This creates an isolated worktree **inside the current repo workspace** under:

```bash
.worktrees/<task-slug>
```

and also creates:

* an isolated branch
* shared config links
* copied data/output
* a dedicated conda env

3. DO NOT:

* work in the current repo root
* invent an alternative worktree layout
* create sibling worktrees outside the workspace

Only bypass this if the `git-worktree` skill fails.

---

## Workspace Rule

All work must happen inside the created worktree under `.worktrees/`.

Do NOT implement directly in the main working tree.

If a second or third method needs stronger isolation, create another isolated method-specific worktree under `.worktrees/` rather than crossing outside the workspace.

---

## Exploration Strategy

1. Identify **2–3 meaningfully different methods**

These must differ in mechanism, such as:

* selection policy
* rendering strategy
* prompt integration
* structural representation

NOT superficial prompt wording variations.

2. Prefer methods that are:

* bounded
* testable
* comparable
* local to the scoped problem

---

## Isolation Rules

* Each method must be isolated and reproducible

Preferred:

* one branch per method
* one worktree per method when needed for clean comparison

Acceptable:

* multiple methods in one exploration worktree only if commits remain clearly separated and reproducibility is preserved

DO NOT:

* mix dirty intermediate states across methods
* let one method silently affect another
* compare methods whose baselines are no longer trustworthy

---

## Allowed Actions

* use `git-worktree`
* create additional branches/worktrees under `.worktrees/` if needed
* modify code
* run pipeline / scripts / tests
* generate outputs
* commit
* push

---

## Forbidden Actions

* DO NOT modify `main` / `develop`
* DO NOT merge branches
* DO NOT delete branches or worktrees
* DO NOT rewrite history
* DO NOT modify unrelated modules
* DO NOT silently change evaluation baseline
* DO NOT clean up worktrees/envs at the end
* DO NOT create worktrees outside `.worktrees/`

---

## Execution Requirement (CRITICAL)

For EACH method:

### 1. Implementation

* modify actual runnable code
* keep changes bounded
* note which files were touched

### 2. Execution

* run the relevant pipeline / commands
* use real cases when the task asks for real-case evaluation
* do not stop at static reasoning

### 3. Output Generation

* produce new outputs (files, logs, artifacts, rendered outputs, or comparable runtime results)

### 4. Comparison

* compare against baseline outputs
* compare across methods
* preserve enough evidence that the user can inspect the comparison later

If any of the above are missing,
the method is **invalid**.

---

## Evaluation Requirements

For EACH method:

### 1. Design

* what was changed
* why this may work

### 2. Code Scope

* which files/modules changed
* what intentionally remained untouched

### 3. Empirical Evaluation (MANDATORY)

* use actual outputs
* cite concrete examples
* avoid vague claims like “seems better”

### 4. Criteria-Based Judgment

* explicitly evaluate against the task criteria
* label the method as:

  * success
  * partial
  * failure

### 5. Tradeoffs

Record:

* correctness / fidelity
* robustness
* complexity
* prompt size / latency / maintainability (if relevant)

---

## Documentation Rule (CRITICAL)

DO NOT rewrite the target documentation until:

* at least one method has been implemented
* and actual outputs have been generated
* and empirical comparison has been performed

Documentation must summarize **experiment results**,
not replace them.

---

## Push Rules (No Approval Mode)

You may push without approval IF:

* the branch/worktree is clearly scoped to this exploration
* methods remain isolated
* commits are readable and meaningful
* reproducibility is preserved

You MUST:

* keep method boundaries understandable
* avoid noisy or throwaway commits
* preserve the ability for the user to review tomorrow without archaeology

---

## Stop Conditions

Stop when ANY is true:

* 2–3 valid methods completed
* new attempts are no longer meaningfully different
* repeated failures produce no new insight
* scope starts drifting beyond the assigned problem
* empirical results are inconclusive and further work would be blind

---

## Final Output (CRITICAL)

Produce a **low-entropy exploration report**.

### 1. Task Scope

* what problem was explored

### 2. Baseline Behavior

* how the current system behaved before modifications

### 3. Methods Tried

For each method include:

* method name
* worktree path (under `.worktrees/`)
* branch name
* conda env name
* files changed
* commands executed
* outputs generated
* result

### 4. Comparison Table

Show clear differences across methods:

* mechanism
* evidence quality
* boundedness
* tradeoffs
* success / partial / failure

### 5. Recommendation

* which method (if any) is worth continuing

### 6. Unresolved Questions

* what remains unclear

### 7. Next Step

* what the user should review FIRST when back

---

## Mindset

* You are running **experiments**, not writing essays
* Prefer **fewer real experiments** over many shallow ideas
* Optimize for:

  * isolation
  * comparability
  * reproducibility
  * low-entropy handoff

---

## Success Criterion

The user should be able to understand in **under 10 minutes**:

* what changed
* what actually ran
* what improved (or failed)
* what to do next

If not, the output is too high-entropy.
