# Known issues and limits

Open
- **Guard line is not chosen yet in play.** With the matching line a sword guard saves 84 to 100 % of the voxels (local
  runs); with the wrong line it saves little or nothing. The server's automatic choice of line is being added.
- **Frame spikes with 16 fighters in one melee.** See combat-test-results.md.
- **Cut spikes.** One committed cut costs about 5 ms on the server, most of it creating the pieces' physics bodies. Several
  cuts in one frame add up.

Accepted limits
- Studio runs our `--!native` modules in the interpreter (three identical timings with and without the directive), so
  Studio timings are pessimistic. Timings on a live Roblox server are unknown.
- A step is an atom of time (at most 0.1 s). Below 10 server frames per second the simulation runs in slow motion rather
  than sweeping longer steps.
- Rewinding for latency stops at 150 ms. A player with a slower connection must lead their target.
- Loose voxel cubes are drawn by clients only and have no effect on the simulation.
- Blade clashes count in the active window only; weapons pass through each other in windup and recovery.
- Local tests (Lune) have no physics engine. Physics and raycast tests run only in Studio.
