--!nocheck
-- Fits the lines of a guard with a shield (Weapons.all.Shield.guard) to the body of the clip Shield_Guard: searches for the arm
-- whose shield hides most of him at the height of the blow, upright and outside his own body. Prints one pose per aim.
--   lune run tools/localtest.luau --script tools/guardfit/shield.luau
return function(here)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Kit, Weapons, Pose = require(Core.Kit), require(Core.Weapons), require(Core.Pose)
	local kit = Kit.get("Sentinel")
	local grid, rig = kit.build(1, 0.3, 100)
	local center = Pose.center(grid.sx, grid.sz, grid.voxelSize)
	local W = Weapons.all.Shield
	local knot = { 0, 0, 0, 0, 0 }
	for i = 1, 5 do W.guard.lines.Front[i] = knot end
	local limb = kit.limbs.LeftArm
	local s = Pose.rest(CFrame.identity, rig.supports)
	s.weapon, s.hand = "Spear", "RightArm"
	s.action = { id = 1, kind = "Guard", weapon = "Shield", move = "Front", limb = "LeftArm", pitch = 0, startup = 0.2, duration = math.huge }
	s.actionT = 1
	local names, body = rig.index, {}
	local arm = { [names.LeftUpperArm] = true, [names.LeftForearm] = true, [names.LeftHand] = true, [names.RightUpperArm] = true, [names.RightForearm] = true, [names.RightHand] = true }
	for i, idx in grid:occupied() do
		local bone = buffer.readu8(grid.bone, idx)
		if i % 17 == 0 and not arm[bone] then table.insert(body, { bone = bone, p = grid:center(idx) }) end
	end
	-- the body does not move with the arm
	local corner, poses = Pose.solve(kit, rig, center, s)
	local points = {}
	for i, c in body do points[i] = corner * poses[c.bone] * c.p end
	local size, offset = { X = 1.8, Y = 2.4, Z = 0.6 }, W.boxes[1].offset
	local function hit(at, d, p)
		local o = at:PointToObjectSpace(p)
		local t0, t1 = 0, math.huge
		for _, a in { "X", "Y", "Z" } do
			local lo, hi = (-size[a] / 2 - o[a]) / d[a], (size[a] / 2 - o[a]) / d[a]
			t0, t1 = math.max(t0, math.min(lo, hi)), math.min(t1, math.max(lo, hi))
		end
		return t0 <= t1
	end
	local function way(yaw, up) return Vector3.new(-math.sin(yaw) * math.cos(up), math.sin(up), -math.cos(yaw) * math.cos(up)) end
	local function hidden(at, d, y)
		local o = at:VectorToObjectSpace(d)
		local n, all = 0, 0
		for _, p in points do
			local w = math.exp(-((p.Y - y) / 0.75) ^ 2)
			all += w
			if w > 0.05 and hit(at, o, p) then n += w end
		end
		return n / all
	end
	local function within(at)
		local n = 0
		for _, p in points do
			local o = at:PointToObjectSpace(p)
			if math.abs(o.X) < size.X / 2 + 0.05 and math.abs(o.Y) < size.Y / 2 + 0.05 and math.abs(o.Z) < size.Z / 2 + 0.1 then n += 1 end
		end
		return n
	end
	local function box(k)
		for j = 1, 5 do knot[j] = k[j] end
		local corner, poses = Pose.solve(kit, rig, center, s)
		return corner * poses[limb.lower] * CFrame.new(limb.tip * kit.unit) * W.strapped * offset
	end
	local rng = Random.new(7)
	local LOW, HIGH = { -1.6, -1.3, -0.5, -0.4, 0.2 }, { 0.6, 0.9, 1.0, 1.0, 2.2 }
	local function value(k, ways, y, near, lean)
		local at = box(k)
		local v, parts = 0, {}
		for _, w in ways do
			local h = hidden(at, way(w[1], w[2]), y)
			v += h * w[3]; table.insert(parts, string.format("%.2f", h))
		end
		v -= 0.15 * within(at)
		v -= lean * math.max(0, 0.95 - at.UpVector.Y)
		if near then
			for j = 1, 5 do v -= 0.05 * math.abs(k[j] - near[j]) end
		end
		return v, at, table.concat(parts, " ")
	end
	local function fit(name, ways, y, near, lean)
		local best, bv = nil, -math.huge
		for n = 1, 520 do
			local k = {}
			for j = 1, 5 do
				if near and n % 2 == 0 then k[j] = math.clamp(near[j] + rng:NextNumber(-0.4, 0.4), LOW[j], HIGH[j]) else k[j] = rng:NextNumber(LOW[j], HIGH[j]) end
			end
			local v = value(k, ways, y, near, lean)
			if v > bv then best, bv = k, v end
		end
		for n = 1, 260 do
			local k, r = {}, 0.25 * (1 - n / 300)
			for j = 1, 5 do k[j] = math.clamp(best[j] + rng:NextNumber(-r, r), LOW[j], HIGH[j]) end
			local v = value(k, ways, y, near, lean)
			if v > bv then best, bv = k, v end
		end
		local v, at, parts = value(best, ways, y, near, lean)
		local p, n, up = at.Position, at.LookVector, at.UpVector
		print(string.format("%s y %.1f | { %.2f, %.2f, %.2f, %.2f, %.2f } | %.2f hides %s | at %.2f %.2f %.2f n %.2f %.2f %.2f up %.2f %.2f %.2f inside %d", name, y, best[1], best[2], best[3], best[4], best[5], v, parts, p.X, p.Y, p.Z, n.X, n.Y, n.Z, up.X, up.Y, up.Z, within(at)))
		return best
	end
	local FRONT = { { 0, 0, 1 }, { 0.7, 0, 0.9 }, { 1.2, 0, 0.5 } }
	local mid = fit("Front 0", FRONT, 4.1, nil, 1.5)
	local low = fit("Front -.3", FRONT, 3.2, mid, 1.5)
	fit("Front -.6", FRONT, 2.4, low, 1.5)
	local up = fit("Front .25", FRONT, 4.8, mid, 1.5)
	fit("Front .5", FRONT, 5.3, up, 1.5)
	local OVER = { { 0, 0.9, 1 }, { 0.3, 0.6, 0.5 }, { -0.2, 0.7, 0.4 }, { 0, 0.3, 0.3 } }
	local h = fit("High 0", OVER, 5.2, up, 0.4)
	fit("High -.3", OVER, 4.8, h, 0.4)
	fit("High .25", OVER, 5.4, h, 0.4)
end
