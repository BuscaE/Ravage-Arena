# Physics and Debris Budgets

## Why physicalizing every voxel is risky

A large number of independent simulated bodies can create expensive solver, collision, and replication work. Do not assume every destroyed cube must remain a fully simulated BasePart forever. First define what "physically fall apart" means at different distances and time scales, then test options.

## Candidate approaches

- **Short-lived loose cubes:** strongest literal visual fidelity, likely highest cost.
- **Rigid cluster bodies:** connected voxel groups become one physical assembly while retaining voxel identity in authoritative data.
- **Hybrid scatter:** near-camera fragments receive richer simulation; distant fragments use cheaper representations.
- **Timed settle / sleep / cleanup:** debris transitions from dynamic to static or is removed after a defined lifetime.

The project must decide which behavior preserves its intended feel. Never silently replace a visible severed voxel region with a generic explosion.

## Lifecycle

Define states such as:
`AuthoritativeVoxel -> DetachedComponent -> PhysicalRepresentation -> SettledRepresentation -> CleanedUp`

Store enough identity and revision information to reconcile the physical representation with the canonical data. Physics bodies are not the source of truth for voxel occupancy.

## Budget and overload policy

Track active bodies, constraints, contacts, and debris lifetime. Define explicit behavior when limits are reached. Prefer deterministic prioritization:
- nearest and most gameplay-relevant fragments first;
- lower detail for distant fragments;
- bounded lifetime;
- pooled cosmetic effects.

Never allow an unbounded debris queue.
