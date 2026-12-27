--!strict
-- Turns a generated character module (Kits/*, format in docs/asset-contract.md) into a kit: voxels, bones, limbs and body
-- plan. Everything is read off the voxels, the bones and the anatomy they name (Anatomy/*), so a new character needs data
-- and no code, and a new kind of body one module that describes it.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Rig = require(script.Parent.Rig)
local Pose = require(script.Parent.Pose)
local Integrity = require(script.Parent.Integrity)
local BodyPlan = require(script.Parent.BodyPlan)
local Biped = require(script.Parent.Anim.Biped)
local Outline = require(script.Parent.Anim.Outline)
local Humanoid = require(script.Parent.Humanoid)
local Dress = require(script.Parent.Dress)

export type Data = {
	name: string, voxel: number, size: { number },
	anatomy: string?, -- a module of Anatomy; nil = Biped
	bones: { { any } }, -- name, parent, pivot in cells
	grips: { [string]: { number } },
	palette: { { any } }, flesh: number, -- r, g, b, material, toughness (1..255, default FLESH), name of a plate
	cells: string,
}
type Run = { count: number, bone: number, paint: number }

local FLESH = VoxelGrid.FLESH

-- Bodies of players. More than half of the rounds between two players ended with the first blow that landed, mostly a level cut that nobody
-- can answer in time (docs/combat-test-results.md): so what they cannot live without holds the first light cut (Integrity.holds).
local HOLDS: { [string]: boolean } = { Player = true }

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

local function fill(data: Data, runs: { Run }, look: VoxelGrid.Look, regions: { number }, durability: number): VoxelGrid.VoxelGrid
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
			local region = plate[run.paint] or regions[run.bone]
			for i = at, at + run.count - 1 do
				grid:fill(i % sx, i // sx % sy, i // (sx * sy), region, sound[run.paint], run.bone, run.paint)
			end
		end
		at += run.count
	end
	return grid
end

local function anatomyOf(name: string): BodyPlan.Anatomy
	local module = script.Parent.Anatomy:FindFirstChild(name)
	assert(module, `there is no anatomy {name}`)
	return (require :: any)(module)
end

-- What every character needs of its animator while nobody has written one for its anatomy: it stands in its rest pose.
local function still(limbs: { [string]: Pose.Limb }): Biped.Animator
	local grips: { [string]: CFrame } = {}
	for name in limbs do
		grips[name] = CFrame.identity
	end
	return {
		animate = function()
			return {}, nil, grips
		end,
		gait = nil, STRIDE = 6, shift = nil, fall = nil,
	}
end

function Kit.load(data: Data): Pose.Kit
	local anatomy = anatomyOf(data.anatomy or "Biped")
	local runs = decode(data)
	local palette = {}
	for i, p in data.palette do
		local toughness = toughnessOf(p)
		assert(toughness % 1 == 0 and toughness >= 1 and toughness <= 255, `{data.name}: toughness of paint {i}`)
		palette[i] = { color = Color3.fromRGB(p[1], p[2], p[3]), material = (Enum.Material :: any)[p[4]], plate = p[6] }
	end
	local look: VoxelGrid.Look = { palette = palette, flesh = data.flesh }
	local index: { [string]: number }, regions: { number } = {}, {}
	for i, b in data.bones do
		index[b[1]] = i
		regions[i] = assert(anatomy.regions[b[1]], `{data.name}: {anatomy.name} has no bone {b[1]}`)
	end
	-- Of the flesh: a shield says nothing about where its arm is.
	local bounds: { [number]: VoxelGrid.BoneBounds } = {}
	local whole = fill(data, runs, look, regions, 1)
	for _, b in whole:boneBounds(true) do
		bounds[b.bone] = b
	end
	local function boundsOf(bone: string): VoxelGrid.BoneBounds
		return assert(bounds[index[bone] or 0], `{data.name}: no cells on bone {bone}`)
	end

	-- What the parts are for. The boxes only say where to look; a link breaks wherever damage made it weakest.
	local function box(span: BodyPlan.Span): Integrity.CellBox
		local b = boundsOf(span.bone)
		local low, high = Vector3.new(b.x0, b.y0, b.z0), Vector3.new(b.x1 + 1, b.y1 + 1, b.z1 + 1)
		local axis = if span.along == "Z" then Vector3.zAxis else Vector3.yAxis
		local length = (high - low):Dot(axis)
		return {
			min = low + axis * math.floor(span.from * length),
			max = high - axis * (length - math.ceil(span.to * length)), bone = index[span.bone],
		}
	end
	local parts: { Integrity.Part } = {}
	for _, p in anatomy.parts do
		local link = p.link
		table.insert(parts, {
			name = p.name, kind = p.kind, region = p.region, keep = p.keep, cause = p.cause,
			tip = if p.tip then box(p.tip) else nil, tipKeep = p.tipKeep,
			whole = if p.whole then box(p.whole) else nil, split = p.split,
			link = if link then { from = box(link.from), to = box(link.to), keep = link.keep } else nil,
		})
	end
	for i, name in platesOf(data) do
		local plate: Integrity.Part = { name = name, kind = "Plate", region = VoxelGrid.PLATE - 1 + i, keep = anatomy.plateKeep }
		table.insert(parts, plate)
	end
	local walk, live = math.huge, math.huge
	for legs, gait in anatomy.gaits do
		live = math.min(live, legs)
		walk = if gait == "Normal" then math.min(walk, legs) else walk
	end
	local plan: Integrity.Plan = { parts = parts, legsToWalk = walk, legsToLive = live, gaits = anatomy.gaits }

	local bones: { Rig.Bone } = {}
	for i, b in data.bones do
		bones[i] = { name = b[1], parent = index[b[2]] or 0, pivot = vec(b, 3) * data.voxel }
	end
	local supports: { Rig.Support } = {}
	for _, list in { anatomy.feet, anatomy.rests or {} } do
		for _, bone in list do
			local b = boundsOf(bone)
			for _, x in { b.x0, b.x1 + 1 } do
				for _, z in { b.z0, b.z1 + 1 } do
					table.insert(supports, { bone = index[bone], point = Vector3.new(x, b.y0, z) * data.voxel })
				end
			end
		end
	end
	local rig = Rig.new(bones, supports)

	local limbs: { [string]: Pose.Limb } = {}
	for name, l in anatomy.limbs do
		local tip: Vector3
		if l.grip then
			tip = vec(assert(data.grips[l.grip], `{data.name}: no grip {l.grip}`), 1)
		else -- a foot strikes with the middle of its sole
			local b = boundsOf(l.tail :: string)
			tip = Vector3.new((b.x0 + b.x1 + 1) / 2, b.y0 + 0.5, data.bones[index[l.tail :: string]][5])
		end
		limbs[name] = {
			kind = l.kind, upper = index[l.upper], lower = index[l.lower], tail = if l.tail then index[l.tail] else nil, side = l.side,
			root = vec(data.bones[index[l.upper]], 3), mid = vec(data.bones[index[l.lower]], 3), tip = tip,
		}
	end

	local extents: { [string]: { min: Vector3, max: Vector3 } } = {} -- of the flesh of each bone at rest, studs
	for i, b in data.bones do
		local at = bounds[i]
		if at then
			extents[b[1]] = { min = Vector3.new(at.x0, at.y0, at.z0) * data.voxel, max = Vector3.new(at.x1 + 1, at.y1 + 1, at.z1 + 1) * data.voxel }
		end
	end

	local module = script.Parent.Anim:FindFirstChild(anatomy.animator)
	local animator: Biped.Animator = if module then (require :: any)(module).new({
		-- The clips of the bipeds were made for one set of movement values, whoever plays them.
		name = if anatomy.name == "Biped" then nil else data.name, rig = rig, limbs = limbs, unit = data.voxel, extents = extents,
		gaits = if anatomy.name == "Biped" then nil else anatomy.gaits,
		outline = Outline.of(whole, rig),
		shield = if table.find(platesOf(data), "Shield") then "LeftArm" else nil, -- always there, see docs/asset-contract
	}) else still(limbs)
	local head = boundsOf(anatomy.eyes)
	local function byBone(values: { [string]: number }?): { [number]: number }?
		if not values then
			return nil
		end
		local by = {}
		for bone, times in values do
			by[assert(index[bone], `{data.name} has no bone {bone}`)] = times
		end
		return by
	end
	return {
		name = data.name, unit = data.voxel, anatomy = anatomy.name,
		build = function(resolution: number, _base: number, durability: number)
			assert(resolution == 1, `{data.name} has one resolution`)
			return fill(data, runs, look, regions, durability), rig
		end,
		animate = animator.animate, gait = animator.gait, STRIDE = animator.STRIDE, shift = animator.shift, fall = animator.fall,
		beats = animator.beats, crash = animator.crash,
		limbs = limbs, body = plan, CORE_REGION = anatomy.core,
		radius = anatomy.radius, weight = anatomy.weight, eye = (head.y0 + head.y1 + 1) / 2 * data.voxel, natural = anatomy.natural,
		holds = HOLDS[data.name], clings = anatomy.clings, firm = byBone(anatomy.firm), dense = byBone(anatomy.dense),
	}
end

local loaded: { [string]: Pose.Kit } = { Humanoid = Humanoid :: any }

local function dataOf(folder: string, name: string): any
	local modules = script.Parent:FindFirstChild(folder)
	local module = modules and modules:FindFirstChild(name)
	return if module then (require :: any)(module) else nil
end

-- The kit in this skin (Looks/*); nil if there is no such skin for it.
local function worn(kit: Pose.Kit, skin: string): Pose.Kit?
	local key = `{kit.name}/{skin}`
	if not loaded[key] then
		local data = dataOf("Looks", skin)
		if not data or data.kit ~= kit.name then
			return nil
		end
		loaded[key] = Dress.wear(kit, data)
	end
	return loaded[key]
end

-- The kit of that name: one of the characters in Kits, or the block mannequin. skin: what it wears; one that nobody knows is
-- none.
function Kit.get(name: string, skin: string?): Pose.Kit
	local kit = loaded[name]
	if not kit then
		kit = Kit.load(assert(dataOf("Kits", name), `there is no kit {name}`))
		loaded[name] = kit
	end
	return if skin then worn(kit, skin) or kit else kit
end

-- What a skin hangs on whoever wears it.
function Kit.dress(skin: string): Dress.Dress?
	local data = dataOf("Looks", skin)
	return if data then Kit.get(data.kit, skin).dress else nil
end

return Kit
