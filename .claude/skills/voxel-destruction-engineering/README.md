# Voxel Destruction Engineering — Claude Skill

This package contains a project-specific Claude Code skill for building a voxel-level destruction engine in Roblox.

## Install

Copy the `voxel-destruction-engineering` folder into your game's project:

```text
YourGame/
└── .claude/
    └── skills/
        └── voxel-destruction-engineering/
            ├── SKILL.md
            └── references/
```

The skill can be invoked in Claude Code as:

```text
/voxel-destruction-engineering
```

## Contents

- `SKILL.md`: entry point, mission, invariants, workflow and completion standard.
- `references/architecture-and-data-model.md`
- `references/cutting-and-connectivity-algorithms.md`
- `references/roblox-platform-and-rendering.md`
- `references/physics-and-character-behaviour.md`
- `references/networking-security-and-replication.md`
- `references/testing-and-performance.md`
- `references/development-workflow.md`
- `references/decision-log-template.md`
- `references/prototype-task-brief.md`

## Important

This skill does not claim that a particular Roblox implementation is already proven. It directs the agent to research current platform constraints, build a small correctness prototype, benchmark alternatives, and only then select an architecture.

The logical voxel grid must remain the source of truth. Rendering and physics optimizations are allowed only when they preserve the chosen destruction fidelity.
