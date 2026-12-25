# Known issues and limits

Open
- **Chop and Kick miss what stands straight ahead** (`d27db36`). Their plane runs through the shoulder or hip, off centre.
  Chop cuts 6 voxels of a target dead ahead and 51 of one 0.3 studs to the right. Being corrected.
- **A level guard leaks when the attack is aimed high or low.** The server picks the right line (Left, Right, High) but keeps
  the defender's own pitch: a Slash still takes 129 of 370 voxels over 9 placements. Being corrected.
- **Frame spikes with 16 fighters in one melee.** Server step median 8.5 ms, p95 24 ms, max 48 ms (Studio). Half of it is the
  sweep, a quarter moving the bodies. See combat-test-results.md.
- **Cut spikes.** One committed cut costs 4 to 5 ms on the server, about half of it creating the pieces and their physics
  bodies. Several cuts in one frame add up.

Accepted limits
- Studio runs our `--!native` modules in the interpreter (three identical timings with and without the directive), so
  Studio timings are pessimistic. Timings on a live Roblox server are unknown.
- A step is an atom of time (at most 0.1 s). Below 10 server frames per second the simulation runs in slow motion rather
  than sweeping longer steps.
- Rewinding for latency stops at 150 ms. A player with a slower connection must lead their target.
- Loose voxel cubes are drawn by clients only and have no effect on the simulation.
- Blade clashes count in the active window only; weapons pass through each other in windup and recovery.
- Local tests (Lune) have no physics engine. Physics and raycast tests run only in Studio.
- Real clients: at most 3 at once were tested. Each test client is a whole Studio process of about 1.6 GB, and this
  computer has 16 GB. Larger fights are measured with fighters driven by the server, not with 8 or 16 real players.
- Client frame times from multiplayer sessions are not usable: Studio throttles windows in the background to 15 frames per
  second. The milliseconds our client code needs per frame are valid.
- `Players.CharacterAutoLoads` is off in the place: the combat server creates each player's capsule itself.
- The older ArticulationLab sends about 41 KB/s to every client, all the time: its target walks for ever and its parts are
  replicated. Measured in Play: 45.0 KB/s received with the lab, 4.1 without. The combat system itself needs 3 to 5. The lab
  is left as it was; remove or stop it before real players join.
