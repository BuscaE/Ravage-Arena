local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local Kit = require(Core.Kit)
local Arena = require(game:GetService("ServerStorage").VoxelLab.Arena)
local MOVES = {
	{ "Longsword", "Slash" }, { "Longsword", "Backslash" }, { "Longsword", "Chop" },
	{ "Katana", "Kesa" }, { "Katana", "Rise" }, { "Katana", "Crosscut" },
	{ "Hammer", "Swing" }, { "Hammer", "Smash" },
}
local kits = {}
local function kit(name)
	kits[name] = kits[name] or Kit.get(name)
	return kits[name]
end
local function scene(defender, attacker, weapon, attackWeapon, distance)
	local folder = Instance.new("Folder"); folder.Parent = workspace
	local arena = Arena.new(folder, { looseCubes = false })
	local a = arena:spawn({ kit = kit(attacker), frame = CFrame.new(), weapon = attackWeapon })
	local v = arena:spawn({ kit = kit(defender), frame = CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi, 0), weapon = weapon })
	return arena, a, v
end
-- Cells the defender loses or has cracked against one swing, holding the one-button guard.
local function duel(defender, weapon, attackWeapon, move, distance, pitch)
	local arena, a, v = scene(defender, defender == "Brute" and "Raider" or defender, weapon, attackWeapon, distance)
	local lost = 0
	arena.listener = { damaged = function(f, cells) if f == v then lost += #cells end end }
	assert(arena:request(v, { kind = "GuardUp" }))
	for _ = 1, 20 do arena:step(1 / 60) end
	assert(arena:request(a, { kind = "Attack", move = move, pitch = pitch }))
	for _ = 1, 90 do
		for _, r in arena:step(1 / 60) do
			if r.structure == v.character.structure.id then lost += r.cracked end
		end
	end
	arena:clear()
	return lost
end

-- Clearance from the own body is a condition, not a score: see VoxelLab/GuardClearance.
local Clear = require(game:GetService("ServerStorage").VoxelLab.GuardClearance)
local PITCH_OF = { -0.6, -0.3, 0, 0.25, 0.5 }
local PARTNER = { Left = "Right", Right = "Left", LeftOff = "RightOff", RightOff = "LeftOff" }
local LOW = { -1.6, -0.5, -2.6, -1.55, 0.1 }
local HIGH = { 1.6, 1.35, 2.6, 1.55, 1.8 }
local GRAZE, HAFT = 0.09, 0.29 -- a little inside the limits of the test (0.1, 0.3)
local function clearance(weapon, line)
	local probes = {}
	for _, name in { "Player", "Raider", "Brute" } do
		table.insert(probes, Clear.new(name, weapon))
	end
	-- a line is read as it is by the right hand, and mirrored under its partner's name by the left
	local uses = { { "RightArm", line } }
	if weapon ~= "Hammer" then
		table.insert(uses, { "LeftArm", PARTNER[line] or line })
	end
	-- how far knot i is from being allowed; stops counting at `most`
	return function(i, most)
		local sum = 0
		for _, t in { 1, 0.66 } do
			for _, probe in probes do
				for _, use in uses do
					local d = probe.measure(use[2], PITCH_OF[i], use[1], t, if most == 0 then GRAZE else nil)
					-- the other arm is where the clips put it: measured by "clear", no condition here
					sum += math.max(0, d.core - GRAZE) + math.max(0, d.behind - GRAZE)
					if t == 1 then sum += math.max(0, d.offhand - HAFT) end
					if sum > most then return sum end
				end
			end
		end
		return sum
	end
end

local function optimize(knots, affected, score, rough, violation, budget)
	local random = Random.new(7)
	local function gauss() return math.sqrt(-2 * math.log(1 - random:NextNumber())) * math.cos(2 * math.pi * random:NextNumber()) end
	local function propose(i)
		local new = table.clone(knots[i])
		local kind = random:NextNumber()
		if kind < 0.15 then
			for p = 1, 5 do new[p] = random:NextNumber(LOW[p], HIGH[p]) end
		elseif kind < 0.23 and knots[i - 1] then
			new = table.clone(knots[i - 1])
		elseif kind < 0.31 and knots[i + 1] then
			new = table.clone(knots[i + 1])
		else
			local size = if kind < 0.65 then 0.45 else 0.12
			for p = 1, 5 do
				if random:NextNumber() < 0.6 then new[p] = math.clamp(new[p] + gauss() * size, LOW[p], HIGH[p]) end
			end
		end
		for p = 1, 5 do new[p] = math.round(new[p] * 100) / 100 end
		return new
	end
	local t0 = os.clock()
	-- A broad search per knot first: the best of the allowed poses, most of them near the one the table started with.
	-- Stopping is cheap to judge and clearance is not, so only a pose that would be an improvement is checked for it.
	local free, start = {}, {}
	for i = 1, 5 do start[i] = table.clone(knots[i]) end
	for n, i in { 3, 2, 4, 1, 5 } do
		local list, until_ = affected[i], t0 + budget * n / 5
		local best, found = -math.huge, nil :: { number }?
		local tries = 0
		while os.clock() < until_ or (not found and tries < 1500 and os.clock() < until_ + budget) do
			tries += 1
			local kind, new = random:NextNumber(), nil
			if kind < 0.45 then
				new = table.clone(start[i])
				local size = random:NextNumber(0.15, 0.9)
				for p = 1, 5 do new[p] = math.round(math.clamp(new[p] + gauss() * size, LOW[p], HIGH[p]) * 100) / 100 end
				knots[i] = new
			elseif kind < 0.7 and found then
				knots[i] = found
				new = propose(i)
			else
				new = {}
				for p = 1, 5 do new[p] = math.round(random:NextNumber(LOW[p], HIGH[p]) * 100) / 100 end
			end
			knots[i] = new
			local value = score(list) - 0.15 * rough(i)
			if value > best and violation(i, 0) == 0 then best, found = value, new end
		end
		free[i] = found ~= nil
		knots[i] = found or start[i]
		print("FEASIBLE", i, free[i], tries, best, #list, os.clock() - t0)
	end
	-- then stop as much as possible without giving that up
	local t1 = os.clock()
	while os.clock() - t1 < budget do
		for i = 1, 5 do
			local list = affected[i]
			if #list == 0 or not free[i] then continue end
			local best = score(list) - 0.15 * rough(i)
			for _ = 1, 25 do
				if os.clock() - t1 >= budget then break end
				local old = knots[i]
				knots[i] = propose(i)
				local value = score(list) - 0.15 * rough(i)
				if value >= best and violation(i, 0) == 0 then best = value else knots[i] = old end
			end
		end
		if not (free[1] or free[2] or free[3] or free[4] or free[5]) then break end
	end
	for i = 1, 5 do
		print("BLOCKED", i, violation(i, math.huge))
	end
end

-- For the search only: blades as thick segments and the swing sampled in advance, in plain numbers. What it finds is
-- proved with real duels ("duels", "left").
local function segment(cf, size)
	local half, radius
	if size.X >= size.Y and size.X >= size.Z then
		half, radius = Vector3.new(size.X / 2, 0, 0), (size.Y + size.Z) / 4
	elseif size.Z >= size.Y then
		half, radius = Vector3.new(0, 0, size.Z / 2), (size.X + size.Y) / 4
	else
		half, radius = Vector3.new(0, size.Y / 2, 0), (size.X + size.Z) / 4
	end
	local a, b = cf * -half, cf * half
	return a.X, a.Y, a.Z, b.X - a.X, b.Y - a.Y, b.Z - a.Z, radius
end

local function sampled(scene)
	local list = {}
	for _, seg in scene.segments do
		if seg.time > scene.body then break end
		local travel = 0
		for _, box in scene.boxes do
			local tip = box.offset * Vector3.new(0, 0, -box.size.Z / 2)
			travel = math.max(travel, (seg.to * tip - seg.from * tip).Magnitude)
		end
		local n = math.max(1, math.ceil(travel / 0.2))
		for k = 0, n do
			if seg.time + k / n * seg.dt <= scene.body then
				local pose = seg.from:Lerp(seg.to, k / n)
				for _, box in scene.boxes do
					for _, v in { segment(pose * box.offset, box.size) } do table.insert(list, v) end
				end
			end
		end
	end
	return list
end

-- squared distance between the segments p + s*d and q + t*e, s and t in 0..1
local function apart(px, py, pz, dx, dy, dz, qx, qy, qz, ex, ey, ez)
	local rx, ry, rz = px - qx, py - qy, pz - qz
	local a, e = dx * dx + dy * dy + dz * dz, ex * ex + ey * ey + ez * ez
	local b, c, f = dx * ex + dy * ey + dz * ez, dx * rx + dy * ry + dz * rz, ex * rx + ey * ry + ez * rz
	local denom = a * e - b * b
	local s = if denom > 1e-9 then math.clamp((b * f - c * e) / denom, 0, 1) else 0
	local t = (b * s + f) / e
	if t < 0 then
		t, s = 0, math.clamp(-c / a, 0, 1)
	elseif t > 1 then
		t, s = 1, math.clamp((b - c) / a, 0, 1)
	end
	local x, y, z = rx + dx * s - ex * t, ry + dy * s - ey * t, rz + dz * s - ez * t
	return x * x + y * y + z * z
end

-- the guard's segments for one grip, computed once however many scenes use it
local guardOf = setmetatable({}, { __mode = "k" })
local function guardSegments(boxes, grip)
	local guard = guardOf[grip]
	if not guard then
		guard = {}
		for _, box in boxes do
			table.insert(guard, { segment(grip * box.offset, box.size) })
		end
		guardOf[grip] = guard
	end
	return guard
end

-- does the guard, moved by (ox, oy, oz) to where this scene's defender stands, meet the swing before the body is touched?
local function stoppedBy(boxes, scene, grip, ox, oy, oz)
	local list = scene.samples
	if not list then
		list = sampled(scene)
		scene.samples = list
	end
	local guard = guardSegments(boxes, grip)
	local function meets(i, g)
		local reach = list[i + 6] + g[7]
		return apart(list[i] - ox, list[i + 1] - oy, list[i + 2] - oz, list[i + 3], list[i + 4], list[i + 5], g[1], g[2], g[3], g[4], g[5], g[6]) < reach * reach
	end
	local hot = scene.hot
	if hot and meets(hot[1], guard[hot[2]]) then return true end
	for i = 1, #list, 7 do
		for n, g in guard do
			if meets(i, g) then
				scene.hot = { i, n }
				return true
			end
		end
	end
	return false
end
