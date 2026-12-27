--!strict
--!native
--!optimize 2
-- How far a guard pose goes into the body that holds it, measured on the posed bind cells of a kit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = ReplicatedStorage.VoxelCore
local VoxelGrid = require(Core.VoxelGrid)
local Weapons = require(Core.Weapons)
local Kit = require(Core.Kit)
local Pose = require(Core.Pose)
local Rig = require(Core.Rig)
local Config = require(Core.Config)
local Moves = require(Core.Anim.Moves)

local SPACING = 0.1 -- studs between sample points of a weapon
local REACH = 4 -- cells: depths are measured up to this far

export type Depths = {
	core: number, -- studs the weapon, hilt, hand or forearm is inside Head, Neck, Torso or Pelvis
	arm: number, -- the same inside the other arm (not for a weapon that arm holds)
	behind: number, -- studs the weapon passes behind the back, within the body's width
	offhand: number, -- studs from the free hand to where it may hold the haft; 0 for a one-handed weapon
}
export type Collect = (region: number, x: number, y: number, z: number) -> ()
export type Probe = {
	-- enough: stop looking once something is this deep (for a search that only wants to know whether it is too deep)
	-- collect: every body cell (with its region) and weapon sample (region 0) of the pose, for a picture
	measure: (line: string, pitch: number, hand: string, raised: number, enough: number?, collect: Collect?) -> Depths,
	-- From now on it walks: studs/s as the body sees it (X right, -Z forward), at this gait phase (radians). Zero: it stands.
	walk: (vel: Vector3, phase: number) -> (),
}

-- Points in one frame, three numbers each (Vector3 arithmetic is slow outside the engine and this runs millions of
-- times), and a ball around them.
type Cloud = { points: { number }, x: number, y: number, z: number, radius: number }
-- The cells one bone carries: the box around them (studs, rest space) and their centres by region.
type Carried = { bone: number, low: Vector3, high: Vector3, regions: { [number]: Cloud } }
-- What never changes about a kit, shared by the probes of all weapons.
type Body = {
	kit: Pose.Kit, rig: Rig.Rig, grid: VoxelGrid.VoxelGrid, center: CFrame,
	carried: { Carried },
	rim: { [number]: { number } }, -- by bone: first and last cell of each row of the trunk, enough for its extent any way
	most: { [number]: number }, -- by cell: no point in it is deeper than this
	near: { [number]: { number } }, -- by cell: low corners of the empty cells that can be the closest to a point in it
}

local GuardClearance = {}

local function cloud(points: { number }): Cloud
	local lx, ly, lz, hx, hy, hz = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
	for i = 1, #points, 3 do
		local x, y, z = points[i], points[i + 1], points[i + 2]
		lx, ly, lz = math.min(lx, x), math.min(ly, y), math.min(lz, z)
		hx, hy, hz = math.max(hx, x), math.max(hy, y), math.max(hz, z)
	end
	local cx, cy, cz, far = (lx + hx) / 2, (ly + hy) / 2, (lz + hz) / 2, 0
	for i = 1, #points, 3 do
		far = math.max(far, (points[i] - cx) ^ 2 + (points[i + 1] - cy) ^ 2 + (points[i + 2] - cz) ^ 2)
	end
	return { points = points, x = cx, y = cy, z = cz, radius = math.sqrt(far) }
end

local function push(list: { number }, p: Vector3)
	table.insert(list, p.X)
	table.insert(list, p.Y)
	table.insert(list, p.Z)
end

local function samples(weapon: string): { Cloud }
	local seen: { [Vector3]: boolean } = {}
	local clouds: { Cloud } = {}
	local function fill(cf: CFrame, size: Vector3)
		local points: { number } = {}
		local function steps(length: number): (number, number)
			local n = math.max(1, math.ceil(length / SPACING))
			return n, length / n
		end
		local nx, dx = steps(size.X)
		local ny, dy = steps(size.Y)
		local nz, dz = steps(size.Z)
		for i = 0, nx do
			for j = 0, ny do
				for k = 0, nz do
					local p = cf * Vector3.new(i * dx - size.X / 2, j * dy - size.Y / 2, k * dz - size.Z / 2)
					-- parts overlap: one point per half spacing is enough
					local key = p // (SPACING / 2)
					if not seen[key] then
						seen[key] = true
						push(points, p)
					end
				end
			end
		end
		if #points > 0 then
			table.insert(clouds, cloud(points))
		end
	end
	local w = Weapons.get(weapon)
	for _, box in Weapons.boxes(w, (w.guard :: Weapons.Guard).default) do
		fill(box.offset, box.size)
	end
	local model = require(Core.WeaponModels:FindFirstChild(weapon) :: ModuleScript) :: any
	for _, part in model.parts do
		local c: { number }, s: { number } = part.cf, part.size
		fill(CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12]), Vector3.new(s[1], s[2], s[3]))
	end
	return clouds
end

local bodies: { [string]: Body } = {}
local function bodyOf(name: string): Body
	if bodies[name] then
		return bodies[name]
	end
	local kit = Kit.get(name)
	local grid, rig = kit.build(1, Config.BaseVoxelSize, Config.VoxelDurability)
	local size = grid.voxelSize
	local carried: { Carried }, byBone: { [number]: Carried } = {}, {}
	for _, b in grid:boneBounds() do
		local c: Carried = {
			bone = b.bone, low = Vector3.new(b.x0, b.y0, b.z0) * size, high = Vector3.new(b.x1 + 1, b.y1 + 1, b.z1 + 1) * size, regions = {},
		}
		byBone[b.bone] = c
		table.insert(carried, c)
	end
	local points: { [number]: { [number]: { number } } } = {}
	local rows: { [number]: { [number]: { number } } } = {} -- by bone and row: its first and last cell
	for _, idx in grid:occupied() do
		local bone, region = buffer.readu8(grid.bone, idx), buffer.readu8(grid.region, idx)
		points[bone] = points[bone] or {}
		points[bone][region] = points[bone][region] or {}
		push(points[bone][region], grid:center(idx))
		if region == VoxelGrid.Region.Torso then
			rows[bone] = rows[bone] or {}
			local row = rows[bone][idx // grid.px]
			if row then
				row[2] = idx
			else
				rows[bone][idx // grid.px] = { idx, idx }
			end
		end
	end
	for bone, regions in points do
		for region, list in regions do
			byBone[bone].regions[region] = cloud(list)
		end
	end
	local rim: { [number]: { number } } = {}
	for bone, list in rows do
		rim[bone] = {}
		for _, row in list do
			push(rim[bone], grid:center(row[1]))
			push(rim[bone], grid:center(row[2]))
		end
	end
	local body: Body = {
		kit = kit, rig = rig, grid = grid, center = Pose.center(grid.sx, grid.sz, size), carried = carried, rim = rim,
		most = {}, near = {},
	}
	bodies[name] = body
	return body
end

-- The cells around a cell, nearest first: distance and offsets, four numbers each.
local around: { number } = {}
do
	local all: { { number } } = {}
	for dx = -REACH, REACH do
		for dy = -REACH, REACH do
			for dz = -REACH, REACH do
				table.insert(all, { math.sqrt(dx * dx + dy * dy + dz * dz), dx, dy, dz })
			end
		end
	end
	table.sort(all, function(a: { number }, b: { number })
		return a[1] < b[1]
	end)
	for _, e in all do
		table.move(e, 1, 4, #around + 1, around)
	end
end

-- Looks around a cell once: fills in `most` and `near`.
local function survey(body: Body, idx: number, x: number, y: number, z: number)
	local grid = body.grid
	local size, state = grid.voxelSize, grid.state
	local list: { number }, closest = {}, math.huge
	for i = 1, #around, 4 do
		local far = around[i]
		if far > closest + 1.8 then
			break
		end
		local cx, cy, cz = x + around[i + 1], y + around[i + 2], z + around[i + 3]
		if cx < 0 or cy < 0 or cz < 0 or cx >= grid.sx or cy >= grid.sy or cz >= grid.sz
			or buffer.readu8(state, (cx + 1) + grid.px * ((cy + 1) + grid.py * (cz + 1))) ~= 1 then
			closest = math.min(closest, far)
			table.insert(list, cx * size)
			table.insert(list, cy * size)
			table.insert(list, cz * size)
		end
	end
	body.most[idx], body.near[idx] = math.min(closest, REACH) * size, list
end

-- Distance from a point of the rest pose, inside cell idx, to the nearest place without body, or `worst` if that is less.
local function depth(body: Body, px: number, py: number, pz: number, idx: number, worst: number): number
	local size = body.grid.voxelSize
	local best, enough = (REACH * size) ^ 2, worst * worst
	local list = body.near[idx]
	for i = 1, #list, 3 do
		local lx, ly, lz = list[i], list[i + 1], list[i + 2]
		local mx = math.max(lx - px, 0, px - lx - size)
		local my = math.max(ly - py, 0, py - ly - size)
		local mz = math.max(lz - pz, 0, pz - lz - size)
		best = math.min(best, mx * mx + my * my + mz * mz)
		if best <= enough then
			return worst
		end
	end
	return math.sqrt(best)
end

-- How deep the deepest point of a cloud is inside the cells of one region that one bone carries, if deeper than `worst`.
-- to: from the cloud's frame into the bone's rest space.
local function deepest(body: Body, points: Cloud, to: CFrame, part: Carried, region: number, worst: number): number
	local grid = body.grid
	local size = grid.voxelSize
	local tx, ty, tz, a, b, c, d, e, f, g, h, i = to:GetComponents()
	local x, y, z = points.x, points.y, points.z
	local cx, cy, cz = tx + a * x + b * y + c * z, ty + d * x + e * y + f * z, tz + g * x + h * y + i * z
	local low, high = part.low, part.high
	local x0, y0, z0, x1, y1, z1 = low.X, low.Y, low.Z, high.X, high.Y, high.Z
	local ox, oy, oz = math.max(x0 - cx, 0, cx - x1), math.max(y0 - cy, 0, cy - y1), math.max(z0 - cz, 0, cz - z1)
	if ox * ox + oy * oy + oz * oz > points.radius ^ 2 then
		return worst
	end
	local list, state, bones, regions, px, py, bone = points.points, grid.state, grid.bone, grid.region, grid.px, grid.py, part.bone
	for n = 1, #list, 3 do
		x, y, z = list[n], list[n + 1], list[n + 2]
		local wx = tx + a * x + b * y + c * z
		if wx <= x0 or wx >= x1 then
			continue
		end
		local wy = ty + d * x + e * y + f * z
		if wy <= y0 or wy >= y1 then
			continue
		end
		local wz = tz + g * x + h * y + i * z
		if wz <= z0 or wz >= z1 then
			continue
		end
		local cellX, cellY, cellZ = wx // size, wy // size, wz // size
		local idx = (cellX + 1) + px * ((cellY + 1) + py * (cellZ + 1))
		if buffer.readu8(state, idx) == 1 and buffer.readu8(bones, idx) == bone and buffer.readu8(regions, idx) == region then
			if not body.most[idx] then
				survey(body, idx, cellX, cellY, cellZ)
			end
			if body.most[idx] > worst then
				worst = depth(body, wx, wy, wz, idx, worst)
			end
		end
	end
	return worst
end

function GuardClearance.new(kitName: string, weapon: string): Probe
	local body = bodyOf(kitName)
	local kit = body.kit
	local limbs = kit.limbs :: { [string]: Pose.Limb }
	local w = Weapons.get(weapon)
	local guard = w.guard :: Weapons.Guard
	local clouds = samples(weapon)
	local idle = Pose.rest(CFrame.identity, body.rig.supports)
	idle.time, idle.weapon = 0.5, weapon
	local function walk(vel: Vector3, phase: number)
		idle.vel, idle.phase, idle.walk = vel, phase, math.min(vel.Magnitude / 6, 1) -- as Pose.advance has it in the end
	end
	local REGION = VoxelGrid.Region :: { [string]: number }

	local function measure(line: string, pitch: number, hand: string, raised: number, enough: number?, collect: Collect?): Depths
		local state = table.clone(idle)
		state.hand = hand
		if hand == "LeftArm" then
			state.missing = { RightArm = true }
		end
		state.action = {
			id = 1, kind = "Guard" :: "Guard", weapon = weapon, move = line, limb = hand, pitch = pitch,
			startup = guard.raise, duration = math.huge,
		}
		state.actionT = raised * guard.raise
		local corner, poses, grips = Pose.solve(kit, body.rig, body.center, state)
		local function gripOf(name: string): CFrame
			local l = limbs[name]
			local tip = l.tip * (kit.unit or Config.BaseVoxelSize)
			return corner * poses[l.tail or l.lower] * CFrame.new(tip) * (grips :: { [string]: CFrame })[name]
		end
		local held, other = limbs[hand], if hand == "RightArm" then "LeftArm" else "RightArm"
		local grip = gripOf(hand)
		local twoHanded = w.hands == 2
		local arm: number? = if twoHanded or hand == "LeftArm" then nil else REGION[other]

		-- the weapon, and the forearm and hand that hold it
		local own: { { cloud: Cloud, at: CFrame } } = {}
		for _, points in clouds do
			table.insert(own, { cloud = points, at = grip })
		end
		for _, part in body.carried do
			local points = part.regions[REGION[hand]]
			if points and (part.bone == held.lower or part.bone == held.tail) then
				table.insert(own, { cloud = points, at = corner * poses[part.bone] })
			end
		end
		if collect then
			local function show(region: number, at: CFrame, points: { number })
				for i = 1, #points, 3 do
					local q = at * Vector3.new(points[i], points[i + 1], points[i + 2])
					collect(region, q.X, q.Y, q.Z)
				end
			end
			for _, part in body.carried do
				for region, points in part.regions do
					if region ~= REGION.RightArm or not state.missing.RightArm then
						show(region, corner * poses[part.bone], points.points)
					end
				end
			end
			for _, points in clouds do
				show(0, grip, points.points)
			end
		end

		-- how far the trunk extends
		local lowX, lowY, highX, highY, highZ = math.huge, math.huge, -math.huge, -math.huge, -math.huge
		for bone, points in body.rim do
			local tx, ty, tz, a, b, c, d, e, f, g, h, i = (corner * poses[bone]):GetComponents()
			for n = 1, #points, 3 do
				local x, y, z = points[n], points[n + 1], points[n + 2]
				local wx, wy, wz = tx + a * x + b * y + c * z, ty + d * x + e * y + f * z, tz + g * x + h * y + i * z
				lowX, lowY = math.min(lowX, wx), math.min(lowY, wy)
				highX, highY, highZ = math.max(highX, wx), math.max(highY, wy), math.max(highZ, wz)
			end
		end
		local worstCore, worstArm, behind = 0, 0, 0
		local gx, gy, gz, a, b, c, d, e, f, g, h, i = grip:GetComponents()
		for _, points in clouds do
			local list = points.points
			for n = 1, #list, 3 do
				local x, y, z = list[n], list[n + 1], list[n + 2]
				local wz = gz + g * x + h * y + i * z
				if wz > highZ + behind then
					local wx, wy = gx + a * x + b * y + c * z, gy + d * x + e * y + f * z
					if wx > lowX and wx < highX and wy > lowY and wy < highY + 1 then
						behind = wz - highZ
					end
				end
			end
		end

		local stop = enough or math.huge
		for _, part in body.carried do
			local from = (corner * poses[part.bone]):Inverse()
			for region in part.regions do
				local core = region == REGION.Head or region == REGION.Torso
				if not core and region ~= arm then
					continue
				end
				for _, piece in own do
					if worstCore > stop or worstArm > stop or behind > stop then
						break
					elseif core then
						worstCore = deepest(body, piece.cloud, from * piece.at, part, region, worstCore)
					else
						worstArm = deepest(body, piece.cloud, from * piece.at, part, region, worstArm)
					end
				end
			end
		end
		local offhand = 0
		if twoHanded and w.offhand then
			local at = grip:PointToObjectSpace(gripOf(other).Position)
			offhand = (at - Vector3.new(0, 0, math.clamp(at.Z, Moves.HAFT[1], Moves.HAFT[2]))).Magnitude
		end
		return { core = worstCore, arm = worstArm, behind = behind, offhand = offhand }
	end

	return { measure = measure, walk = walk }
end

return GuardClearance
