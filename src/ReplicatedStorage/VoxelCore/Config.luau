--!strict
-- All tunables for the feasibility lab. Every value is provisional.
return {
	-- Mannequin. Height stays 5.4 studs; resolution multiplies voxel density.
	BaseVoxelSize = 0.3, -- studs, at resolution 1
	Resolution = 1, -- 1 = 342 voxels, 2 = 2736, 3 = 9234
	VoxelDurability = 100, -- of flesh; armour has more (toughness of its paint). Blades destroy flesh they cross, blunt weapons take it away in parts

	-- Sword sweep
	SweepTickRate = 240, -- Hz; weapon path is sampled on this fixed clock, independent of frame rate
	RotationTolerance = 0.05, -- voxels; max blade-tip error from treating a substep as pure translation
	ContactEpsilon = 1e-3, -- voxels; overlap must exceed this, so exact face contact is a miss
	MaxSubstepsPerTick = 64,

	-- A blade against armour, by the amount met and not by single voxels: it runs past a stray one.
	BladeJam = 0.16, -- square studs of armour that hold a cut: 4 voxels of 0.2, never fewer than 2
	DangerCut = 0.1, -- seconds after which what a danger of the arena has touched of a body is taken, while it goes on in it
	BladeBite = 0.01, -- seconds in which the edge still cracks armour after it was held; it no longer reaches flesh

	-- Structure
	-- A one-voxel bridge snaps when the lighter side holds more than BridgeStrength / voxelSize voxels.
	BridgeStrength = 3.6, -- 12 voxels at 0.3 studs
	MaxBridgeSnapsPerCut = 12, -- a report says so when overloaded bridges were left standing

	-- Articulated characters
	WalkSpeed = 12, HopSpeed = 6, -- studs/s with two legs and with one
	PickupReach = 5, -- studs
	MaxStep = 0.1, -- seconds; a longer server hitch slows the fight instead of skipping through it

	-- Latency compensation, seconds
	MaxAdvance = 0.06, -- an attack starts up to this far into its windup
	MaxRewind = 0.15, -- targets are never tested further in the past than this
	ViewDelay = 0.07, -- how far behind clients draw other fighters

	-- Physics
	ImpulseTransfer = 0.8, -- share of the blade's velocity given to loose cubes
	MaxBladeSpeed = 90, -- studs/s used for impulses
	MaxFragments = 24, -- beyond this pieces are removed, crumbs first, then the oldest, never one made by the cut just resolved
	FragmentLifetime = 60, -- seconds
	ShatterPieces = 12, ShatterSpeed = 40, -- chunks of a body that bursts, and the most a chunk gets from it, studs/s
	-- Parts that the chunks of one body have together, and those of all bodies that burst within ShatterWindow seconds: each
	-- gets at most ShatterShare of what is left of that, so five in a row get 300, 240, 144, 86 and 52.
	ShatterParts = 300, ShatterPartsTogether = 900, ShatterShare = 0.4, ShatterWindow = 5,
	-- Parts of pieces and corpses that the server builds in a step (World options.spread), at 0.12 ms each: few in the step of the cut, which
	-- has the blow to work out as well, more in every further one that something waits, up to the most. A limb is there at once, a corpse
	-- of 230 parts after 7 steps, a burst of 300 after 8.
	BuildParts = 16, BuildMore = 8, BuildMost = 48,
	CrumbVoxels = 4, CrumbLifetime = 2.5, -- pieces this small are gone soon
	MaxDrops = 8, DropLifetime = 60, -- weapons lying around
	MaxLooseCubesPerCut = 12, -- destroyed voxels shown as loose cubes; the remainder is counted, not shown
	MaxLooseCubes = 48,
	LooseCubeLifetime = 4,
}
