--!strict
-- All tunables for the feasibility lab. Every value is provisional.
return {
	-- Mannequin. Height stays 5.4 studs; resolution multiplies voxel density.
	BaseVoxelSize = 0.3, -- studs, at resolution 1
	Resolution = 1, -- 1 = 342 voxels, 2 = 2736, 3 = 9234
	VoxelDurability = 1,

	-- Sword sweep
	SweepTickRate = 240, -- Hz; weapon path is sampled on this fixed clock, independent of frame rate
	RotationTolerance = 0.05, -- voxels; max blade-tip error from treating a substep as pure translation
	ContactEpsilon = 1e-3, -- voxels; overlap must exceed this, so exact face contact is a miss
	MaxSubstepsPerTick = 64,

	-- Structure
	-- A one-voxel bridge snaps when the lighter side holds more than BridgeStrength / voxelSize voxels.
	BridgeStrength = 3.6, -- 12 voxels at 0.3 studs
	MaxBridgeSnapsPerCut = 4,

	-- Articulated characters
	GripIntegrity = 0.5, -- fraction of the hand's voxels needed to keep holding the sword

	-- Physics
	BladeMass = 2, -- effective striking mass, Roblox mass units
	ImpulseTransfer = 0.8, -- 0..1; 1 = fully inelastic hit. At 0.35 a severed head just settled back on the neck
	MaxBladeSpeed = 90, -- studs/s used for impulses
	MaxFragments = 24, -- oldest fragment is removed beyond this
	MaxLooseCubesPerCut = 12, -- destroyed voxels shown as loose cubes; the remainder is counted, not shown
	MaxLooseCubes = 48,
	LooseCubeLifetime = 4,
}
