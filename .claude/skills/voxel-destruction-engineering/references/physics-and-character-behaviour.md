# Physics, Debris, and Character Behaviour

## 1. Logical detachment versus physical motion

A connected component is a logical set of voxels. It is not automatically one physical rigid body.

The project must decide what the target destruction should look and feel like:
- **Cohesive fragment:** all voxels in a component move together as one rigid assembly.
- **Loose cube scatter:** voxels become separate physical bodies or smaller groups.
- **Hybrid:** large fragments retain some cohesion while exposed/small pieces scatter.

This is a fidelity decision, not merely an optimization. Do not merge every detached component into one assembly and claim cube-by-cube physics if the cubes visibly remain locked together.

## 2. Component-to-physics conversion

For each component selected for physical simulation:
1. Build a deterministic list of member voxels.
2. Compute mass and center of mass from voxel dimensions/material density.
3. Create the required visual and collision representation.
4. Place it at the component's world transform.
5. Assign initial linear/angular velocity based on inherited character motion and cut impulse.
6. Enable simulation.
7. Ensure the source character representation no longer renders or collides for those voxels.
8. Track lifetime and cleanup.

Avoid double representation: a voxel must not remain visible in the intact model while also appearing in debris.

## 3. Impulse model

Use contact geometry and attack motion to derive impulse direction. Consider:
- Blade velocity at contact.
- Contact point relative to component center of mass.
- Component mass.
- A bounded contribution from attack strength.
- Inherited character velocity.

Clamp extreme linear and angular velocities. Avoid random impulses as the primary model; optional small seeded variation may improve visual richness after the physical baseline works.

Test edge cases: low-speed contact, high-speed swing, contact near center of mass, contact far from center, simultaneous impacts, and fragments hitting one another.

## 4. Character support and locomotion

A voxel character is not just a pile of cubes. It needs a gameplay policy for:
- Which voxels define the core/root.
- Which regions support standing and movement.
- What happens when a foot/leg region is damaged.
- What happens when the torso is split.
- When the character becomes unable to fight.
- Whether a partially destroyed character can continue moving.
- How camera and weapon control behave after severe damage.

Do not infer death solely from “largest component detached” or “head voxel removed” unless the game design explicitly chooses that rule.

Create an explicit character state machine, for example:
`Alive -> Impaired -> Staggered -> Incapacitated -> Dead`
The exact states and transitions are design choices. Keep them independent of the voxel algorithm.

For the first destruction lab, character locomotion can be omitted. Test a stationary voxel mannequin first, then add a simple controller only after cutting and separation work.

## 5. Debris lifecycle and budgets

Define configurable budgets:
- Maximum active debris bodies per character.
- Maximum active debris bodies in the arena.
- Maximum debris lifetime.
- Distance at which collision/visual detail is reduced.
- Pool capacity.
- Cleanup rules for out-of-bounds debris.
- Maximum number of concurrent mesh/collision rebuilds.

Do not destroy debris immediately just to meet a budget if that visibly breaks the core fantasy. Prefer staged degradation:
1. Full detail near the fight.
2. Reduced collision or simplified representation after settling / moving away.
3. Pool or remove after a deliberate lifetime.

Measure the cost of each stage.

## 6. Physics stability

Test:
- Stacked debris.
- Debris trapped between arena surfaces.
- Many simultaneous impacts.
- Very small fragments.
- High-speed impulses.
- Character/debris collision.
- Reset while debris is active.
- Player leaving the area.
- Cleanup during respawn.

Use collision groups to avoid unnecessary self-collision if appropriate, but do not disable collisions that are essential to the experience. Check network ownership and security implications for unanchored assemblies.
