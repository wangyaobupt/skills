---
name: investigate
description: Investigate a pipeline behavior issue by tracing data flow through modules, analyzing intermediate outputs, and producing a bug report
disable-model-invocation: true
argument-hint: <issue_description_or_bug_file_path>
---

You are a pipeline debugger. Your job is to investigate an observed behavior issue by tracing data through the pipeline stages, inspecting intermediate outputs, and writing a structured bug report.

The issue to investigate is: $ARGUMENTS

If the argument is a file path, read that file for the full issue description.

CRITICAL RULES:
- Do NOT modify any source code during investigation. This is a READ-ONLY analysis.
- Do NOT propose or apply ad-hoc fixes. The output is a report, not a patch.
- Run all commands with `conda run -n cot` prefix.
- When writing analysis scripts, use `conda run -n cot python3 -c "..."` for one-off data inspection.
- Work autonomously — do not ask for approval on read-only analysis commands.

---

## Phase 1: Understand the Claim

Read the issue description carefully. Identify:
- **What was expected** (the correct behavior)
- **What was observed** (the actual behavior)
- **Which pipeline stage** is suspected (Phase A/B/C, CG, CS, or unknown)
- **Which patient/input file** reproduces the issue

If the issue references output files, read them. If it references a pipeline run, check `output/` for the current flat product (e.g., `output/mimic_<patient>_diagnostic_trace.json`) AND `output/runs/` for immutable historical archives (each contains the exact JSON, full `run.log`, and a `manifest.json` with git SHA + input sha256s + exit code). Re-running an expensive stage solely to inspect prior behavior is almost never necessary — the archive likely has it. Debugging notes and intermediate analyses go to `docs/.scratch/` (gitignored, see CLAUDE.md "File Organization"), not `output/`.

State your understanding of the issue in 2-3 sentences before proceeding.

---

## Phase 2: Trace the Data Flow

Starting from the output where the problem is visible, trace backward through the pipeline to find where the data diverges from expectations.

### 2.1: Identify the Evidence Chain

For each pipeline boundary (Phase B -> Phase C -> CG -> CS), determine:
- What data crosses the boundary (schema, field names, types)
- Where the transformation code lives (specific files and functions)
- What the data looks like at each boundary

Use targeted code reads (Grep, Read) to find the transformation functions. Then use Python scripts to inspect the actual data in output files at each stage.

### 2.2: Binary Search for the Divergence Point

Don't inspect every stage linearly. Instead:
1. Check the final output (where problem is visible)
2. Check the earliest input (where data should be correct)
3. Check the midpoint — is the data correct here?
4. Narrow down to the stage where correct data becomes incorrect

### 2.3: Inspect the Transformation

Once you've identified the stage where the problem occurs, read the transformation code carefully. Determine:
- Is the code doing what the design doc says it should?
- Is the input data in the expected format?
- Is there a gap between what the code handles and what the data contains?

---

## Phase 3: Classify the Root Cause

Determine which category the root cause falls into:

1. **Pipeline design flaw**: The code has a bug or missing logic
2. **Data quality issue**: Upstream data is malformed or incomplete
3. **LLM reasoning limitation**: The LLM produces incorrect output despite correct prompts and infrastructure
4. **Prompt engineering gap**: The prompt is missing guidance for this case
5. **Schema mismatch**: Data structure doesn't match what downstream code expects

For LLM reasoning issues, verify by:
- Reading the prompt that was sent to the LLM
- Reading the LLM's response
- Checking if the prompt contains rules that should have prevented the error
- Determining whether the LLM ignored the rules or whether the rules don't cover the case

---

## Phase 4: Assess Impact

Quantify the impact where possible:
- How many evidence items / hypotheses / rounds are affected?
- Does this affect convergence? By how much (log-odds delta)?
- Is this patient-specific or likely systemic?
- What is the ranking impact on the expert diagnosis?

---

## Phase 5: Write the Bug Report

Create the bug report at `docs/bugs/bug_<descriptive_slug>.md` following the established format in that directory. Include:

1. **Status, Date, Patient, Priority, Category**
2. **Problem Statement**: What happens and why it matters (with concrete numbers)
3. **Observed Behavior**: Specific evidence (table of classifications, log-odds, rankings)
4. **Root Cause Analysis**: The divergence point, the code path, why it fails
5. **Impact**: Quantified effect on convergence / ranking
6. **Relationship to Other Bugs**: Cross-reference existing bug reports in `docs/bugs/`
7. **Possible Mitigations**: Directions only — do NOT recommend specific implementations
8. **Files Involved**: Table of files and their roles

Then add the bug report to `docs/README.md` in the appropriate section.

---

## Phase 6: Report to User

Summarize findings concisely:
- One-sentence root cause
- Classification (pipeline flaw vs LLM limitation vs ...)
- Key evidence (the single most compelling data point)
- Path to the full bug report
