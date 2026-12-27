--!native
-- How deep a blade goes: through a man as ever, into a monster only so far, and everybody is told that it hangs there.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local VoxelGrid = require(Core.VoxelGrid)
	local Weapons = require(Core.Weapons)
	local Attack = require(Core.Attack)
	local World = require(Lab.World)
	local Arena = require(Lab.Arena)
	local Legs = require(Lab.Legs)
	local expect = t.expect
	local DT = 1 / 60

	-- A post of flesh, 8 x 30 x 8 cells of 0.2: 2.56 square studs, and an edge that comes through touches two layers of it.
	local AT = CFrame.new(2000, 0, 2000)
	local SWING = { roll = 0, height = 3.05, startAngle = 1.1, endAngle = -1.1 }
	local function lab(clings: number?, iron)
		local g = VoxelGrid.new(8, 30, 8, 0.2)
		for z = 0, 7 do for y = 0, 29 do for x = 0, 7 do
			g:fill(x, y, z, 2, if iron and iron(x, y, z) then 200 else 100)
		end end end
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local w = World.new(folder, "Greedy", { looseCubes = false })
		local s = w:spawn(g, AT, true)
		s.clings = clings
		return w, s, function() w:clear(); folder:Destroy() end
	end
	local function swing(w, depth: number?, rate: number?)
		local spec = Weapons.get("Longsword")
		local a = Attack.new(1, SWING, AT * CFrame.new(0.8, 0, 2.6))
		local profile = table.clone(spec.moves.Slash.profile)
		profile.depth = depth
		a.boxes, a.profile = spec.boxes, profile
		while true do
			local segments, done = a:advance(1 / (rate or 60))
			w:sweep(a, segments)
			local over, why = w:spent(a)
			if over or done then
				a.stoppedAt = over
				return w:commit(a), over, why
			end
		end
	end

	t.test("depth: flesh that does not cling lets every blade through, one that does holds it after its depth", function()
		local w, s, close = lab(nil)
		local whole = s.grid.count
		local _, over = swing(w, 2)
		expect.equal(over, nil, "a man's flesh")
		local through = whole - s.grid.count
		close()
		w, s, close = lab(1)
		_, over = swing(w, nil)
		expect.equal(over, nil, "a blade without a depth"); expect.equal(whole - s.grid.count, through)
		close()
		local row = {}
		for _, depth in { 0.5, 1, 2 } do
			local why
			w, s, close = lab(1)
			_, over, why = swing(w, depth)
			expect.truthy(over); expect.equal(why, "Flesh")
			local cut = (whole - s.grid.count) * 0.04
			-- what is touched in the same instant goes with it
			expect.truthy(cut > depth - 0.04 and cut <= depth + 0.35, `{cut} of {depth} square studs`)
			table.insert(row, string.format("%.2f", cut))
			close()
		end
		w, s, close = lab(2)
		swing(w, 3)
		expect.truthy(math.abs((whole - s.grid.count) * 0.04 - 1.5) < 0.4, "flesh that clings twice as much holds it after half")
		close()
		return `{through * 0.04} square studs to get through, cut {table.concat(row, ", ")}`
	end)

	t.test("depth: a second cut at the same place goes on where the first one ended, and in the end through", function()
		local w, s, close = lab(1)
		local cuts, over = 0, nil
		repeat
			_, over = swing(w, 2)
			cuts += 1
		until not over or cuts > 9
		expect.truthy(cuts >= 2 and cuts <= 4, `through with cut {cuts}`)
		close()
		return `through with cut {cuts}`
	end)

	t.test("depth: what a stuck blade cut does not depend on the frame rate", function()
		local wanted: string? = nil
		for _, rate in { 20, 60, 97, 240 } do
			local w, s, close = lab(1)
			local _, over = swing(w, 2, rate)
			expect.truthy(over)
			local state = buffer.tostring(s.grid.state)
			expect.truthy(not wanted or wanted == state, `{rate} Hz differs`)
			wanted = state
			close()
		end
	end)

	t.test("depth: whichever comes first holds the blade, iron or flesh", function()
		for _, case in { { 1, "Flesh" }, { 6, "Armor" } } do
			local w, _, close = lab(1, function(x) return x >= 5 end)
			local _, over, why = swing(w, case[1])
			expect.truthy(over); expect.equal(why, case[2], `depth {case[1]}`)
			close()
		end
	end)

	t.test("depth: blades for monsters have one, ultimates none, and only monsters hold them", function()
		for id, w in Weapons.all do
			for name, m in w.moves do
				if m.ultimate then expect.equal(m.profile.depth, nil, `{id} {name}`) end
				if m.profile.kind == "Blunt" then expect.equal(m.profile.depth, nil, `{id} {name} is blunt`) end
			end
		end
		for _, id in { "Longsword", "Katana", "Gladius", "TwinBlades", "Spear", "Cleaver" } do
			for name, m in Weapons.get(id).moves do
				if m.profile.kind == "Cut" and not m.ultimate then expect.truthy(m.profile.depth, `{id} {name}`) end
			end
		end
		for _, name in { "Player", "Raider", "Brute", "Gladiator", "Assassin", "Sentinel", "Executioner", "Champion" } do expect.equal(Kit.get(name).clings, nil, name) end
		for _, name in { "Ravager", "Stalker", "Colossus" } do expect.truthy(Kit.get(name).clings, name) end
	end)

	-- A swordsman in front of somebody else; every impact that was told.
	local function strike(victim: string, distance: number, pitch: number, move: string)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local told = {}
		local arena = Arena.new(folder, { looseCubes = false })
		arena.listener = { impact = function(e) table.insert(told, e) end }
		local a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(), weapon = "Longsword" })
		local v = arena:spawn({ kit = Kit.get(victim), frame = CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi, 0) })
		Legs.new(a.character, { others = function() return { v.character } end }):steer(Vector3.zero, 0)
		for _ = 1, 5 do arena:step(DT) end
		local before = v.character.structure.grid.count
		assert(arena:request(a, { kind = "Attack", move = move, pitch = pitch }))
		local stopped = nil
		for _ = 1, 90 do
			arena:step(DT)
			local action = a.character.now.action
			if action and action.stopAt then stopped = action.stopAt - action.startup end
		end
		local kinds = {}
		for _, e in told do kinds[e.kind] = (kinds[e.kind] or 0) + 1 end
		local out = { kinds = kinds, stopped = stopped, alive = v.status.alive, lost = before - v.character.structure.grid.count, at = told[1] }
		arena:clear(); folder:Destroy()
		return out
	end

	t.test("depth: a sword sticks in a Ravager, its swing ends there and everybody hears it once; a man is cut in two", function()
		for _, move in { "Slash", "Chop" } do
			local r = strike("Ravager", 4.4, 0, move)
			expect.equal(r.kinds.Stuck, 1, `{move} is told as stuck`); expect.equal(r.kinds.Flesh or r.kinds.Heavy, 1, `{move} is told as a cut as well`)
			expect.truthy(r.stopped and r.stopped >= 0 and r.stopped < 0.25, `{move} is stopped on its way ({r.stopped})`) -- 0: he bends over it, and it is in his back at once
			expect.equal(r.alive, true); expect.truthy(r.lost >= 8 and r.lost < 80, `{r.lost} voxels`) -- 25 of the trunk, 10 of an arm
		end
		-- the flesh of a man lets a blade through; the first light cut is another matter (T_Light)
		local slash = Weapons.all.Longsword.moves.Slash
		slash.light = nil
		local ok, man = pcall(strike, "Player", 3.2, 0, "Slash")
		slash.light = true
		assert(ok, man)
		expect.equal(man.kinds.Stuck, nil); expect.equal(man.stopped, nil); expect.equal(man.alive, false)
		local player = strike("Player", 3.2, 0, "Slash")
		expect.equal(player.kinds.Stuck, 1); expect.truthy(player.stopped, "stopped halfway"); expect.equal(player.alive, true)
	end)

	t.test("depth: an arm of the Ravager is never gone with one blow, and after three to five at the same place it is", function()
		local rows = {}
		for _, case in { { "Slash", 1, 0 }, { "Slash", -2, -0.3 }, { "Backslash", -2, 0 }, { "Swing", -1, 0 }, { "Swing", 2, -0.3 } } do
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false })
			local home, there = CFrame.new(case[2], 0, 0), CFrame.new(0, 0, -5) * CFrame.Angles(0, math.pi, 0)
			local a = arena:spawn({ kit = Kit.get("Player"), frame = home, weapon = if case[1] == "Swing" then "Hammer" else "Longsword" })
			local v = arena:spawn({ kit = Kit.get("Ravager"), frame = there })
			a.character.drive = function() return home, 0 end
			v.character.drive = function() return there, 0 end
			local grid = v.character.structure.grid
			local whole, blows = grid.count, 0
			for _ = 1, 5 do arena:step(DT) end
			while v.status.limbs.LeftArm and v.status.limbs.RightArm and blows < 8 do
				if blows > 0 then expect.truthy(whole - grid.count >= 5 * blows, "every blow leaves its mark") end
				blows += 1
				assert(arena:request(a, { kind = "Attack", move = case[1], pitch = case[3] }))
				for _ = 1, 100 do arena:step(DT) end
			end
			table.insert(rows, blows)
			expect.equal(v.status.alive, true)
			arena:clear(); folder:Destroy()
		end
		local row = table.concat(rows, " ")
		for i, blows in rows do expect.truthy(if i <= 3 then blows >= 3 and blows <= 5 else blows >= 2 and blows <= 3, row) end
		return `sword and hammer: {row}`
	end)

	t.test("depth: no blow cuts the Stalker's trunk in two at once, three to six at one place do", function()
		local rows = {}
		-- where a Chop, a Kesa and a hammer killed it soonest: from the side, aimed down at its middle
		for _, case in { { "Longsword", "Chop", 0, -0.2, 3, 6 }, { "Longsword", "Chop", 0.5, -0.4, 3, 6 }, { "Longsword", "Chop", 0, -0.6, 3, 6 }, { "Katana", "Kesa", 0, -0.2, 3, 8 }, { "Hammer", "Swing", 0, -0.2, 3, 8 } } do
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false })
			local home, there = CFrame.new(case[3], 0, 0), CFrame.new(0, 0, -4.3) * CFrame.Angles(0, math.pi / 2, 0)
			local a = arena:spawn({ kit = Kit.get("Player"), frame = home, weapon = case[1] })
			local v = arena:spawn({ kit = Kit.get("Stalker"), frame = there })
			a.character.drive = function() return home, 0 end
			v.character.drive = function() return there, 0 end
			local blows = 0
			for _ = 1, 5 do arena:step(DT) end
			while v.status.alive and blows < 9 do
				blows += 1
				a.vitals.stamina = 100
				assert(arena:request(a, { kind = "Attack", move = case[2], pitch = case[4] }))
				for _ = 1, 110 do arena:step(DT) end
			end
			table.insert(rows, blows)
			expect.truthy(blows >= case[5] and blows <= case[6], `{case[1]} {case[2]} at {case[4]}: {blows} blows, {v.status.cause}`)
			arena:clear(); folder:Destroy()
		end
		return table.concat(rows, " ")
	end)

	t.test("depth: a Ravager is worn down by a sword, not cut in two with the first blow", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local v = arena:spawn({ kit = Kit.get("Ravager"), frame = CFrame.new() })
		local a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -4.4), Vector3.zero), weapon = "Longsword" })
		local legs = Legs.new(a.character, { others = function() return { v.character } end })
		local blows = 0
		while v.status.alive and blows < 20 do
			blows += 1
			assert(arena:request(a, { kind = "Attack", move = if blows % 2 == 0 then "Slash" else "Backslash", pitch = 0.1 }))
			for _ = 1, 95 do
				local to = -a.character.now.frame.Position * Vector3.new(1, 0, 1)
				legs:steer(if to.Magnitude > 3.8 then to.Unit else Vector3.zero, math.atan2(-to.X, -to.Z)); arena:step(DT)
			end
		end
		arena:clear(); folder:Destroy()
		expect.truthy(blows >= 3 and blows <= 10, `dead after {blows} blows at one height`)
		return `dead after {blows} blows at one height`
	end)
end
