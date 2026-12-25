# Attack State and Combat Feel

## State machine

Use explicit states and server-owned timestamps. A minimal attack has:
- Startup: attack committed, damage disabled.
- Active: hit queries enabled.
- Recovery: damage disabled, attack commitment remains.
- Idle: another attack may begin.

Use durations measured against a consistent clock. Avoid relying on animation marker events as the only source of authoritative timing; animation playback and network timing can diverge.

## Animation relationship

Animations communicate intent. They do not define the authoritative hit result. Align the active window with the blade's visible path, then validate the path independently through geometry tests.

For the prototype, use one attack with one clearly visible arc. Do not add a large combo tree, weapon classes, parry windows, or complex stamina before the basic attack works.

## Responsiveness

Separate:
- local input acknowledgement;
- local anticipation animation;
- authoritative hit confirmation;
- authoritative mutation result.

If prediction is used, make correction behavior explicit. Never display irreversible destruction as confirmed before the server accepts it.

## Tuning order

1. Hit geometry correctness.
2. Attack phase timing.
3. Reach and arc.
4. Movement commitment.
5. Recovery and counterplay.
6. Impact feedback.
7. Optional combo depth.

Do not tune damage numbers to compensate for broken hit detection.
