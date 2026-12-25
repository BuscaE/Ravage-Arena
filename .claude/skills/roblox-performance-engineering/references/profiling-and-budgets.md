# Profiling and Budgets

## Start with a repeatable scenario

A useful profile requires a reproducible workload. Record:
- place version / commit;
- device and graphics settings;
- Studio client/server configuration;
- number of players and characters;
- voxel counts and grid dimensions;
- attack frequency and destruction pattern;
- duration and warm-up period.

Do not compare runs with different workloads.

## What to inspect

Use Roblox MicroProfiler to locate frame-time spikes and identify expensive tasks. Use Developer Console and available performance stats for memory, network, and instance counts. Add scoped timers around project-owned operations:
- voxel query;
- mutation;
- chunk rebuild;
- connected-component search;
- physics conversion;
- debris cleanup;
- replication serialization.

A single aggregate "destruction time" hides which stage is expensive.

## Budgets

Maintain a table with provisional target, measured baseline, worst observed, and owner. Include a safety margin; do not design to the exact frame budget with no headroom.

A frame-time target follows the desired frame rate: 60 FPS corresponds to roughly 16.7 ms per frame, but that is the whole frame budget, not a budget for one subsystem. Server simulation and client rendering have distinct constraints.

## Avoid misleading measurements

- Separate cold-start from steady-state.
- Measure garbage-collection and allocation spikes.
- Test multiple repetitions.
- Record median and high-percentile behavior, not only average.
- Test worst-case scenes.
- Avoid relying solely on Studio performance on the developer's desktop.
