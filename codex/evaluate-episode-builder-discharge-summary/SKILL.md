---
name: evaluate-episode-builder-discharge-summary
description: Evaluate Episode Builder output against a discharge summary when reviewing episode quality, distinguishing retrospectively incompatible claims, retrospectively weaker but still compatible claims, and retrospective insights unavailable at episode time.
---

# Evaluate Episode Builder Against Discharge Summary

Use this skill when reviewing `EpisodeCase` output against a discharge summary or EHR report with hindsight.

## Goal

Judge episode explanations fairly:
- do not require episode-time reasoning to match discharge-summary wording exactly
- use the discharge summary as a retrospective validator, not as a strict answer key

## Inputs

Usually:
- an `EpisodeCase` JSON, often under `output/episode_case_*.json`
- a discharge summary / EHR report, often under `output/*_ehr_report.md`

## Workflow

1. Read the episode output.
2. Read the discharge summary sections that matter:
   - HPI / admission presentation
   - brief hospital course
   - organ-system sections tied to the episode
3. For each episode, compare the generated rationale to the retrospective summary.
4. Classify observations into exactly these buckets:
   - `retrospectively incompatible claims`
   - `retrospectively weaker but still compatible claims`
   - `retrospective insights that were unavailable at episode time`
5. Keep the evaluation episode-local. Do not collapse the whole stay into one verdict.

## Classification Rules

### Retrospectively Incompatible Claims

Use this only when the generated explanation is materially in tension with the later summary.

Examples:
- generated text positively supports an action using a rationale that the later summary suggests worsened the problem
- generated text asserts a cause that the later summary clearly rejects

### Retrospectively Weaker But Still Compatible Claims

Use this when the generated explanation is plausible at episode time, but the later summary suggests a stronger or cleaner interpretation.

This is the most common bucket.

### Retrospective Insights Unavailable At Episode Time

Use this for later knowledge the episode should not be expected to know.

Examples:
- culture negativity known only later
- later antibiotic de-escalation
- later reinterpretation of symptom cause after observing treatment response

## Output Format

Prefer one short section per episode:
- `Episode N: <bucket>`
- `Compatible / conflict reason`
- `What the discharge summary adds`

Then give a short overall pattern summary:
- what is mostly working
- what remains systematically weak

## Guardrails

- Do not treat the discharge summary as literal ground truth of contemporaneous clinician reasoning.
- Do not mark an episode wrong just because hindsight later reframed the case.
- For empiric treatment decisions, later de-escalation does not by itself make the original action explanation incompatible.
- If an action later appears questionable in hindsight, prefer wording like `hindsight tension` or `retrospectively weakened` unless the conflict is clear.
