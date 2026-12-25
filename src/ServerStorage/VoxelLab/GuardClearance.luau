--!strict
-- How far a guard pose goes into the body that holds it, measured on the posed bind cells of a kit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = ReplicatedStorage.VoxelCore
local VoxelGrid = require(Core.VoxelGrid)
local Weapons = require(Core.Weapons)
local Kit = require(Core.Kit)
local Arena = require(script.Parent.Arena)

local SPACING = 0.1 -- studs between sample points of a weapon
local REACH = 4 -- cells: depths are measured up to this far

export type Depths = {
	core: number, -- studs the weapon, hilt, hand or forearm is inside Head, Neck, Torso or Pelvis
	arm: number, -- the same inside the other arm (not for a weapon that arm holds)
	behind: number, -- studs the weapon passes behind the back, within the body's width
	offhand: number, -- studs from the free hand to its grip on the haft; 0 for a one-handed weapon
}
export type Collect = (region: number, x: number, y: number, z: number) -> ()
export type Probe = {
	-- enough: stop looking once something is this deep (for a search that only wants to know whether it is too deep)
	-- collect: every body cell (with its region) and weapon sample (region 0) of the pose, for a picture
	measure: (line: string, pitch: number, hand: string, raised: number, enough: number?, collect: Collect?) -> Depths,
	close: () -> (),
}

local GuardClearance = {}

local function samples(weapon: string): { number }
	local points: { Vector3 } = {}
	local function fill(cf: CFrame, size: Vector3)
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
					table.insert(points, cf * Vector3.new(i * dx - size.X / 2, j * dy - size.Y / 2, k * dz - size.Z / 2))
				end
			end
		end
	end
	for _, box in Weapons.get(weapon).boxes do
		fill(box.offset, box.size)
	end
	local model = require(Core.WeaponModels:FindFirstChild(weapon) :: ModuleScript) :: any
	for _, part in model.parts do
		fill(CFrame.new(table.unpack(part.cf)), Vector3.new(table.unpack(part.size)))
	end
	-- parts overlap: one point per half spacing is enough
	local seen, unique = {}, {}
	for _, p in points do
		local key = p // (SPACING / 2)
		if not seen[key] then
			seen[key] = true
			table.insert(unique, p.X)
			table.insert(unique, p.Y)
			table.insert(unique, p.Z)
		end
	end
	return unique
end

function GuardClearance.new(kitName: string, weapon: string): Probe
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local arena = Arena.new(folder, { looseCubes = false })
	local kit = Kit.get(kitName)
	local fighter = arena:spawn({ kit = kit, frame = CFrame.new(), weapon = weapon })
	for _ = 1, 30 do
		arena:step(1 / 60)
	end
	local c = fighter.character
	local grid = c.structure.grid
	local size = grid.voxelSize
	local idle = c.now
	local w = Weapons.get(weapon)
	local points = samples(weapon)
	local cells = grid:occupied()

	-- Vector3 arithmetic is slow outside the engine and this runs millions of times, so the inner loop is on numbers.
	-- per cell: x, y, z of the low corners of the empty cells near enough to be the closest to a point in it
	local near: { [number]: { number } } = {}
	local function empties(idx: number, x: number, y: number, z: number): { number }
		local found = near[idx]
		if found then
			return found
		end
		local all, closest = {}, math.huge
		for dx = -REACH, REACH do
			for dy = -REACH, REACH do
				for dz = -REACH, REACH do
					local i, j, k = x + dx, y + dy, z + dz
					if not grid:inBounds(i, j, k) or not grid:isOccupied(grid:index(i, j, k)) then
						local far = math.sqrt(dx * dx + dy * dy + dz * dz)
						closest = math.min(closest, far)
						table.insert(all, { far, i * size, j * size, k * size })
					end
				end
			end
		end
		local list: { number } = {}
		for _, e in all do
			if e[1] <= closest + 1.8 then
				table.insert(list, e[2])
				table.insert(list, e[3])
				table.insert(list, e[4])
			end
		end
		near[idx] = list
		return list
	end
	-- distance from a point of the bind pose to the nearest place without body
	local function depth(px: number, py: number, pz: number, idx: number, x: number, y: number, z: number): number
		local best = (REACH * size) ^ 2
		local list = empties(idx, x, y, z)
		for i = 1, #list, 3 do
			local lx, ly, lz = list[i], list[i + 1], list[i + 2]
			local mx = math.max(lx - px, 0, px - lx - size)
			local my = math.max(ly - py, 0, py - ly - size)
			local mz = math.max(lz - pz, 0, pz - lz - size)
			best = math.min(best, mx * mx + my * my + mz * mz)
		end
		return math.sqrt(best)
	end

	local function measure(line: string, pitch: number, hand: string, raised: number, enough: number?, collect: Collect?): Depths
		local state = table.clone(idle)
		local other = if hand == "RightArm" then "LeftArm" else "RightArm"
		if hand == "LeftArm" then
			state.hand, state.missing = hand, { RightArm = true }
		end
		local guard = w.guard :: Weapons.Guard
		state.action = {
			id = 1, kind = "Guard" :: "Guard", weapon = weapon, move = line, limb = hand, pitch = pitch,
			startup = guard.raise, duration = math.huge,
		}
		state.actionT = raised * guard.raise
		c.prev, c.now, c.solvedNow = state, state, nil
		local at = c:poseAt(1)
		local grip = c:gripAt(1, hand)

		local twoHanded = w.hands == 2
		local regions = VoxelGrid.Region :: any
		local core = { [regions.Head] = true, [regions.Torso] = true }
		local arm = if twoHanded or (hand == "LeftArm") then nil else regions[other]
		local limbs = c.kit.limbs :: any
		local held = limbs[hand]

		local bones: { [number]: CFrame } = {}
		local own: { Vector3 } = {}
		local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, idx in cells do
			local region, bone = buffer.readu8(grid.region, idx), buffer.readu8(grid.bone, idx)
			local pose = bones[bone]
			if not pose then
				pose = if at.poses[bone] then at.corner * at.poses[bone] else at.corner
				bones[bone] = pose
			end
			if collect and not state.missing[if region == regions.RightArm then "RightArm" else ""] then
				local q = pose * grid:center(idx)
				collect(region, q.X, q.Y, q.Z)
			end
			if region == regions[hand] and (bone == held.lower or bone == held.tail) then
				table.insert(own, pose * grid:center(idx))
			elseif region == regions.Torso then
				local p = state.frame:PointToObjectSpace(pose * grid:center(idx))
				low, high = low:Min(p), high:Max(p)
			end
		end

		local inverse: { { number } } = {}
		for bone, pose in bones do
			table.insert(inverse, { bone, pose:Inverse():GetComponents() })
		end
		local worstCore, worstArm = 0, 0
		local function probe(wx: number, wy: number, wz: number)
			for _, m in inverse do
				local px = m[2] + m[5] * wx + m[6] * wy + m[7] * wz
				local py = m[3] + m[8] * wx + m[9] * wy + m[10] * wz
				local pz = m[4] + m[11] * wx + m[12] * wy + m[13] * wz
				local x, y, z = px // size, py // size, pz // size
				if x < 0 or y < 0 or z < 0 or x >= grid.sx or y >= grid.sy or z >= grid.sz then
					continue
				end
				local idx = (x + 1) + grid.px * ((y + 1) + grid.py * (z + 1))
				if buffer.readu8(grid.state, idx) ~= 1 or buffer.readu8(grid.bone, idx) ~= m[1] then
					continue
				end
				local region = buffer.readu8(grid.region, idx)
				if core[region] then
					worstCore = math.max(worstCore, depth(px, py, pz, idx, x, y, z))
				elseif region == arm then
					worstArm = math.max(worstArm, depth(px, py, pz, idx, x, y, z))
				end
			end
		end
		local gx, gy, gz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = grip:GetComponents()
		local fx, fy, fz, f00, f01, f02, f10, f11, f12, f20, f21, f22 = state.frame:GetComponents()
		local behind = 0
		local stop = enough or math.huge
		for i = 1, #points, 3 do
			if worstCore > stop or worstArm > stop or behind > stop then
				break
			end
			local x, y, z = points[i], points[i + 1], points[i + 2]
			local wx = gx + r00 * x + r01 * y + r02 * z
			local wy = gy + r10 * x + r11 * y + r12 * z
			local wz = gz + r20 * x + r21 * y + r22 * z
			probe(wx, wy, wz)
			if collect then collect(0, wx, wy, wz) end
			local dx, dy, dz = wx - fx, wy - fy, wz - fz
			local lx = f00 * dx + f10 * dy + f20 * dz
			local ly = f01 * dx + f11 * dy + f21 * dz
			local lz = f02 * dx + f12 * dy + f22 * dz
			if lx > low.X and lx < high.X and ly > low.Y and ly < high.Y + 1 then
				behind = math.max(behind, lz - high.Z)
			end
		end
		for _, world in own do
			probe(world.X, world.Y, world.Z)
		end
		local offhand = 0
		if twoHanded and w.offhand then
			offhand = (c:gripAt(1, other).Position - grip * Vector3.new(0, 0, w.offhand)).Magnitude
		end
		return { core = worstCore, arm = worstArm, behind = behind, offhand = offhand }
	end

	return {
		measure = measure,
		close = function()
			arena:clear()
			folder:Destroy()
		end,
	}
end

return GuardClearance
