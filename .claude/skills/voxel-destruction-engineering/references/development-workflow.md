# Development Workflow and Agent Discipline

## 1. Work in small, verifiable tasks

Each task should have:
- One clear objective.
- Explicit in-scope and out-of-scope work.
- Preconditions.
- Expected outputs.
- Tests and acceptance criteria.
- A rollback/checkpoint plan.

Do not ask an agent to “build the whole destruction system” in one task. Split it into vertical slices.

## 2. Recommended first task sequence

1. **Repository and Studio audit** — inspect current project, tooling, place structure, and save/checkpoint process. No game implementation.
2. **Feasibility report** — compare Parts, mesh rendering, EditableMesh, collision, debris physics, and replication constraints. No production implementation.
3. **Voxel data model prototype** — generate a small static mannequin from canonical voxel data; query/remove cells; rebuild visual output.
4. **Reference connectivity implementation** — full-grid BFS/DFS and unit tests, no physics yet.
5. **Blade sweep prototype** — visualized sweep volume and candidate voxel query.
6. **Narrow-phase cutting** — remove exactly intersected cells, test arbitrary orientations and fast motion.
7. **Detached component representation** — convert components to visible debris and verify no duplicate representation.
8. **Physics prototype** — test cohesive fragments versus loose cube scatter, record fidelity/performance trade-offs.
9. **Combat integration** — attack timing, block, hit validation, enemy and player damage.
10. **Optimization** — profile first, then optimize the measured bottlenecks.
11. **Networking** — authoritative server state and multi-client synchronization after the single-player loop is correct.

The order may change if a feasibility experiment reveals a blocking platform constraint. Record why.

## 3. Agent and tool usage

- Inspect before editing.
- Use the existing Roblox Studio bridge (for example, the project's configured MCP workflow) unless there is a specific reason to replace it.
- Do not install or activate a second Studio bridge without checking port/process/tool conflicts.
- Do not run two agents that modify the same scripts or place concurrently.
- Have one implementation owner per task.
- Use a separate reviewer for code review only if it can inspect without making conflicting edits.
- Ask agents to report exact files and tests, not vague claims.
- Save a checkpoint after each accepted milestone.

## 4. Change management

Before modifying an existing system:
- Read the current implementation.
- Identify public interfaces and dependencies.
- Explain whether the change is additive or breaking.
- Preserve existing behaviour unless the task explicitly changes it.
- Avoid broad rewrites to solve a local issue.
- Keep a decision log for architecture choices.

## 5. Suggested task prompt format

Use this template:

**Task:** [single objective]

**Context:** [current implementation and relevant decisions]

**Requirements:**
- [observable requirement]
- [observable requirement]

**Constraints:**
- Preserve voxel-level source of truth.
- Do not replace arbitrary destruction with predefined body parts.
- Keep changes scoped.
- Follow project conventions.
- Do not invent test results.

**Deliverables:**
- Implementation or research report.
- Files changed.
- Tests added/run and actual results.
- Performance measurements if relevant.
- Known limitations.
- Recommended next task.

**Acceptance criteria:** [specific pass/fail outcomes]

## 6. Completion report format

End each task with:
- Status: complete / partial / blocked.
- Summary.
- Files changed.
- Tests run and results.
- Studio test evidence.
- Performance data.
- Known issues.
- Checkpoint/version.
- Next task.

A task is not “complete” if the agent only wrote code and did not run the required test.
