--!strict
-- Turns a generated character module (Kits/*, format in docs/asset-contract.md) into a kit: voxels, bones, limbs and body
-- plan of a biped. Everything is read off the voxels and bones, so a new character needs data and no code.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Rig = require(script.Parent.Rig)
local Pose = require(script.Parent.Pose)
local Integrity = require(script.Parent.Integrity)
local Biped = require(script.Parent.Anim.Biped)
local Humanoid = require(script.Parent.Humanoid)

export type Data = {
	name: string, voxel: number, size: { number },
	bones: { { any } }, -- name, parent, pivot in cells
	grips: { [string]: { number } },
	palette: { { any } }, flesh: number, -- r, g, b, material, toughness (1..255, default FLESH), name of a plate
	cells: string,
}
type Run = { count: number, bone: number, paint: number }

local R = VoxelGrid.Region
local REGIONS: { [string]: number } = {
	Head = R.Head, Neck = R.Head, Torso = R.Torso, Pelvis = R.Torso,
	LeftUpperArm = R.LeftArm, LeftForearm = R.LeftArm, LeftHand = R.LeftArm,
	RightUpperArm = R.RightArm, RightForearm = R.RightArm, RightHand = R.RightArm,
	LeftThigh = R.LeftLeg, LeftShin = R.LeftLeg, LeftFoot = R.LeftLeg,
	RightThigh = R.RightLeg, RightShin = R.RightLeg, RightFoot = R.RightLeg,
}
local LINK_KEEP, LIMB_KEEP, TIP_KEEP = 1 / 3, 1 / 3, 0.4 -- shares that must remain, as for the first humanoid
local PLATE_KEEP = 0.4

local FLESH = VoxelGrid.FLESH

local Kit = {}

local function vec(list: { any }, first: number): Vector3
	return Vector3.new(list[first], list[first + 1], list[first + 2])
end

local function toughnessOf(entry: { any }): number
	return entry[5] or FLESH
end

local function decode(data: Data): { Run }
	local runs: { Run } = {}
	local cells = 0
	for count, bone, paint in string.gmatch(data.cells, "(%d+) (%d+) (%d+)") do
		local run = { count = tonumber(count) :: number, bone = tonumber(bone) :: number, paint = tonumber(paint) :: number }
		assert(run.bone <= #data.bones and run.paint <= #data.palette and (run.bone == 0) == (run.paint == 0), `{data.name}: bad run`)
		cells += run.count
		table.insert(runs, run)
	end
	assert(cells == data.size[1] * data.size[2] * data.size[3], `{data.name}: {cells} cells do not fill the grid`)
	return runs
end

-- Plates in the order in which the palette names them; each has a region of its own.
local function platesOf(data: Data): { string }
	local names: { string } = {}
	for _, p in data.palette do
		if p[6] and not table.find(names, p[6]) then
			table.insert(names, p[6])
		end
	end
	return names
end

local function fill(data: Data, runs: { Run }, look: VoxelGrid.Look, durability: number): VoxelGrid.VoxelGrid
	local sx, sy, sz = data.size[1], data.size[2], data.size[3]
	local grid = VoxelGrid.new(sx, sy, sz, data.voxel)
	grid.look = look
	-- A sound voxel of a tougher paint has that much more to lose.
	local sound: { number }, plate: { [number]: number } = {}, {}
	local plates = platesOf(data)
	for i, p in data.palette do
		sound[i] = math.clamp(math.round(durability * toughnessOf(p) / FLESH), 1, 255)
		plate[i] = if p[6] then VoxelGrid.PLATE - 1 + table.find(plates, p[6]) :: number else nil :: any
	end
	local at = 0
	for _, run in runs do
		if run.bone > 0 then
			local region = plate[run.paint] or REGIONS[data.bones[run.bone][1]]
			for i = at, at + run.count - 1 do
				grid:fill(i % sx, i // sx % sy, i // (sx * sy), region, sound[run.paint], run.bone, run.paint)
			end
		end
		at += run.count
	end
	return grid
end

-- What the parts are for. The boxes only say where to look; a link breaks wherever damage made it weakest.
local function plan(bounds: { [number]: VoxelGrid.BoneBounds }, index: { [string]: number }): Integrity.Plan
	-- Cells of a bone between two fractions of its height.
	local function part(bone: string, from: number, to: number): Integrity.CellBox
		local b = bounds[index[bone]]
		local height = b.y1 + 1 - b.y0
		return {
			min = Vector3.new(b.x0, b.y0 + math.floor(from * height), b.z0),
			max = Vector3.new(b.x1 + 1, b.y0 + math.ceil(to * height), b.z1 + 1), bone = index[bone],
		}
	end
	local chest, hips = part("Torso", 0.6, 1), part("Pelvis", 0, 0.5)
	local function limb(name: string, kind: Integrity.Kind, region: number, tip: string, anchor: Integrity.CellBox): Integrity.Part
		local box = part(tip, 0, 1)
		return { name = name, kind = kind, region = region, keep = LIMB_KEEP, tip = box, tipKeep = TIP_KEEP, link = { from = box, to = anchor, keep = LINK_KEEP } }
	end
	return {
		legsToWalk = 2, legsToLive = 1,
		parts = {
			{ name = "Torso", kind = "Vital", region = R.Torso, keep = 0.5, link = { from = chest, to = hips, keep = 0.25 }, cause = "TorsoSplit" },
			{ name = "Head", kind = "Vital", region = R.Head, keep = 0.5, link = { from = part("Head", 0.4, 1), to = chest, keep = LINK_KEEP }, cause = "HeadLost" },
			limb("LeftArm", "Arm", R.LeftArm, "LeftHand", chest), limb("RightArm", "Arm", R.RightArm, "RightHand", chest),
			limb("LeftLeg", "Leg", R.LeftLeg, "LeftFoot", hips), limb("RightLeg", "Leg", R.RightLeg, "RightFoot", hips),
		},
	}
end

function Kit.load(data: Data): Pose.Kit
	local runs = decode(data)
	local palette = {}
	for i, p in data.palette do
		local toughness = toughnessOf(p)
		assert(toughness % 1 == 0 and toughness >= 1 and toughness <= 255, `{data.name}: toughness of paint {i}`)
		palette[i] = { color = Color3.fromRGB(p[1], p[2], p[3]), material = (Enum.Material :: any)[p[4]], plate = p[6] }
	end
	local look: VoxelGrid.Look = { palette = palette, flesh = data.flesh }
	local index: { [string]: number } = {}
	for i, b in data.bones do
		index[b[1]] = i
	end
	local bounds: { [number]: VoxelGrid.BoneBounds } = {}
	-- Of the flesh: a shield says nothing about where its arm is.
	for _, b in fill(data, runs, look, 1):boneBounds(true) do
		bounds[b.bone] = b
	end
	local body = plan(bounds, index)
	for i, name in platesOf(data) do
		local part: Integrity.Part = { name = name, kind = "Plate", region = VoxelGrid.PLATE - 1 + i, keep = PLATE_KEEP }
		table.insert(body.parts, part)
	end

	local bones: { Rig.Bone } = {}
	for i, b in data.bones do
		bones[i] = { name = b[1], parent = index[b[2]] or 0, pivot = vec(b, 3) * data.voxel }
	end
	local supports: { Rig.Support } = {}
	for _, foot in { "LeftFoot", "RightFoot" } do
		local b = bounds[index[foot]]
		for _, x in { b.x0, b.x1 + 1 } do
			for _, z in { b.z0, b.z1 + 1 } do
				table.insert(supports, { bone = index[foot], point = Vector3.new(x, b.y0, z) * data.voxel })
			end
		end
	end
	local rig = Rig.new(bones, supports)

	local limbs: { [string]: Pose.Limb } = {}
	for side, sign in { Right = 1, Left = -1 } :: { [string]: number } do
		for _, arm in { true, false } do
			local name = if arm then "Arm" else "Leg"
			local upper, lower, tail = index[side .. if arm then "UpperArm" else "Thigh"], index[side .. if arm then "Forearm" else "Shin"], index[side .. if arm then "Hand" else "Foot"]
			local b = bounds[tail]
			limbs[side .. name] = {
				kind = name :: any, upper = upper, lower = lower, tail = tail, side = sign,
				root = vec(data.bones[upper], 3), mid = vec(data.bones[lower], 3),
				-- a foot strikes with the middle of its sole
				tip = if arm then vec(data.grips[side .. "Hand"], 1) else Vector3.new((b.x0 + b.x1 + 1) / 2, b.y0 + 0.5, data.bones[tail][5]),
			}
		end
	end

	local animator = Biped.new({ rig = rig, limbs = limbs, unit = data.voxel })
	return {
		name = data.name, unit = data.voxel,
		build = function(resolution: number, _base: number, durability: number)
			assert(resolution == 1, `{data.name} has one resolution`)
			return fill(data, runs, look, durability), rig
		end,
		animate = animator.animate, gait = animator.gait, STRIDE = animator.STRIDE, shift = animator.shift, fall = animator.fall,
		limbs = limbs, body = body, CORE_REGION = R.Torso,
	}
end

local loaded: { [string]: Pose.Kit } = { Humanoid = Humanoid :: any }

-- The kit of that name: one of the characters in Kits, or the block mannequin.
function Kit.get(name: string): Pose.Kit
	local kit = loaded[name]
	if not kit then
		local folder = script.Parent:FindFirstChild("Kits")
		local module = folder and folder:FindFirstChild(name)
		assert(module, `there is no kit {name}`)
		kit = Kit.load((require :: any)(module))
		loaded[name] = kit
	end
	return kit
end

return Kit
