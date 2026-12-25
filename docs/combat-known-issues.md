# Known issues and limits

Open
- **Guard is weak.** In the end-to-end duel an unguarded body lost 66 voxels and a guarded one 60. Under investigation.
- **16 fighters in one melee** ran at a 172 ms median server step at `96c5767`. See combat-test-results.md for current numbers.
- **Cut spikes.** One committed cut costs about 5 ms on the server, most of it creating the pieces' physics bodies. Several
  cuts in one frame add up.

Accepted limits
- A step is an atom of time (at most 0.1 s). Below 10 server frames per second the simulation runs in slow motion rather
  than sweeping longer steps.
- Rewinding for latency stops at 150 ms. A player with a slower connection must lead their target.
- Loose voxel cubes are drawn by clients only and have no effect on the simulation.
- Blade clashes count in the active window only; weapons pass through each other in windup and recovery.
- Local tests (Lune) have no physics engine. Physics and raycast tests run only in Studio.
