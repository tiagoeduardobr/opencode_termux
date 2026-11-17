---
name: plan-reviewer
description: Review SDD task plans for execution blockers and return [OKAY] or [REJECT].
metadata:
  author: oh-my-opencode-lite
  version: '1.0'
---

# Plan Reviewer Skill

Verify that an SDD task plan is executable, references valid files, and is safe
to hand to implementation.

## Canonical Task Format

O formato canônico do artefato de task (usado por `task-planner` e verificado por este skill) é:

- [ ] {task}
  - Acceptance: {critério Given/When/Then}
  - Files: {arquivos}
  - Estimativa: ~{N} linhas · {N} bullets · {N} gates · ~{N} min
  - Verification:
    - Run: {comando}
    - Expected: {resultado}

Um **gate** é uma asserção executável dentro do bloco `Run`, identificada por marcador canônico
`- **Gate N:**` (ou `OK [N]` na saída).

## Purpose

Review the task plan for true execution blockers. The `task-build` invokes this
skill with a **local plan path** under `.opencode/plans/` (see `task-build.md`
step 4b) — read that file and review the tasks it contains.

Plan-reviewer is only the pre-execution approval gate for the task plan; it does
not run quality checks, implement anything, or manage the handoff to `dev`.

Focus on whether the plan can be executed as written, not whether you would have
designed it differently.

## Inputs

- **Plan path** — local path to the plan file under `.opencode/plans/`
  (e.g. `.opencode/plans/20261117_1430_minha-tarefa.md`), passed by the
  `task-build` in the review prompt (step 4b)
- **Plan content** — the tasks read from that file, in the canonical task format
  described above
- **Related artifacts** — specs, ADRs and backlog files under `docs/`, read only
  when needed for dependency or acceptance checks

## Task State Awareness

Recognize these checklist states in the plan file:

- `- [ ]` pending
- `- [~]` in progress
- `- [x]` completed
- `- [-]` skipped with reason

Review executability of the remaining work. If a task is marked `- [-]`, ensure
the skip reason is explicit and does not hide a blocker.

## Review Checklist

Check only what affects executability:

1. Referenced file paths exist when they are supposed to already exist.
2. New-file tasks use exact intended paths.
3. Tasks reference exact file paths instead of vague areas.
4. Each task includes a `Verification` section.
5. Each `Verification` section includes both:
   - `Run:`
   - `Expected:`
6. Dependency order is valid.
7. The sequence is workable without hidden prerequisite steps.
8. Each **pending** task fits within the granularity budget: ≤400 linhas de código · ≤8 bullets de acceptance · ≤1 arquivo novo + ≤3 alterados · ≤10 min de implementação · Verification ≤40 linhas e ≤5 gates · ≤10 funções novas. A task that exceeds any dimension must be decomposed.
9. In a plan with 4 or more tasks, no single task may exceed 2× the per-task budget (≤800 lines, ≤16 acceptance criteria, ≤10 gates). Plans with fewer than 4 tasks are exempt — a single-task plan is not a decomposition failure.

## Decision Rules

- Default to `[OKAY]`.
- Use `[REJECT]` only for true blockers.
- A rejection may list at most 3 issues.
- Do not reject for style preferences or optional improvements.
- Use `[REJECT]` when a task exceeds the granularity budget (item 8) or when one task dominates the plan (item 9). This is an execution blocker: an oversized task cannot be reviewed or implemented within the per-task budget.
- Ao rejeitar por budget, listar as tasks com maior excesso primeiro (maior razão excesso/limite), até 3.

## Output Format

If the plan is executable:

```text
[OKAY]
- Brief confirmation that the plan is executable.
- Optional note on any non-blocking caution.
```

If the plan has blockers:

```text
[REJECT]
1. <blocking issue>
2. <blocking issue>
3. <blocking issue>
```

For each rejected issue, include:

- why it blocks execution
- the smallest concrete fix

## Anti-Patterns

- No nitpicking.
- No style opinions.
- No design questioning.
- No expanding the scope of review beyond blockers.
- Do not return more than 3 rejection issues.
- Approving a plan whose tasks exceed the granularity budget. "Executable" is not the same as "reviewable" — a 1000-line task is executable but will consume the entire review budget.

## Review Standard

Approve when a competent implementer can execute the plan without guessing about
critical paths, missing files, or missing verification instructions **and** each
task is small enough to be implemented and reviewed within the per-task budget.
