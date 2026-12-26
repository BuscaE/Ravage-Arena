--!nocheck
-- Fits the lines of the guard with a shield (Weapons.all.Shield.guard) to the body of the clip Shield_Guard. It lets every light
-- blow of every weapon go through the air once, and then searches for the arm whose shield is met before the body by all
-- that come from the front or from the shield's side, and by none that comes from the side of the spear.
--   lune run tools/localtest.luau --script tools/guardfit/shield.luau      prints one pose per aim
return function(here)
	local Core, Lab = game:GetService("ReplicatedStorage").VoxelCore, game:GetService("ServerStorage").VoxelLab
	local Kit, Weapons, Pose, CombatState = require(Core.Kit), require(Core.Weapons), require(Core.Pose), require(Core.CombatState)
	local Arena = require(Lab.Arena)
	local PITCHES = { -0.6, -0.3, 0, 0.25, 0.5 }

	-- 1. The body behind the shield, without the arm that carries it.
	local kit = Kit.get("Sentinel")
	local grid, rig = kit.build(1, 0.3, 100)
	local center = Pose.center(grid.sx, grid.sz, grid.voxelSize)
	local W = Weapons.all.Shield
	local knot = { -1, -0.8, 0, 0.3, 1 }
	W.guard.lines = { Front = { knot, knot, knot, knot, knot } }
	local limb = kit.limbs.LeftArm
	local s = Pose.rest(CFrame.identity, rig.supports)
	s.weapon, s.hand = "Spear", "RightArm"
	s.action = { id = 1, kind = "Guard", weapon = "Shield", move = "Front", limb = "LeftArm", pitch = 0, startup = 0.2, duration = math.huge }
	s.actionT = 1
	local index = rig.index
	local arm = { [index.LeftUpperArm] = true, [index.LeftForearm] = true, [index.LeftHand] = true }
	local spear = { [index.RightUpperArm] = true, [index.RightForearm] = true, [index.RightHand] = true }
	local corner, poses = Pose.solve(kit, rig, center, s)
	local CELL, cells, points, shoulder, flesh = 0.25, {}, {}, {}, {}
	local function key(p) return math.floor(p.X / CELL + 0.5) * 1000003 + math.floor(p.Y / CELL + 0.5) * 1009 + math.floor(p.Z / CELL + 0.5) end
	for i, idx in grid:occupied() do
		local bone = buffer.readu8(grid.bone, idx)
		if bone == index.LeftUpperArm and i % 5 == 0 then table.insert(shoulder, grid:center(idx)) end
		if arm[bone] then
			flesh[bone] = flesh[bone] or {}
			flesh[bone][key(grid:center(idx))] = true
		else
			local p = corner * poses[bone] * grid:center(idx)
			cells[key(p)] = true
			if i % (if bone == index.Head then 3 else 17) == 0 and not spear[bone] then table.insert(points, p) end
		end
	end

	-- 2. The blows: where the points of each blade are, tick by tick, until they are in the body.
	local blows = {}
	local function add(line, id, name, distance, yaw, pitch, weight, open)
		local w = Weapons.get(id)
		local arena = Arena.new(Instance.new("Folder"), {})
		local f = arena:spawn({ kitName = "Player", weapon = id, frame = CFrame.identity })
		arena:step(1 / 60)
		assert(arena:request(f, { kind = "Attack", move = name, pitch = pitch }))
		local frame = CFrame.lookAt(Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) * distance, Vector3.zero)
		local path, touched = {}, false
		for _ = 1, 200 do
			arena:step(1 / 120)
			local a, t = f.character.now.action, f.character.now.actionT
			if not a or a.kind ~= "Attack" or t > a.startup + w.moves[name].active then break end
			if t >= a.startup then
				local flat, grip = {}, frame * f.character:gripAt(1)
				for _, box in Weapons.boxes(w, name) do
					for k = 0, 8 do
						local p = grip * box.offset * Vector3.new(0, 0, box.size.Z * (k / 8 - 0.5))
						touched = touched or cells[key(p)]
						table.insert(flat, p.X); table.insert(flat, p.Y); table.insert(flat, p.Z)
					end
				end
				table.insert(path, flat)
				if touched then break end
			end
		end
		if touched then table.insert(blows, { name = `{id} {name}`, line = line, path = path, weight = weight, open = open, pitch = pitch, yaw = yaw }) end
	end
	-- A step to his left goes round the shield: that is held only if it costs nothing.
	for _, blow in { { "Longsword", "Slash", 3.4 }, { "Katana", "Crosscut", 3.4 }, { "Gladius", "Cut", 2.9 }, { "Gladius", "Stab", 2.9 }, { "Katana", "Kesa", 3.4 }, { "TwinBlades", "RightCut", 2.8 } } do
		for _, pitch in { -0.6, -0.4, -0.15, 0, 0.3, 0.5 } do
			for _, yaw in { -0.2, 0, 0.2 } do add("Front", blow[1], blow[2], blow[3], yaw, pitch, if yaw == 0 then 1 else 0.3, false) end
		end
	end
	for _, blow in { { "Longsword", "Backslash", 3.4, 0 }, { "Longsword", "Backslash", 3.4, -0.2 }, { "TwinBlades", "LeftCut", 2.8, 0 }, { "Katana", "Rise", 3.4, 0 }, { "Longsword", "Backslash", 3.4, -0.9 },
		{ "Longsword", "Slash", 3.4, math.pi }, { "Longsword", "Backslash", 3.4, math.pi }, { "Gladius", "Stab", 2.9, math.pi } } do
		for _, pitch in { -0.6, -0.3, 0, 0.3, 0.5 } do add("Front", blow[1], blow[2], blow[3], blow[4], pitch, 1, true) end
	end
	-- No shield holds a heavy blow; from above it is still to go into the iron and not into the head.
	for _, blow in { { "Longsword", "Chop", 3.4 }, { "Hammer", "Smash", 3.4 }, { "Gladius", "Cleave", 2.9 } } do
		for _, pitch in { -0.6, -0.3, 0, 0.3, 0.5 } do
			for _, yaw in { -0.2, 0, 0.2 } do add("High", blow[1], blow[2], blow[3], yaw, pitch, 1, false) end
		end
	end
	print(#blows, "blows")

	-- 3. The search.
	local box = W.boxes[1]
	local half = box.size / 2
	local function place(k)
		for j = 1, 5 do knot[j] = k[j] end
		local corner, poses = Pose.solve(kit, rig, center, s)
		local at, through = corner * poses[limb.lower] * CFrame.new(limb.tip * kit.unit) * W.strapped * box.offset, 0
		-- the arm that carries it, with the plate on its shoulder, is to stay behind it
		for _, p in shoulder do
			local o = at:PointToObjectSpace(corner * poses[index.LeftUpperArm] * p)
			if math.abs(o.X) < 0.9 and math.abs(o.Y) < 1.2 and o.Z < 0.3 then through += 1 / #shoulder end
		end
		local parts = {}
		for bone in flesh do parts[bone] = (corner * poses[bone]):Inverse() end
		return at, through, parts
	end
	local function inside(o, room) return math.abs(o.X) < half.X + room and math.abs(o.Y) < half.Y + room and math.abs(o.Z) < half.Z + room end
	-- ticks by which the shield is met before him, or before the arm that carries it; negative: after that, or never
	local function margin(at, blow, parts)
		local x, y, z, a, b, c, d, e, f, g, h, i = at:Inverse():GetComponents()
		local X, Y, Z = half.X + 0.03, half.Y + 0.03, half.Z + 0.03
		local met, end_ = nil, #blow.path
		for t, now in blow.path do
			for j = 1, #now, 3 do
				local px, py, pz = now[j], now[j + 1], now[j + 2]
				if not met and math.abs(x + a * px + b * py + c * pz) < X and math.abs(y + d * px + e * py + f * pz) < Y and math.abs(z + g * px + h * py + i * pz) < Z then met = t end
				if end_ == #blow.path then
					local p = Vector3.new(px, py, pz)
					for bone, inverse in parts do
						if flesh[bone][key(inverse * p)] then end_ = t break end
					end
				end
			end
			if met or end_ <= t then break end
		end
		if not met then return -1 end
		-- how long it would have gone on without it
		for t = met, end_ do
			local now = blow.path[t]
			for j = 1, #now, 3 do
				local p = Vector3.new(now[j], now[j + 1], now[j + 2])
				for bone, inverse in parts do
					if flesh[bone][key(inverse * p)] then return t - met end
				end
			end
		end
		return end_ - met
	end
	local FACING = 0.85 -- how much it looks to the front at least
	local rng = Random.new(7)
	local LOW, HIGH = { -1.6, -1.4, -0.9, -0.4, 0.2 }, { 2.6, 0.9, 1.0, 1.0, 2.2 }
	local function judge(k, list, near)
		local at, through, parts = place(k)
		local own = 0
		for _, p in points do own += if inside(at:PointToObjectSpace(p), -0.05) then 1 else 0 end
		local v = -0.4 * own - 2 * math.max(0, 0.93 - at.UpVector.Y) - 3 * math.max(0, FACING + at.LookVector.Z) -- a wall, not a wing
		if near and near.over then v = -0.4 * own - 2 * math.max(0, 0.6 - at.UpVector.Y) end -- over the head it lies as it likes
		if near then for j = 1, 5 do v -= 0.03 * math.abs(k[j] - near[j]) end end
		v -= 1.2 * through
		if not (near and near.over) then v -= 0.9 * math.max(0, -0.9 - at.X) + 2 * math.max(0, math.abs(at.LookVector.X) - 0.35) end -- before him, not beside him
		if v < -3 then return v end
		local held, let, holds, lets = 0, 0, 0, 0
		for _, b in list do
			local m = margin(at, b, parts)
			if b.open then lets += 1; let += if m < 0 then 1 else 0
			else holds += b.weight; held += b.weight * (if m >= 2 then 1 elseif m >= 0 then 0.4 else 0) end
		end
		return v + 4 * held / math.max(1, holds) + 4 * let / math.max(1, lets), at, held / math.max(1, holds), let / math.max(1, lets), own, through, parts
	end
	local function fit(name, line, i, near)
		local list = {}
		for _, b in blows do
			if b.line == line and math.abs(b.pitch - PITCHES[i]) < (if b.open then 0.31 else 0.41) then table.insert(list, b) end
		end
		local best, bv = nil, -math.huge
		local above = near and near.over
		for n = 1, 600 do
			local k = {}
			for j = 1, 5 do
				k[j] = if near and n % 2 == 0 then math.clamp(near[j] + rng:NextNumber(-0.4, 0.4), LOW[j], HIGH[j]) else rng:NextNumber(LOW[j], HIGH[j])
			end
			local v = judge(k, list, near)
			if v > bv then best, bv = k, v end
		end
		for n = 1, 260 do
			local k, r = {}, 0.25 * (1 - n / 300)
			for j = 1, 5 do k[j] = math.clamp(best[j] + rng:NextNumber(-r, r), LOW[j], HIGH[j]) end
			local v = judge(k, list, near)
			if v > bv then best, bv = k, v end
		end
		local _, at, held, let, own, through, parts = judge(best, list, near)
		local p, n, up = at.Position, at.LookVector, at.UpVector
		print(string.format("%s %.2f { %.2f, %.2f, %.2f, %.2f, %.2f } holds %.0f%% lets by %.0f%% of %d | at %.2f %.2f %.2f faces %.2f %.2f %.2f up %.2f %.2f %.2f, %d in himself, shoulder %.0f%% before it",
			name, PITCHES[i], best[1], best[2], best[3], best[4], best[5], held * 100, let * 100, #list, p.X, p.Y, p.Z, n.X, n.Y, n.Z, up.X, up.Y, up.Z, own, through * 100))
		local wrong = {}
		for _, b in list do
			if (margin(at, b, parts) >= (if b.open then 0 else 2)) == b.open then table.insert(wrong, string.format("%s %.1f from %.1f", b.name, b.pitch, b.yaw)) end
		end
		print("      wrong: " .. table.concat(wrong, " | "))
		best.over = above
		return best
	end
	local mid = fit("Front", "Front", 3, { 1.05, -0.85, -0.3, 0, 2 })
	mid = fit("Front", "Front", 3, mid)
	fit("Front", "Front", 1, fit("Front", "Front", 2, mid))
	fit("Front", "Front", 5, fit("Front", "Front", 4, mid))
	local over = fit("High", "High", 3, { mid[1], mid[2] + 0.6, mid[3], 0.6, 2.2, over = true })
	fit("High", "High", 1, fit("High", "High", 2, over))
	fit("High", "High", 5, fit("High", "High", 4, over))
end
