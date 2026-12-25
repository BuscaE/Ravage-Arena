# Required Survival Test Cases

| Test | Voxel mutation / topology | Expected alive? | Expected capability |
|---|---|---:|---|
| Small head chip | Remove noncritical surface voxels | Yes | Existing capabilities unchanged |
| Head destroyed | Vital head integrity below threshold | No | Dead |
| Head severed | Head component disconnected from torso | No | Dead |
| Shallow torso cut | Upper/lower continuity remains viable | Yes | Existing capabilities |
| Torso split | Upper/lower torso anchors disconnected | No | Dead |
| Weak torso bridge | Only sub-threshold bridge remains | No | Dead |
| Left arm lost | Left arm no longer viable | Yes | No two-handed; right-hand use remains |
| Right arm lost | Right arm no longer viable | Yes | No two-handed; left-hand use remains |
| Both arms lost | Neither arm viable | Yes | Kicking remains available |
| Left leg lost | Left leg no longer viable | Yes | Hop |
| Right leg lost | Right leg no longer viable | Yes | Hop |
| Both legs lost | Neither leg viable | No | Dead |
| Partial arm damage | Arm remains above viability threshold | Yes | Arm capability remains |
| Disconnected arm fragment | Arm voxels remain but are detached | Yes | That arm is nonfunctional |
| Multi-voxel attack | Batch mutation removes several regions | Derived once | Consistent snapshot |
| Stale evaluation | Older revision completes after newer one | Current state retained | Reject stale result |

Tests must assert the exact voxel revision and both `IsAlive` and relevant capabilities. Avoid tests that only check animation or visual effects.
