--!strict
--!native
--!optimize 2
-- Generic skeleton: any number of bones, any anatomy. Produces poses and nothing else. It cannot damage, connect or
-- separate voxels, and no other module asks it whether something is attached.

local VoxelGrid = require(script.Parent.VoxelGrid)

export type Bone = {
	name: string,
	parent: number, -- index of an earlier bone, 0 for a root
	pivot: Vector3, -- joint position in rest space, studs from the grid's minimum corner
}
export type Support = { bone: number, point: Vector3 } -- rest-space point that may touch the ground
export type Rig = { bones: { Bone }, index: { [string]: number }, supports: { Support } }
export type Poses = { [number]: CFrame }

local Rig = {}

function Rig.new(bones: { Bone }, supports: { Support }): Rig
	assert(#bones >= 1 and #bones <= 255, "a rig has 1 to 255 bones")
	local index = {}
	for i, b in bones do
		assert(b.parent >= 0 and b.parent < i, `bone {b.name}: parent must come first`)
		assert(not index[b.name], `duplicate bone {b.name}`)
		index[b.name] = i
	end
	return { bones = bones, index = index, supports = supports }
end

-- Gives every voxel exactly one bone. An importer would pass the bone with the highest skin weight at the voxel.
function Rig.bind(rig: Rig, grid: VoxelGrid.VoxelGrid, boneAt: (x: number, y: number, z: number) -> number)
	for _, idx in grid:occupied() do
		local bone = boneAt(grid:coords(idx))
		assert(rig.bones[bone], "voxel bound to a missing bone")
		buffer.writeu8(grid.bone, idx, bone)
	end
end

-- How far any voxel can get from the vertical line through `middle`, whatever the joints do: bone lengths added up along
-- each chain. Holds as long as the joints only turn.
function Rig.reach(rig: Rig, bounds: { VoxelGrid.BoneBounds }, voxelSize: number, middle: Vector3): number
	local flat = Vector3.new(1, 0, 1)
	local chain: { number } = {} -- from the middle to each bone's pivot
	for i, b in rig.bones do
		chain[i] = if b.parent > 0 then chain[b.parent] + (b.pivot - rig.bones[b.parent].pivot).Magnitude
			else ((b.pivot - middle) * flat).Magnitude
	end
	local most = 0
	for _, box in bounds do
		local lo, hi = Vector3.new(box.x0, box.y0, box.z0) * voxelSize, Vector3.new(box.x1 + 1, box.y1 + 1, box.z1 + 1) * voxelSize
		local pivot = rig.bones[box.bone].pivot
		most = math.max(most, chain[box.bone] + (lo - pivot):Abs():Max((hi - pivot):Abs()).Magnitude)
	end
	return most
end

-- locals: rotation of each bone about its own pivot, relative to its parent; missing = rest. A kit that also shifts bones
-- must say by how much in `shift`, or sweeps will miss what sticks out.
-- Result maps rest space to structure space per bone, so a voxel's posed centre is poses[bone] * grid:center(idx).
function Rig.solve(rig: Rig, locals: Poses): Poses
	local poses: Poses = table.create(#rig.bones, CFrame.identity)
	for i, b in rig.bones do
		local parent = if b.parent > 0 then poses[b.parent] else CFrame.identity
		local l = locals[i]
		poses[i] = if l then parent * CFrame.new(b.pivot) * l * CFrame.new(-b.pivot) else parent
	end
	return poses
end

return Rig
