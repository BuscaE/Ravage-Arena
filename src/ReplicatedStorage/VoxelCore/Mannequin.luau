--!strict
-- Builds the humanoid test voxel model as ONE grid. Region labels are metadata only:
-- cutting, connectivity and physics never use them to decide what separates.
-- Faces -Z, so the character's right is +X.

local VoxelGrid = require(script.Parent.VoxelGrid)
local R = VoxelGrid.Region

-- Authored mask at resolution 1: min inclusive, max exclusive. Grid is 11 x 18 x 3.
-- One-cell gaps keep arms off the torso and legs apart, so limbs connect only at shoulder and hip.
local BOXES = {
	{ 3, 0, 5, 6, R.LeftLeg },
	{ 6, 0, 8, 6, R.RightLeg },
	{ 3, 6, 8, 13, R.Torso },
	{ 0, 6, 2, 13, R.LeftArm },
	{ 2, 11, 3, 13, R.LeftArm }, -- shoulder
	{ 9, 6, 11, 13, R.RightArm },
	{ 8, 11, 9, 13, R.RightArm }, -- shoulder
	{ 4, 13, 7, 14, R.Head }, -- neck
	{ 3, 14, 8, 18, R.Head },
}
local DEPTH = 3

local Mannequin = {}

function Mannequin.build(resolution: number, baseVoxelSize: number, durability: number): VoxelGrid.VoxelGrid
	assert(resolution >= 1 and resolution % 1 == 0, "resolution must be a positive integer")
	local s = resolution
	local grid = VoxelGrid.new(11 * s, 18 * s, DEPTH * s, baseVoxelSize / s)
	for _, b in BOXES do
		for z = 0, DEPTH * s - 1 do
			for y = b[2] * s, b[4] * s - 1 do
				for x = b[1] * s, b[3] * s - 1 do
					grid:fill(x, y, z, b[5], durability)
				end
			end
		end
	end
	return grid
end

return Mannequin
