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
local LOW = { -2.0, -1.0, -2.6, -1.55, 0.1 }
local HIGH = { 1.6, 1.35, 2.6, 1.55, 1.8 }
local GRAZE, HAFT = 0.09, 0.29 -- a little inside the limits of the test (0.1, 0.3)
local WALKS = {}
local PACE = 13 * (0.65 - 0.25 * (Weapons.get("@W@").heft or 0.5)) -- a little more than Locomotion.combat leaves a guard
for _, vel in { Vector3.new(0, 0, -PACE), Vector3.new(PACE, 0, 0), Vector3.new(-PACE, 0, 0) } do
	for i = 0, 3 do table.insert(WALKS, { vel, i * math.pi / 2 }) end
end
local function clearance(weapon, line)
	local probes = {}
	local bodies = { "Player", "Raider", "Brute" }
	if weapon == "TwinBlades" then table.insert(bodies, "Assassin") end
	for _, name in bodies do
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
		if i == 3 then -- and on the move, level: ahead and to both sides, at the worst moments of the stride
			for _, probe in probes do
				for _, use in uses do
					for _, step in WALKS do
						probe.walk(step[1], step[2])
						local d = probe.measure(use[2], 0, use[1], 1, if most == 0 then GRAZE else nil)
						sum += math.max(0, d.core - GRAZE) + math.max(0, d.behind - GRAZE)
						if sum > most then break end
					end
					probe.walk(Vector3.zero, 0)
					if sum > most then return sum end
				end
			end
		end
		return sum
	end
end

-- Stops as many of the recorded blows as it can with poses that keep clear of the body, stay near `shape` (what the guard
-- should look like: one pose per knot) and change little from one knot to the next.
local ROUNDS = 25
local FAR, ROUGH = @F@, 0.02 -- share of the blows a squared radian away from the shape, or between two knots, has to be worth
local function optimize(knots, affected, score, rough, violation, budget, shape)
	if budget == 0 then return end -- the table as it is, only judged
	local random = Random.new(7)
	local function gauss() return math.sqrt(-2 * math.log(1 - random:NextNumber())) * math.cos(2 * math.pi * random:NextNumber()) end
	local function near(from, size, share)
		local new = table.clone(from)
		for p = 1, 5 do
			if random:NextNumber() < share then new[p] = math.round(math.clamp(new[p] + gauss() * size, LOW[p], HIGH[p]) * 100) / 100 end
		end
		return new
	end
	local function worth(i)
		local far = 0
		for p = 1, 5 do far += (knots[i][p] - shape[i][p]) ^ 2 end
		return score(affected[i]) - (FAR * far + ROUGH * rough(i)) * #affected[i]
	end
	for i = 1, 5 do
		table.move(shape[i], 1, 5, 1, knots[i])
	end
	local free, best = {}, {}
	for i = 1, 5 do
		free[i] = violation(i, 0) == 0
		print("SHAPE", i, score(affected[i]), #affected[i], "too deep by", violation(i, math.huge))
	end
	-- Stopping is cheap to judge and clearance is not, so only a pose that would be an improvement is checked for it.
	local t0, round = os.clock(), 0
	-- counted, not timed: a busy computer must not make a worse table. `budget` seconds are the least it gets.
	while round < ROUNDS or os.clock() - t0 < budget do
		if os.clock() - t0 > 8 * budget then break end
		round += 1
		local heat = math.max(0.15, 1 - round / (0.7 * ROUNDS)) -- wide steps first
		for _, i in { 3, 2, 4, 1, 5 } do
			best[i] = if free[i] then worth(i) else -math.huge
			for _ = 1, 30 do
				local old = knots[i]
				local kind = random:NextNumber()
				knots[i] = if kind < 0.1 and knots[i - 1] then near(knots[i - 1], 0.1, 0.6)
					elseif kind < 0.2 and knots[i + 1] then near(knots[i + 1], 0.1, 0.6)
					elseif kind < 0.35 then near(shape[i], 0.6 * heat, 1)
					else near(old, random:NextNumber(0.05, 0.6) * heat, 0.6)
				local value = worth(i)
				if value > best[i] and violation(i, 0) == 0 then
					best[i], free[i] = value, true
				else
					knots[i] = old
				end
			end
		end
	end
	for i = 1, 5 do
		print("KNOT", i, if free[i] then "clear" else "BLOCKED", score(affected[i]), #affected[i], "worth", worth(i), "too deep by", violation(i, math.huge))
	end
	print("rounds", round)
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
	local list, times = {}, {}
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
				table.insert(times, seg.time + k / n * seg.dt)
				for _, box in scene.boxes do
					for _, v in { segment(pose * box.offset, box.size) } do table.insert(list, v) end
				end
			end
		end
	end
	return list, times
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

-- the arms of the body that holds this guard, as thick segments: a blade that finds them first has not been stopped
local Region = require(Core.VoxelGrid).Region
local function isArm(structure, idx)
	local region = buffer.readu8(structure.grid.region, idx)
	return region == Region.RightArm or region == Region.LeftArm
end
-- a limb's box as four thick lines along it: one alone would leave out its corners, and so half of a shoulder plate
local function limb(list, cf, size)
	local along = if size.X >= size.Y and size.X >= size.Z then Vector3.xAxis elseif size.Z >= size.Y then Vector3.zAxis else Vector3.yAxis
	local u = if along == Vector3.xAxis then Vector3.yAxis else Vector3.xAxis
	local v = along:Cross(u)
	local wide, high, long = math.abs(size:Dot(u)), math.abs(size:Dot(v)), size:Dot(along)
	local r = 0.3 * math.min(wide, high)
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			local side = u * (x * (wide / 2 - r)) + v * (y * (high / 2 - r))
			local a, b = cf * (side - along * (long / 2 - r)), cf * (side + along * (long / 2 - r))
			table.insert(list, { a.X, a.Y, a.Z, b.X - a.X, b.Y - a.Y, b.Z - a.Z, r })
		end
	end
end
local bones = {}
local function arms(c)
	local at = c:poseAt(1)
	local list = {}
	for name, arm in c.kit.limbs do
		if (name == "RightArm" or name == "LeftArm") and not at.state.missing[name] then
			if not bones[c.kit] then
				bones[c.kit] = {}
				for _, b in c.structure.grid:boneBounds() do bones[c.kit][b.bone] = b end
			end
			local unit = c.structure.grid.voxelSize
			for _, bone in { arm.upper, arm.lower, arm.tail } do -- where the forearm is one bone, twice the same
				local b = bones[c.kit][bone]
				if b then
					local low, high = Vector3.new(b.x0, b.y0, b.z0) * unit, Vector3.new(b.x1 + 1, b.y1 + 1, b.z1 + 1) * unit
					limb(list, at.corner * at.poses[bone] * CFrame.new((low + high) / 2), high - low)
				end
			end
		end
	end
	return list
end
local flesh = setmetatable({}, { __mode = "k" }) -- by grip: those arms
local SHELTERED = if Weapons.get("@W@").guard.boxes then 0.025 else 0 -- as in Arena: a haft shelters the fists on it

-- Does the guard, moved by (ox, oy, oz) to where this scene's defender stands, meet the swing before the body is touched?
-- If so, how long before the body would have been touched the blade last goes through it: so much too late may it not come up.
local function stoppedBy(boxes, scene, grip, ox, oy, oz)
	local list = scene.samples
	if not list then
		list, scene.times = sampled(scene)
		scene.samples = list
	end
	local guard = guardSegments(boxes, grip)
	local function meets(i, g)
		local reach = list[i + 6] + g[7]
		return apart(list[i] - ox, list[i + 1] - oy, list[i + 2] - oz, list[i + 3], list[i + 4], list[i + 5], g[1], g[2], g[3], g[4], g[5], g[6]) < reach * reach
	end
	local own = flesh[grip] or {}
	local step = 7 * #scene.boxes -- all that the weapon is at one instant
	local last, touched = nil, math.huge
	for from = 1, #list, step do
		local now = scene.times[(from - 1) / step + 1]
		if now > touched + SHELTERED then break end
		for i = from, from + step - 1, 7 do
			for _, g in guard do
				if meets(i, g) then last = now end
			end
		end
		for i = from, from + step - 1, 7 do
			for _, a in own do
				if touched == math.huge and meets(i, a) then touched = now end
			end
		end
	end
	return last ~= nil, if last then scene.body - last else 0
end

local ASIDE = { 0, -0.2, 0.2 }
-- What stopping this blow is worth: most for the ordinary ones, from the usual distance and with a usual aim, and less for
-- a guard so far out that the blade is through where it stands long before it is at the body: raised a moment late it is useless.
local function value(scene, lead)
	local ordinary = scene.distance == 3.5 and math.abs(scene.pitch + 0.08) < 0.2
	return (if ordinary then 2 else 0.75) * (1 - 0.6 * math.clamp((lead - 0.005) / 0.03, 0, 1))
end
