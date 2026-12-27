--!strict
-- Body plan of the humanoid: what its parts are for and how much of them must survive. Boxes are cells at resolution 1,
-- min inclusive, max exclusive. These are places to look at, never places where the body is cut: a link breaks wherever
-- the damage made it weakest. All fractions are tuning values.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Integrity = require(script.Parent.Integrity)
local R = VoxelGrid.Region

local function box(x0: number, y0: number, z0: number, x1: number, y1: number, z1: number): Integrity.CellBox
	return { min = Vector3.new(x0, y0, z0), max = Vector3.new(x1, y1, z1) }
end

local CHEST = box(3, 11, 0, 8, 13, 3)
local PELVIS = box(3, 6, 0, 8, 8, 3)
local SKULL = box(3, 14, 0, 8, 18, 3)
local LIMB_LINK, LIMB_KEEP, TIP_KEEP = 1 / 3, 1 / 3, 0.5

local function limb(name: string, kind: Integrity.Kind, region: number, tip: Integrity.CellBox, anchor: Integrity.CellBox): Integrity.Part
	return { name = name, kind = kind, region = region, keep = LIMB_KEEP, tip = tip, tipKeep = TIP_KEEP, link = { from = tip, to = anchor, keep = LIMB_LINK } }
end

local plan: Integrity.Plan = {
	legsToWalk = 2, legsToLive = 1,
	parts = { -- vital parts first come, first reported: a split torso also loses the head or the legs
		{ name = "Torso", kind = "Vital", region = R.Torso, keep = 0.5, link = { from = CHEST, to = PELVIS, keep = 0.25 }, cause = "TorsoSplit" },
		{ name = "Head", kind = "Vital", region = R.Head, keep = 0.5, link = { from = SKULL, to = CHEST, keep = 1 / 3 }, cause = "HeadLost",
			whole = SKULL, split = "HeadSplit" },
		limb("LeftArm", "Arm", R.LeftArm, box(0, 6, 0, 2, 8, 3), CHEST),
		limb("RightArm", "Arm", R.RightArm, box(9, 6, 0, 11, 8, 3), CHEST),
		limb("LeftLeg", "Leg", R.LeftLeg, box(3, 0, 0, 5, 3, 3), PELVIS),
		limb("RightLeg", "Leg", R.RightLeg, box(6, 0, 0, 8, 3, 3), PELVIS),
	},
}
return plan
