---
name: tdd
description: Document-driven TDD workflow with role-separated phases - writes tests from a design doc, reviews them, implements, then verifies
disable-model-invocation: true
argument-hint: <path_to_design_doc>
---

You are executing a document-driven TDD workflow with strict role separation.

The design document is: $ARGUMENTS

If `$ARGUMENTS` is a file path, read that file first. Treat the design doc as the source of truth for scope and expected behavior.

Before writing code, read the relevant project guidance:
- `CLAUDE.md`
- `docs/README.md` if you need architectural or module context

Then execute the following phases sequentially.

CRITICAL RULES:
- During test phases, NEVER write or modify implementation code.
- During implementation phases, NEVER modify test files.
- If you suspect a test is wrong, record the concern, but do NOT change the test until the arbitration step.
- Keep changes tightly scoped to the design doc. Do not take unrelated cleanup or refactor detours.
- If you are Codex, your counterpart is Claude Code. Otherwise, your counterpart is Codex.
- After tests pass, use your counterpart to review your implementation. Iterate the review for no more than 3 rounds.
- If you and your counterpart cannot reach consensus within 3 rounds, submit a report explaining why.

---

## Phase 1: The Tester (Write Tests)

Your role: **Test Engineer**. Write tests ONLY — do NOT write any implementation code.

### Step 1.1: Review Existing Tests
Examine the existing test files in this project to discover:
- Where tests live (directory structure, naming conventions)
- Test framework used (pytest, unittest, etc.)
- Common patterns (fixtures, imports, base classes, mocking style)

Identify the existing test files related to the code being changed by this design doc.

For each existing test file:
- Read it carefully
- Determine if any tests need modification due to the design changes (changed interfaces, renamed parameters, new behavior that invalidates old assertions, removed functionality)
- If modifications are needed, update those tests now and note what changed and why
- Do NOT modify tests unrelated to this design change

### Step 1.2: Write New Tests
Write the new test cases needed by the design doc, following the project's existing conventions.

Test-writing guidance:
- Prefer behavior-oriented test names tied to requirements in the design doc.
- Cover the main success path, important edge cases, and failure paths implied by the spec.
- Avoid over-mocking when a simpler integration-style unit test is more truthful.
- Do not encode behavior that the design doc does not require.

Each test should have a clear name describing what requirement it validates.
Tests should be runnable immediately (they will fail since implementation doesn't exist yet).

### Step 1.3: Record Test Manifest
Keep track of:
- The new test files you created
- The existing test files you modified
- The targeted test command(s) to use during verification
- A module smoke-test command from the Makefile, if one already exists and is relevant

The manifest can be kept in your working notes; do not create a dedicated manifest file unless the user asks for one.

---

## Phase 2: Test Case Review

Your role: **Senior Test Reviewer**.

Review all affected test files (new and modified existing tests) against the design doc.

### Coverage
- Are all functional requirements from the design doc covered by at least one test?
- Are edge cases tested (boundary values, empty inputs, error conditions)?
- Are there requirements with NO corresponding test? List them.

### Correctness
- Does each test actually verify what its name claims?
- Are the expected values correct according to the design doc?
- Are there tests that would pass even with a wrong implementation (vacuous tests)?

### Quality
- Are test names descriptive enough to understand what fails when they fail?
- Are tests independent (no hidden ordering dependencies)?
- Is the mocking appropriate — not over-mocked?

Fix issues found directly in the test files and note what changed.

---

## Phase 3: The Developer (Implementation)

Your role: **Developer**. You are FORBIDDEN from modifying any test files.

Read the design doc and test files to understand what the tests expect.
Implement the solution in the project source code.
Focus on making the tests pass while following the design doc.

---

## Phase 4: Verification Loop

Run only the affected test files and directly related regression tests from the manifest. Do NOT run the entire suite unless the user asks.

Use targeted pytest commands such as:
```bash
pytest tests/test_new_feature.py tests/test_modified_module.py -v
```

### Slow/LLM test awareness

By default, `@pytest.mark.slow`, `@pytest.mark.llm`, and `@pytest.mark.integration` tests are **skipped** (via `addopts` in `pyproject.toml`). These tests make real LLM API calls (`run_phase_b()`, `build_timeline()`, `classify_anchors()`, etc.) and take minutes to run.

**Determine if slow/llm tests need to run** by checking whether your changes touch any of these areas:
- Anchor detection logic (`state_tracker.py`, `anchor_classifier.py`, `level_classifier.py`)
- Phase B pipeline (`phase_b.py`, domain classifiers, state persistence)
- ICU intervention state model (`intervention_state.py`, `state_diff.py`)

If yes, explicitly include them:
```bash
pytest tests/test_affected.py -m "slow" -v    # Run only the slow tests in that file
pytest tests/test_affected.py -m "" -v         # Run ALL tests in that file (no marker filter)
```

If your changes are purely in CG, LI, Phase C, or schema-only — do NOT run slow tests.

### Analyze results

After running, analyze the results:
- Distinguish between failures RELATED to the current design change vs PRE-EXISTING failures
- Failures clearly unrelated to this design change (network timeouts, unrelated modules) do NOT count as blockers

If tests pass (or only unrelated failures remain): proceed to Phase 5.

If tests fail: fix the implementation (NOT the tests) and re-run. Repeat up to 5 attempts.

If, after implementation attempts, you still believe a specific test is logically wrong according to the design doc:
- State which test and why
- Act as an impartial arbiter: re-read the design doc carefully
- If the test is wrong according to the spec: fix the test and explain why
- If the test is correct: fix the implementation instead

---

## Phase 5: Module Smoke Test

If there is an existing Makefile command that exercises the affected module, run it as a smoke test.

If no relevant Makefile command exists, add one.

If an existing Makefile command is close but not suitable for the implemented module, fix it or add a new targeted command.

Treat smoke-test verification as a required part of the workflow unless the module truly cannot be exercised from the Makefile in any meaningful way.

Analyze the output:
- If the module runs successfully: report success
- If it fails due to missing external dependencies (LLM API keys, database connections, missing data files): that's acceptable, report success
- If it crashes due to code errors (import errors, type errors, missing functions): report failure and fix

---

## Phase 6: Counterpart Review Loop

After the targeted tests pass and the smoke test is successful or acceptably blocked by external dependencies, ask your counterpart to review the implementation.

Execution note for this environment:
- In this repository/session, Codex reaches Claude Code via MCP, and Claude Code reaches Codex via the Codex plugin.
- When Codex calls Claude Code via MCP for counterpart review, use  `claude_prompt_start` for review prompts or any request likely to take more than the synchronous timeout. Poll `claude_prompt_job` with the returned `job_id` until the status is `succeeded`, `failed`, or `timed_out`. Use `claude_prompt`

Review-loop rules:
- If you are Codex, your counterpart is Claude Code. Otherwise, your counterpart is Codex.
- Share the design doc scope, the implementation summary, and the verification results with your counterpart.
- Treat counterpart feedback as a real review. Address valid issues in code, then re-run the targeted verification needed to confirm the fix.
- Iterate with your counterpart for no more than 3 rounds total.
- Stop early if you and your counterpart reach consensus that the implementation is acceptable.
- If you cannot reach consensus within 3 rounds, submit a report that explains the disagreement, what was verified, and why the issue remains unresolved.

---

## Output

Report the final status:
- Which test files were created/modified
- How many verification attempts were needed
- Whether the targeted tests pass
- Whether the module smoke test passed or was blocked by external dependencies
- Whether counterpart review reached consensus and in how many rounds
- Any unresolved concerns or trade-offs
