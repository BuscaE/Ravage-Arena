# Multiplayer Performance

## Measure the full path

A destructive hit can generate:
- attack request;
- server validation;
- voxel query and mutation;
- connectivity result;
- physics representation changes;
- mutation replication;
- client mesh rebuild;
- cosmetic effects.

Measure each stage and the end-to-end delay.

## Replication principles

- Replicate authoritative mutation deltas where practical.
- Include target identity, revision, and stable voxel identifiers or compact coordinates.
- Batch related mutations.
- Detect gaps and request a snapshot or resynchronization.
- Avoid broadcasting full voxel grids after every small hit.
- Keep client prediction cosmetic and reconcile with server results.

## Network ownership and physics

Do not assume client-owned physics is authoritative or secure. Validate gameplay outcomes on the server. Decide which detached bodies need server ownership and which cosmetic effects can be local. Test with latency and multiple clients.

## Load tests

Test one attacker/one target, multiple attackers/one target, multiple fights, and late-joining clients. Include large mutation bursts and recovery after packet loss or stale revisions where the networking design supports it.
