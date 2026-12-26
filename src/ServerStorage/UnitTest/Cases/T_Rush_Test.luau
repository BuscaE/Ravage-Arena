--!native
-- Moves that carry the body along: the Ravager's Ram and the Stalker's Pounce. How far, over whom, and what ends them early.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local CombatState = require(Core.CombatState)
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local Arena = require(Lab.Arena)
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
			local p = Instance.new("Part")
			p.Size, p.CFrame, p.Anchored, p.Parent = Vector3.new(40, 20, 2), CFrame.new(0, 10, more.wall - 1), true, workspace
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
