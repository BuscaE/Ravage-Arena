--!native
-- Moves that carry the body along: the Ravager's Ram and the Stalker's Pounce. How far, over whom, and what ends them early.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local CombatState = require(Core.CombatState)
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local Arena = require(Lab.Arena)
	local ArenaPlace = require(Lab.ArenaPlace)
	local Configure = require(Lab.Arenas.Configure)
	local Climbs = require(Lab.Climbs)
	local Legs = require(Lab.Legs)
	local expect = t.expect
	local DT = 1 / 60
	local RAM = { kit = "Ravager", weapon = "RavagerFists", move = "Ram" }
	local POUNCE = { kit = "Stalker", weapon = "StalkerClaws", move = "Pounce" }

	-- The beast in the middle, looking along -Z, and others where `men` says, each looking back at it.
	local function stage(case, men, more)
		more = more or {}
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		arena.walls = { folder } -- what is no wall
		local part: Part? = nil
		if more.wall then
			local p, high = Instance.new("Part"), more.high or 20
			p.Size, p.Anchored, p.Parent = Vector3.new(40, high, 2), true, workspace
			p.CFrame = CFrame.Angles(0, more.turn or 0, 0) * CFrame.new(0, high / 2, more.wall + (if more.wall > 0 then 1 else -1)) -- its near face is there
			part = p
			if t.here then table.insert(t.here.walls, { CFrame = p.CFrame, Size = p.Size }) end
		end
		local s = { arena = arena, impacts = {}, lost = {}, men = {}, legs = {}, move = Weapons.get(case.weapon).moves[case.move] }
		s.beast = arena:spawn({ kit = Kit.get(case.kit), frame = CFrame.new(), side = more.side })
		local all = { s.beast.character }
		for i, m in men do
			local at = m.at
			s.men[i] = arena:spawn({
				kit = Kit.get(m.kit or "Player"), frame = CFrame.lookAt(at, Vector3.new(at.X, 0, 0)),
				weapon = if m.kit then nil else "Longsword", side = m.side, safe = m.safe,
			})
			s.lost[s.men[i]] = 0
			table.insert(all, s.men[i].character)
		end
		for _, c in all do
			table.insert(s.legs, Legs.new(c, { exclude = arena.walls, others = function() return all end }))
		end
		arena.listener = {
			damaged = function(f, cells) if s.lost[f] then s.lost[f] += #cells end end,
			impact = function(e) table.insert(s.impacts, e) end,
		}
		function s.run(seconds: number, each: ((number) -> boolean?)?): number?
			for i = 1, math.round(seconds / DT) do
				arena:step(DT)
				if each and each(i) then return i end
			end
			return nil
		end
		function s.go()
			s.run(0.1)
			local ok, why = arena:request(s.beast, { kind = "Attack", move = case.move, pitch = 0 })
			expect.truthy(ok, why)
		end
		function s.count(kind: string): number
			local n = 0
			for _, e in s.impacts do n += if e.kind == kind then 1 else 0 end
			return n
		end
		function s.doing(f): string?
			local a = f.machine.action
			return if a then a.move or a.kind else nil
		end
		function s.done()
			folder:Destroy()
			if part then
				part:Destroy()
				if t.here then table.remove(t.here.walls) end
			end
		end
		return s
	end

	t.test("rush: it covers its distance straight ahead, stands while it warns, and a leap rises and lands", function()
		for _, case in { RAM, POUNCE } do
			local s = stage(case, {})
			s.go()
			local move, high, warned = s.move, 0, nil
			s.run(move.startup + move.active + move.recovery, function()
				local now = s.beast.character.now
				if now.action and now.actionT < move.startup then warned = now.frame.Position end
				high = math.max(high, now.air)
				return false
			end)
			local at = s.beast.character.now
			expect.near(warned.Magnitude, 0, 0.05, "it stands")
			expect.near(at.frame.Position.Z, -move.rush.distance, 0.4)
			expect.near(at.frame.Position.X, 0, 0.05)
			expect.near(high, move.rush.lift, 0.1)
			expect.equal(at.air, 0)
			s.done()
		end
	end)

	t.test("rush: whoever is in its way falls, each of them, and at once; it runs on to its end", function()
		for _, case in { RAM, POUNCE } do
			local s = stage(case, { { at = Vector3.new(0, 0, -8) }, { at = Vector3.new(1, 0, -13) }, { at = Vector3.new(9, 0, -10) } })
			s.go()
			local fell = {}
			s.run(2.6, function()
				for i, m in s.men do
					if not fell[i] and s.doing(m) == "Knockdown" then fell[i] = s.beast.character.now.actionT end
				end
				return false
			end)
			expect.truthy(fell[1] and fell[2], `both fall ({fell[1]}, {fell[2]})`)
			expect.truthy(fell[1] < s.move.startup + 0.6 * s.move.active, "the first not only when it is over")
			expect.truthy(fell[1] < fell[2])
			expect.equal(fell[3], nil, "who stands aside"); expect.equal(s.lost[s.men[3]], 0)
			for i = 1, 2 do
				expect.truthy(s.lost[s.men[i]] > 0); expect.truthy(s.men[i].status.alive, "it does not kill a whole man")
			end
			expect.near(s.beast.character.now.frame.Position.Z, -s.move.rush.distance, 1.5)
			s.done()
		end
	end)

	t.test("rush: friends and the protected are left alone, and what is as large as it stays on its feet", function()
		local s = stage(RAM, { { at = Vector3.new(0, 0, -7), side = "Wild" }, { at = Vector3.new(0, 0, -11), safe = true } }, { side = "Wild" })
		s.go()
		s.run(2)
		for _, m in s.men do
			expect.equal(s.lost[m], 0); expect.equal(s.doing(m), nil)
		end
		s.done()
		s = stage(RAM, { { at = Vector3.new(0, 0, -11), kit = "Ravager" } })
		s.go()
		local fell = s.run(2, function() return s.doing(s.men[1]) == "Knockdown" end)
		expect.equal(fell, nil); expect.truthy(s.lost[s.men[1]] > 0)
		s.done()
	end)

	t.test("rush: a wall ends it, is told once, and leaves it dazed for longer than a hit would", function()
		for _, case in { RAM, POUNCE } do
			local s = stage(case, {}, { wall = -11 })
			s.go()
			expect.truthy(s.run(2, function() return s.beast.machine.action.stopAt ~= nil end), `{case.move} runs into it`)
			local a = s.beast.machine.action
			expect.near(a.duration - a.stopAt, s.move.rush.crash, 1e-6)
			s.run(0.5 * s.move.rush.crash)
			expect.equal(s.beast.character.now.air, 0, "back on the ground")
			s.arena:request(s.beast, { kind = "Attack", move = case.move, pitch = 0 }) -- it may want to, but not yet
			s.run(0.5 * s.move.rush.crash - 0.1)
			expect.equal(s.beast.machine.action, a, "dazed")
			s.run(0.3)
			expect.equal(s.doing(s.beast), nil); expect.equal(s.count("Wall"), 1)
			expect.truthy(s.beast.character.now.frame.Position.Z > -11, "it is not in the wall")
			s.done()
		end
	end)

	t.test("rush: whom it struck before the wall keeps that wound", function()
		local s = stage(RAM, { { at = Vector3.new(0, 0, -9) } }, { wall = -15 })
		s.go()
		s.run(2)
		expect.truthy(s.lost[s.men[1]] > 0); expect.equal(s.count("Wall"), 1)
		s.done()
	end)

	t.test("rush: it can be struck on its way, and out of a leap it falls on its back, not onto its feet", function()
		local s = stage(POUNCE, {})
		s.go()
		s.run(s.move.startup + 0.5 * s.move.active)
		local c = s.beast.character
		local high, before = c.now.air, c.structure.grid.count
		expect.truthy(high > 2, "in the air")
		local CUT = { id = "Test", kind = "Cut", damage = 255, minSpeed = 0, mass = 0, impulse = 0, stagger = 0.4, shove = 0 }
		local place = c.now.frame.Position + Vector3.yAxis * (high + 2)
		s.arena:harm(s.beast, { what = "Test", profile = CUT, inside = function(p) return if (p - place).Magnitude < 1 then 0 else nil end })
		s.run(DT)
		expect.truthy(c.structure.grid.count < before, "it is hit")
		CombatState.interrupt(s.beast.machine, { kind = "Hit", duration = 0.4, yaw = 0 }, s.arena.clock)
		expect.equal(s.doing(s.beast), "Dropped")
		local last, sunk = c.now.air, 0
		s.run(1, function()
			sunk = math.max(sunk, last - c.now.air)
			last = c.now.air
			return s.doing(s.beast) == "Knockdown"
		end)
		expect.equal(s.doing(s.beast), "Knockdown"); expect.equal(c.now.air, 0)
		expect.truthy(sunk < 0.75, `it falls and does not jump down ({sunk})`)
		s.done()
	end)

	local DROP = { kit = "Stalker", weapon = "StalkerClaws", move = "Drop" }
	t.test("climb: up the wall behind it, there it waits, and down on whoever stands far enough away", function()
		-- near: it flies over them; aside: it lands beside them
		for _, case in { { at = Vector3.new(0, 0, -14), falls = true }, { at = Vector3.new(0, 0, -19), falls = true }, { at = Vector3.new(0, 0, -6), falls = false }, { at = Vector3.new(5, 0, -15), falls = false } } do
			local s = stage(DROP, { { at = case.at } }, { wall = 2.8 })
			expect.near(math.abs(s.arena:climbable(s.beast, "Drop")), math.pi, 0.02, "the wall is behind it")
			s.go()
			local move, c, top, last, jump = s.move, s.beast.character, 0, 0, 0
			local fell = false
			s.run(move.startup + move.active + 0.2, function()
				local air, t = c.now.air, c.now.actionT
				top, jump = math.max(top, air), math.max(jump, math.abs(air - last))
				last = air
				if t > 0.7 * move.startup and t < move.startup then
					expect.near(air, move.rush.climb.height, 0.05, "it waits up there")
					expect.near(c.now.frame.Position.Z, 0, 0.1, "over the same place")
				end
				fell = fell or s.doing(s.men[1]) == "Knockdown"
				return false
			end)
			expect.near(top, move.rush.climb.height, 0.05); expect.truthy(jump < 0.7, `no jump in its height ({jump})`)
			expect.equal(c.now.air, 0); expect.near(c.now.frame.Position.Z, -move.rush.distance, 1)
			expect.equal(fell, case.falls, tostring(case.at)); expect.equal(s.lost[s.men[1]] > 0, case.falls); expect.truthy(s.men[1].status.alive, "no blow out of nowhere kills")
			s.done()
		end
	end)

	t.test("climb: a wall is found at every angle, whatever number of sides the arena has", function()
		for i = 0, 17 do
			local turn = 2 * math.pi * i / 18
			local s = stage(DROP, {}, { wall = 2.8, turn = turn })
			local yaw = s.arena:climbable(s.beast, "Drop")
			expect.truthy(yaw, `at {math.deg(turn)} degrees`)
			expect.near(math.cos((yaw :: number) - turn), -1, 1e-3, "it looks at the wall")
			s.done()
		end
	end)

	for _, name in { "Colosseum", "Underground", "Wasteland", "Nexus" } do
		t.test(`climb: every layout of {name} has walls for it, on at least two sides`, function()
			if not t.here then return "needs the walls of the local runner" end
			local definition, rows = require(Lab.Arenas[name]), {}
			local climb = Weapons.get(DROP.weapon).moves.Drop.rush.climb
			for _, layout in definition.layouts do
				local folder = Instance.new("Folder"); folder.Parent = workspace
				local place = ArenaPlace.build(Configure.of(definition, layout.name), CFrame.new(), folder, { light = false, fence = "Fence" })
				for _, p in folder:GetDescendants() do
					if p:IsA("BasePart") and p.CanCollide and p.CollisionGroup ~= "Fence" then table.insert(t.here.walls, { CFrame = p.CFrame, Size = p.Size }) end
				end
				local spots, sides, count, far = 0, {}, 0, math.ceil(place.radius)
				for x = -far, far, 4 do
					for z = -far, far, 4 do
						local at = Vector3.new(x, 0, z)
						local yaw = if place:holds(at) then Climbs.wall(at, climb, {}, nil) else nil
						if yaw then
							local side = math.round(math.deg(yaw :: number) / 10) % 36
							spots += 1
							if not sides[side] then sides[side] = true; count += 1 end
						end
					end
				end
				place:clear(); folder:Destroy(); table.clear(t.here.walls)
				expect.truthy(count >= 2 and spots >= 4, `{layout.name}: {spots} places, {count} sides`)
				table.insert(rows, `{layout.name} {spots}/{count}`)
			end
			return "places/sides: " .. table.concat(rows, ", ")
		end)
	end

	t.test("climb: its paws are on the wall and none of it is in the wall or in the ground", function()
		local rows = {}
		for _, turn in { 0, 0.6, -1.4 } do
			local out = CFrame.Angles(0, turn, 0)
			local s = stage(DROP, {}, { wall = 2.8, turn = turn })
			s.go()
			local c, move = s.beast.character, s.move
			local grid = c.structure.grid
			local low, deep, far = math.huge, 0, 0
			s.run(move.startup + move.active, function(i)
				if i % 3 ~= 0 then return false end
				local at, t = c:poseAt(1), c.now.actionT
				local behind = -math.huge
				for _, idx in grid:occupied() do
					local p = at.corner * (at.poses[buffer.readu8(grid.bone, idx)] * grid:center(idx))
					low, behind = math.min(low, p.Y), math.max(behind, out:PointToObjectSpace(p).Z)
				end
				if t > 0.13 * move.startup then deep = math.max(deep, behind) end -- before that its tail is where the wall is
				if t > 0.45 * move.startup and t < 0.98 * move.startup then far = math.max(far, 2.8 - behind) end
				return false
			end)
			expect.truthy(low > -0.35, `lowest {low}`); expect.truthy(deep < 2.8 + 0.6, `deepest {deep}`); expect.truthy(far < 0.7, `off the wall {far}`)
			s.done()
			table.insert(rows, string.format("lowest %.2f, deepest behind the wall %.2f, off it %.2f", low, deep - 2.8, far))
		end
		return table.concat(rows, "; ")
	end)

	t.test("climb: without a wall, with one too low or too far away it is refused, and whoever strikes it down there has it on its back", function()
		for _, more in { {}, { wall = 2.8, high = 7 }, { wall = 5 } } do
			local s = stage(DROP, {}, more)
			expect.equal(s.arena:climbable(s.beast, "Drop"), nil)
			local ok, why = s.arena:request(s.beast, { kind = "Attack", move = "Drop", pitch = 0 })
			expect.equal(ok, false); expect.equal(why, "no wall")
			s.done()
		end
		local s = stage(DROP, {}, { wall = 2.8 })
		s.go()
		s.run(0.9 * s.move.startup)
		CombatState.interrupt(s.beast.machine, { kind = "Hit", duration = 0.3, yaw = 0 }, s.arena.clock)
		expect.equal(s.doing(s.beast), "Dropped")
		local landed = s.run(1, function() return s.doing(s.beast) == "Knockdown" end)
		expect.truthy(landed and landed * DT > 0.3, "it falls for a while"); expect.equal(s.beast.character.now.air, 0)
		s.done()
	end)

	-- One move from its beginning to its end; at action time `at` one frame hangs for `long` seconds. solid: a box in its way, or its ground.
	local function hung(case, more, at: number, long: number, solid): number
		local s = stage(case, {}, more)
		local part
		if solid then
			part = Instance.new("Part"); part.Size, part.CFrame, part.Anchored, part.Parent = solid.Size, solid.CFrame, true, workspace
			if t.here then table.insert(t.here.walls, solid) end
		end
		s.go()
		local c = s.beast.character
		local from, did = c.now.frame.Position, false
		s.run(6, function()
			if not did and c.now.actionT >= at then did = true; s.arena:step(long) end
			return s.beast.machine.action == nil
		end)
		expect.truthy(did, "no frame hung")
		local way = ((c.now.frame.Position - from) * Vector3.new(1, 0, 1)).Magnitude
		if part then
			part:Destroy()
			if t.here then table.remove(t.here.walls, table.find(t.here.walls, solid)) end
		end
		s.done()
		return way
	end

	t.test("rush: a frame that hangs costs nothing of the way, and walls and edges hold it as well", function()
		local rows, off = {}, {}
		for _, case in {
			{ of = DROP, more = { wall = 2.8 } }, { of = POUNCE }, { of = RAM },
			{ of = { kit = "Ravager", weapon = "RavagerFists", move = "Seize" } }, { of = { kit = "Stalker", weapon = "StalkerClaws", move = "Claw" } }, -- a step forward
		} do
			local move = Weapons.get(case.of.weapon).moves[case.of.move]
			local whole = hung(case.of, case.more, 0, DT)
			expect.truthy(whole > 0.5, case.of.move)
			for _, at in { move.startup - 0.03, move.startup + 0.3 * move.active } do
				for _, long in { 0.3, 0.5 } do expect.near(hung(case.of, case.more, at, long), whole, 0.15, `{case.of.move}, {long} s at {at}`) end
			end
			table.insert(rows, string.format("%s %.1f", case.of.move, whole))
		end
		-- It ends where it would have ended without: at a thin wall, at an edge, and along a wall that it only grazes.
		for name, solid in {
			wall = { CFrame = CFrame.new(0, 5, -12), Size = Vector3.new(40, 10, 0.2) },
			edge = { CFrame = CFrame.new(0, -0.5, 8), Size = Vector3.new(40, 1, 40) },
			graze = { CFrame = CFrame.new(0, 5, -10) * CFrame.Angles(0, math.rad(70), 0), Size = Vector3.new(40, 10, 1) },
		} do
			for _, case in { RAM, POUNCE } do
				local move = Weapons.get(case.weapon).moves[case.move]
				local whole, told = hung(case, nil, 0, DT, solid), {}
				for _, at in { -0.03, 0.05, 0.2, 0.3, 0.35 } do
					local way = hung(case, nil, move.startup + at, 0.5, solid)
					table.insert(told, string.format("%.1f", way))
					table.insert(off, { name = `{case.move} {name}, hung at {at}: {way} for {whole}`, by = math.abs(way - whole) })
				end
				table.insert(rows, string.format("%s %s %.1f: %s", case.move, name, whole, table.concat(told, " ")))
			end
		end
		local worst = off[1]
		for _, o in off do worst = if o.by > worst.by then o else worst end
		expect.truthy(worst.by < 0.6, `{worst.name}; {table.concat(rows, "; ")}`)
		return table.concat(rows, ", ")
	end)

	t.test("rush: a barricade gives way before it is there, from the first step of the dash and however long that takes", function()
		local FROM = Vector3.new(-17.6, 20, 138.5) -- on a pillar of the Old Ring, a barricade right in front of it
		for _, case in { { turn = 32, long = DT }, { turn = 0, long = DT }, { turn = -8, long = 0.4 }, { turn = -16, long = 0.4 } } do
			local folder, bodies = Instance.new("Folder"), Instance.new("Folder")
			folder.Parent, bodies.Parent = workspace, workspace
			local place = ArenaPlace.build(Configure.of(require(Lab.Arenas.Colosseum), "OldRing"), CFrame.new(0, 20, 120), folder, { light = false })
			local arena = Arena.new(bodies, { looseCubes = false })
			arena.walls = { bodies, place.loose }
			local stands = -1
			local function step(dt)
				place:step(dt, arena.fighters)
				local n = 0
				for _, s in place.solids do if s.breaks then n += 1 end end
				if t.here and n ~= stands then -- what can be run into now
					table.clear(t.here.walls)
					for _, p in folder:GetDescendants() do
						if p:IsA("BasePart") and p.CanCollide and not p:IsDescendantOf(place.loose) then table.insert(t.here.walls, { CFrame = p.CFrame, Size = p.Size }) end
					end
				end
				stands = n
				arena:step(dt)
			end
			local to = FROM + CFrame.Angles(0, math.rad(case.turn), 0) * Vector3.new(12.6, 0, -7.9)
			local beast = arena:spawn({ kit = Kit.get("Stalker"), frame = CFrame.lookAt(FROM, to) })
			Legs.new(beast.character, { exclude = arena.walls })
			for _ = 1, 6 do step(DT) end
			local all = stands
			local ok, why = arena:request(beast, { kind = "Attack", move = "Drop", pitch = 0 })
			expect.truthy(ok, why)
			local c, did = beast.character, false
			for _ = 1, 400 do
				local now = not did and c.now.actionT >= Weapons.get(DROP.weapon).moves.Drop.startup + 0.004
				did = did or now
				step(if now then case.long else DT)
				if not beast.machine.action then break end
			end
			local way = ((c.now.frame.Position - FROM) * Vector3.new(1, 0, 1)).Magnitude
			place:clear(); folder:Destroy(); bodies:Destroy()
			if t.here then table.clear(t.here.walls) end
			expect.truthy(did and stands < all, `turn {case.turn}: it stands`); expect.truthy(way > 14.5, `turn {case.turn}: {way} studs`)
		end
	end)

	t.test("rush: no guard stops it, a roll does, and with a lost leg it is refused", function()
		local s = stage(RAM, { { at = Vector3.new(0, 0, -12) } })
		s.arena:request(s.men[1], { kind = "Guard", line = "Left" })
		s.go()
		expect.truthy(s.run(2, function() return s.doing(s.men[1]) == "Knockdown" end), "through the guard")
		s.done()
		s = stage(RAM, { { at = Vector3.new(0, 0, -12) } })
		s.go()
		s.run(s.move.startup - 0.1)
		s.arena:request(s.men[1], { kind = "Roll", yaw = -math.pi / 2, facing = math.pi })
		s.run(1.2)
		expect.equal(s.lost[s.men[1]], 0, "rolled aside")
		s.done()
		s = stage(RAM, {})
		s.beast.status = table.clone(s.beast.status)
		s.beast.status.limbs = table.clone(s.beast.status.limbs)
		s.beast.status.limbs.LeftLeg = false
		local ok, why = s.arena:request(s.beast, { kind = "Attack", move = "Ram", pitch = 0 })
		expect.equal(ok, false); expect.equal(why, "needs all legs")
		s.done()
	end)
end
