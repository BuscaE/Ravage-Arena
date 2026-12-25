# Body Status and Capability Contract

The body evaluator should publish one versioned result. Suggested conceptual shape:

```lua
export type LocomotionMode = "Normal" | "Hop" | "Dead"

export type BodyStatus = {
    VoxelRevision: number,
    IsAlive: boolean,
    DeathReason: string?,
    HeadFunctional: boolean,
    TorsoFunctional: boolean,
    LeftArmFunctional: boolean,
    RightArmFunctional: boolean,
    LeftLegFunctional: boolean,
    RightLegFunctional: boolean,
    CanUseTwoHandedWeapons: boolean,
    CanUseOneHandedWeaponLeft: boolean,
    CanUseOneHandedWeaponRight: boolean,
    CanKick: boolean,
    LocomotionMode: LocomotionMode,
}
```

This is an interface sketch, not a requirement to use these exact names.

## Derivation

- `CanUseTwoHandedWeapons`: character alive and both arms functional.
- `CanUseOneHandedWeaponLeft`: character alive and left arm functional.
- `CanUseOneHandedWeaponRight`: character alive and right arm functional.
- `CanKick`: character alive. Current design keeps kicking available even if both arms are lost.
- `LocomotionMode`: `Normal` for two functional legs; `Hop` for one; `Dead` for zero or any other fatal condition.

The project may later refine one-handed weapon support, but must not change the required survival rules without explicit design approval.

## Weapon requirement model

Weapon data declares required capability rather than embedding limb checks in weapon scripts. Example:

```lua
RequiredCapability = "TwoHands"
```

The weapon system asks the capability evaluator whether the current status permits the action.
