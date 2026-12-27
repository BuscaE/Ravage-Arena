# Known issues and limits

Open
- **Frame spikes with 16 fighters in one melee.** The median frame keeps 60 per second; p95 is 31 ms, the worst 96 ms (server
  step 7 / 19 / 70 ms, Studio, `e7905b1`). The peaks are several cuts landing in one step.
- **Cut spikes.** One committed cut costs 4 to 5 ms on the server, about half of it creating the pieces and their physics
  bodies. Several cuts in one frame add up.
- **The greatsword's guard is not fitted.** It borrows the sword's poses and has not been measured. Nobody carries a greatsword in
  the place yet; it exists for the two-handed rule and its tests.
- **One clean blade cut through the trunk kills**, as the survival rules say (a split torso is death). Opponents go for arms
  and legs first and only finish somebody who is nearly helpless, but a player who aims at the waist ends most fights with one unguarded blow. A
  tougher trunk that needs two cuts would be a new rule, so it is the user's decision.
- **Sounds have not been judged by ear.** They are Roblox's own files, chosen and mixed by data only.
- **The shop has never met a real data store or a real purchase.** All of it was tested against stand-ins (`docs/ravage-shop-plan.md`, part 3).

Accepted limits
- **Shop:** if the store fails one server for about ten minutes while the same player is paid sixty times on another, one payment can
  count twice. Arena Coins only; receipts of purchases are kept for ever.
- **Shop:** if one server cannot write over midnight and the player has meanwhile earned something of the new day on another, the late
  deeds count for no day's tasks. They are lost, never paid twice.
- A connection that freezes for more than about 0.6 s while its player walks puts that player back to where the server last
  saw them (once in 156 s over simulated 4G on a loaded computer, a freeze of 1.1 s). Allowing more would let a cheater fake a
  freeze and appear 18 studs further on. Hopping on one leg survives such freezes.
- After somebody loses a limb an opponent holds back for 3 to 4.5 s, so that the loss can be played with.
- Studio runs our `--!native` modules in the interpreter (three identical timings with and without the directive), so
  Studio timings are pessimistic. Timings on a live Roblox server are unknown.
- A step is an atom of time (at most 0.1 s). Below 10 server frames per second the simulation runs in slow motion rather
  than sweeping longer steps.
- Rewinding for latency stops at 150 ms. A player with a slower connection must lead their target.
- A player's own body reaches the server late (about 60 ms in solo play, 100 to 150 ms on real lines), position and facing. For
  the own swing the arena guesses the rest of the way (`Lead`). Modelled with 600 blows per connection by players who run in all
  directions within 90 degrees of the target and often stop, turn or look round while they strike: of 365 clean hits 26 missed on
  the server at 80 ms without the guess and 8 with it, at 160 ms 78 and 31. The wounds are nearer to those of the attacker's
  screen in every direction, but at 160 ms still less than half as large when both run, and about 1 blow in 13 at somebody who
  runs comes out clearly worse than without the guess (3 to 4 in 10 clearly better). A guess that is wrong costs or gives at
  most 1.4 studs. Others see the body where it was, so a wound can appear that far beside the blade they see.
- A player who throws the camera round while a blade cuts sees that blade up to 1.7 studs (150 ms: 2.3) from where the server has it,
  and 3 to 4 studs when they do so at the very end of the windup. Of 48 such blows screen and server disagree in 4 at 80 ms (13
  without the limit to turning, `Locomotion.CUT_TURN`) and in 6 at 160 ms (16). Sending the direction with the start of the cut would
  mend the rest; that changes the protocol and is left until somebody feels it.
- Sparks and dust of a hit are drawn by clients only and have no effect on the simulation.
- Blade clashes count in the active window only; weapons pass through each other in windup and recovery.
- Two fighters who strike within about 20 ms of each other usually both get hurt: the blades reach the bodies before they
  reach each other. In 300 random exchanges the blades passed within half a stud of each other in only one of twenty.
- Local tests (Lune) have no physics engine. Physics and raycast tests run only in Studio.
- Real clients: at most 3 at once were tested. Each test client is a whole Studio process of about 1.6 GB, and this
  computer has 16 GB. Larger fights are measured with fighters driven by the server, not with 8 or 16 real players.
- Client frame times from multiplayer sessions are not usable: Studio throttles windows in the background to 15 frames per
  second. The milliseconds our client code needs per frame are valid.
- `Players.CharacterAutoLoads` is off in the place: the combat server creates each player's capsule itself.
- The older ArticulationLab sends about 41 KB/s to every client, all the time: its target walks for ever and its parts are
  replicated. Measured in Play: 45.0 KB/s received with the lab, 4.1 without. The combat system itself needs 3 to 5. Since
  `d57d282` both labs run only where the workspace's attribute `Labs` is true; the traffic has not been measured again since.
- A player who leaves over a slow connection can stay listed for up to 60 seconds, and the fighter keeps standing and can be hit. That
  is Roblox's timeout: a control session without any combat code took 60.6 s at 330 to 380 ms ping, with and without packet
  loss. At 1 ms ping the player is gone in under a second. A shorter limit for silent players would be a new rule.
