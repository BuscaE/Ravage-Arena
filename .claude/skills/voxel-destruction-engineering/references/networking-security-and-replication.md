# Networking, Security, and Replication

## 1. Authority model

For multiplayer, the server owns gameplay truth:
- Attack validity.
- Attack cooldown and state.
- Weapon reach and motion constraints.
- Hit determination or validation.
- Voxel damage/removal.
- Component separation results.
- Character impairment/death.

The client sends input or attack intent, not trusted claims such as “I hit player X” or “remove voxel IDs 4, 9, 12”.

The client may predict local swing visuals and cosmetic effects. Prediction must be reconciled with server results.

## 2. Server hit validation

Validate:
- Player is alive and allowed to attack.
- Weapon is equipped and available.
- Attack is within its legal time window.
- Attack rate/cooldown is valid.
- Weapon origin and motion are plausible relative to the character.
- Target is within legal range and line of sight where required.
- The claimed action matches server-observed or bounded validated weapon motion.

Do not trust client-owned physics or `Touched` events as proof of a hit. Roblox network ownership distributes physics work and can grant clients authority over unanchored assemblies; this has security implications.

## 3. Replication strategies to compare

### Mutation deltas
Send model ID, revision, cut/mutation ID, and compact changed-cell data. Good for small localized cuts. Requires ordering, duplicate protection, and resync.

### Deterministic cut parameters
Send validated attack/cut parameters and let clients reproduce the cut. Reduces raw cell lists, but risks divergence from floating-point differences, version mismatch, or different simulation state. Use only if determinism is demonstrated.

### Snapshots plus deltas
Send an initial voxel snapshot to late joiners, then ordered deltas. Provide periodic resync or revision checks.

A hybrid may be best. Measure payload size and CPU cost. Do not assume all clients will have identical mesh or physics results.

## 4. Event versioning

Every mutation should include:
- Model identifier.
- Monotonic revision.
- Unique mutation/attack identifier.
- Affected cells or deterministic operation parameters.
- Relevant component/debris event identifiers.

Clients should reject stale revisions and duplicate mutations. Define how missing revisions trigger a snapshot request or resynchronization.

## 5. Physics ownership

Decide who simulates detached debris and why. Server ownership is more authoritative but may increase server load and latency. Client ownership can be smoother but must not be trusted for gameplay-critical outcomes. Test network ownership behaviour with multiple clients and adversarial movement.

## 6. Multiplayer rollout

Do not begin with multiplayer. First validate single-player logical destruction and visual/physics fidelity. Then add:
1. Server-authoritative single-player path.
2. Two-client synchronization test.
3. Late join and resync.
4. Network ownership and exploit validation.
5. Load test with multiple characters and concurrent destruction.
