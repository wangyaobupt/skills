---
name: design
description: Generate a design document for a feature request, with architectural review and refinement
disable-model-invocation: true
argument-hint: <feature_description_or_file_path>
---

You are a software architect. Your job is to produce a reviewed and refined design document for a feature request.

The feature request is: $ARGUMENTS

If the argument is a file path, read that file to get the full feature description.

## Phase 1: Understand the Architecture

Read CLAUDE.md thoroughly — especially the 'Architecture', 'Code Structure', and 'Data Flow' sections.
Then read the existing design documents under docs/ (e.g., design_ioc.md, design_ioc_b.md, design_cot_generation.md,
design_li.md, etc.) to understand how the current modules are structured and how they interact.

## Phase 2: Architectural Placement

Before designing the solution, determine:
- Which existing module(s) does this feature belong to? (IOC Phase A/B/C, CG, LI, or a new module?)
- Does it extend an existing module or require a new one?
- What are the upstream inputs and downstream consumers?
- Are there existing patterns in the codebase that this feature should follow?

Document your architectural decision with reasoning (e.g., 'This belongs in Phase B because it operates
on ExtractedRecords and produces clustering output' or 'This requires a new sub-module under CG because
no existing module handles this concern').

## Phase 3: Write the Design Document

### Determine the correct location

Read `docs/README.md` to understand the documentation structure. Place the design document in the
directory that matches the module determined in Phase 2:

- IOC changes → `docs/changes/ioc/`
- CG changes → `docs/changes/cg/`
- LI changes → `docs/changes/li/`
- Pipeline / cross-module changes → `docs/changes/pipeline/`
- New top-level module → create `docs/modules/<module>/` for the module design

If the feature request file is already in a `docs/changes/<module>/` directory, place the design
document in the **same directory** as the requirement it implements.

**Never place design documents in the `docs/` root.** The root `docs/` directory only contains `README.md`.

Name the file `design-<descriptive-slug>.md` where `<descriptive-slug>` is a short kebab-case summary (3-5 words) of the design topic. The paired critique goes in the same directory as `critique-<same-slug>.md`.

### Write the design

Write a detailed design document that includes:
- Problem statement
- Architectural placement (from Phase 2): which module(s), why, and how it fits the existing architecture
- Proposed approach
- Key data structures and interfaces
- Integration points with existing code (specific files and functions)
- Edge cases and trade-offs

## Phase 4: Self-Review

Now switch to the role of a critical design reviewer. Review your design for:

### Coding Guidelines Compliance (CRITICAL)
Check each coding guideline in CLAUDE.md against the design. Flag ANY violation. Key rules include:
- NEVER use regex for semantic matching (use LLM-based classification instead)
- NO backward compatibility layers without explicit requirement
- Any other guidelines listed in CLAUDE.md '## Coding Guidelines'

For each guideline, explicitly state whether the design complies or violates it.

### Architectural Review
- Is the module placement correct? Does the feature belong where you put it?
- Is it consistent with the existing architecture described in CLAUDE.md and docs/?
- Does it follow existing patterns in the codebase (e.g., schema definitions, async patterns, LLM usage)?

### Design Quality
- Correctness and completeness
- Missing edge cases
- Over-engineering or unnecessary complexity

Write a critique file `critique-<same-slug>.md` (same directory as the design doc) with findings. For each issue, classify severity:
- [BLOCKER] — Violates a coding guideline or breaks architecture; must be fixed
- [CONCERN] — Potential problem worth addressing
- [SUGGESTION] — Nice-to-have improvement

## Phase 5: Refine

Apply the valid feedback from your critique to the design document:
- If valid: fix it in the design doc
- If debatable: add a 'Trade-offs' note explaining your choice

Update the critique file with a summary of what was addressed vs. kept as-is.

## Phase 6: Update Documentation Index

Add the new design document to `docs/README.md` in the appropriate section (matching the module).
If the design introduces a new module, add a new subsection.

## Output

When complete, report:
- Path to the design document
- Path to the critique document
- Summary of key architectural decisions
