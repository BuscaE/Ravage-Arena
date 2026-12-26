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
	local CELL, cells, points, shoulder = 0.25, {}, {}, {}
	local function key(p) return math.floor(p.X / CELL + 0.5) * 1000003 + math.floor(p.Y / CELL + 0.5) * 1009 + math.floor(p.Z / CELL + 0.5) end
	for i, idx in grid:occupied() do
		local bone = buffer.readu8(grid.bone, idx)
		if bone == index.LeftUpperArm and i % 5 == 0 then table.insert(shoulder, grid:center(idx)) end
		if not arm[bone] then
			local p = corner * poses[bone] * grid:center(idx)
			cells[key(p)] = true
			if i % (if bone == index.Head then 3 else 17) == 0 and not spear[bone] then table.insert(points, p) end
		end
	end

	-- 2. The blows: where the points of each blade are, tick by tick, until they are in the body.
	local lines = Weapons.all.Longsword.guard.blocks
	local blows = {}
	for id, w in Weapons.all do
		if w.hands == 0 or id == "Sword" or id == "Greatsword" then continue end
		for name, move in w.moves do
			local line = lines[name]
			-- no shield holds a heavy blow; from above it is still to go into the iron and not into the head
			if not line or (CombatState.heavy(w, move) and line ~= "High") or move.ultimate then continue end
			for i, pitch in PITCHES do
				local arena = Arena.new(Instance.new("Folder"), {})
				local f = arena:spawn({ kitName = "Player", weapon = id, frame = CFrame.identity })
				arena:step(1 / 60)
				if not arena:request(f, { kind = "Attack", move = name, pitch = pitch }) then continue end
				local path = {}
				for _ = 1, 200 do
					arena:step(1 / 120)
					local a, t = f.character.now.action, f.character.now.actionT
					if not a or a.kind ~= "Attack" or t > a.startup + move.active then break end
					if t >= a.startup then
						local now, grip = {}, f.character:gripAt(1)
						for _, box in Weapons.boxes(w, name) do
							for k = 0, 6 do table.insert(now, grip * box.offset * Vector3.new(0, 0, box.size.Z * (k / 6 - 0.5))) end
						end
						table.insert(path, now)
					end
				end
				for _, distance in if id == "Spear" then { 3.4, 4.3 } else { 2.7, 3.4 } do
					for _, yaw in { -0.25, 0, 0.25, math.pi } do
						if yaw == math.pi and (line == "High" or id == "Spear") then continue end
						local at = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) * distance
						local frame = CFrame.lookAt(at, Vector3.zero)
						local moved, touched = {}, nil
						for t, now in path do
							local list = {}
							for j, p in now do
								list[j] = frame * p
								if cells[key(list[j])] then touched = t end
							end
							table.insert(moved, list)
							if touched then break end
						end
						if touched then -- the last of the way is enough: the shield is near the body
							local last = {}
							for t = math.max(1, #moved - 9), #moved do
								local flat = {}
								for _, p in moved[t] do
									if p.Magnitude < 7.5 then table.insert(flat, p.X); table.insert(flat, p.Y); table.insert(flat, p.Z) end
								end
								table.insert(last, flat)
							end
							table.insert(blows, { name = `{id} {name}`, line = line, knot = i, path = last, weight = if name == "Thrust" then 3 else 1, open = yaw == math.pi or Weapons.open(W, name, if move.limb == "LeftArm" then -1 else 1), yaw = yaw, distance = distance })
						end
					end
				end
			end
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
		return at, through
	end
	local function inside(o, room) return math.abs(o.X) < half.X + room and math.abs(o.Y) < half.Y + room and math.abs(o.Z) < half.Z + room end
	-- ticks by which the shield is met before the body; negative: after it, or never
	local function margin(at, blow)
		local x, y, z, a, b, c, d, e, f, g, h, i = at:Inverse():GetComponents()
		local X, Y, Z = half.X + 0.05, half.Y + 0.05, half.Z + 0.05
		for t, now in blow.path do
			for j = 1, #now, 3 do
				local px, py, pz = now[j], now[j + 1], now[j + 2]
				if math.abs(x + a * px + b * py + c * pz) < X and math.abs(y + d * px + e * py + f * pz) < Y and math.abs(z + g * px + h * py + i * pz) < Z then
					return #blow.path - t
				end
			end
		end
		return -1
	end
	local FACING = 0.8 -- how much it looks to the front at least
	local rng = Random.new(7)
	local LOW, HIGH = { -0.6, -1.4, -0.9, -0.4, 0.2 }, { 2.6, 0.9, 1.0, 1.0, 2.2 }
	local function judge(k, list, near)
		local at, through = place(k)
		local own = 0
		for _, p in points do own += if inside(at:PointToObjectSpace(p), -0.05) then 1 else 0 end
		local v = -0.4 * own - 2 * math.max(0, 0.93 - at.UpVector.Y) - 3 * math.max(0, FACING + at.LookVector.Z) -- a wall, not a wing
		if near and near.over then v = -0.4 * own - 2 * math.max(0, 0.6 - at.UpVector.Y) end -- over the head it lies as it likes
		if near then for j = 1, 5 do v -= 0.03 * math.abs(k[j] - near[j]) end end
		v -= 0.8 * through
		if v < -3 then return v end
		local held, let, holds, lets = 0, 0, 0, 0
		for _, b in list do
			local m = margin(at, b)
			if b.open then lets += 1; let += if m < 0 then 1 else 0
			else holds += b.weight; held += b.weight * (if m >= 1 then 1 elseif m == 0 then 0.4 else 0) end
		end
		return v + 4 * held / math.max(1, holds) + 2 * let / math.max(1, lets), at, held / math.max(1, holds), let / math.max(1, lets), own, through
	end
	local function fit(name, line, i, near)
		local list = {}
		for _, b in blows do
			-- from behind nobody looks to where he aims it
			if (b.knot == i or (b.yaw == math.pi and math.abs(b.knot - i) == 1)) and (b.line == "High") == (line == "High") then table.insert(list, b) end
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
		local _, at, held, let, own, through = judge(best, list, near)
		local p, n, up = at.Position, at.LookVector, at.UpVector
		print(string.format("%s %.2f { %.2f, %.2f, %.2f, %.2f, %.2f } holds %.0f%% lets by %.0f%% of %d | at %.2f %.2f %.2f faces %.2f %.2f %.2f up %.2f %.2f %.2f, %d in himself, shoulder %.0f%% before it",
			name, PITCHES[i], best[1], best[2], best[3], best[4], best[5], held * 100, let * 100, #list, p.X, p.Y, p.Z, n.X, n.Y, n.Z, up.X, up.Y, up.Z, own, through * 100))
		local wrong = {}
		for _, b in list do
			local m = margin(at, b)
			if (m >= 0) == b.open then wrong[b.name] = (wrong[b.name] or 0) + 1 end
		end
		for what, n in wrong do print("      wrong:", what, n) end
		best.over = above
		return best
	end
	local over = fit("High", "High", 3, { 0.9, 0.4, 0.3, 0.5, 2, over = true })
	fit("High", "High", 2, over)
	fit("High", "High", 4, over)
	fit("High", "High", 1, over)
	fit("High", "High", 5, over)
	local mid = fit("Front", "Front", 3, { 2.3, -0.65, 0.6, 0.15, 1.4 })
	local low = fit("Front", "Front", 2, mid)
	fit("Front", "Front", 1, low)
	local up = fit("Front", "Front", 4, mid)
	fit("Front", "Front", 5, up)
end
