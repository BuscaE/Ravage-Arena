--!native
-- The roll: when it may start, what it costs, and that it gets a body out of the way exactly while it says so.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local Vitals = require(Core.Vitals)
	local Locomotion = require(Core.Locomotion)
	local CombatState = require(Core.CombatState)
	local Arena = require(Lab.Arena)
	local Legs = require(Lab.Legs)
	local expect = t.expect

	local DT = 1 / 60
	local ROLL = Locomotion.ROLL
	local WHOLE = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }
	local function caps(extra)
		local c = { alive = true, limbs = WHOLE, weapon = "Longsword", hand = "RightArm" }
		for k, v in extra or {} do c[k] = v end
		return c
	end
	local SLASH = Weapons.get("Longsword").moves.Slash

	---------------------------------------------------------------- when
	t.test("roll: out of standing, a guard and an early windup, not out of a committed blow or a stagger", function()
		local function after(first, wait, c)
			local m = CombatState.new()
			if first then assert(CombatState.request(m, first, 0, caps())) end
			local ok, why = CombatState.request(m, { kind = "Roll", yaw = 1 }, wait, c or caps())
			return ok, why, m
		end
		local slash = { kind = "Attack", move = "Slash" }
		for name, case in { standing = { nil, 0 }, guard = { { kind = "GuardUp" }, 0.05 }, ["early windup"] = { slash, 0.1 } } do
			local ok, why, m = after(case[1], case[2])
			expect.truthy(ok, `{name}: {why}`); expect.equal(m.action.kind, "Roll", name)
			expect.near(m.action.yaw, 1, 1e-9); expect.equal(m.action.duration, ROLL.time)
		end
		local ok, why = after(slash, SLASH.startup - 0.02)
		expect.truthy(not ok and why == "too late", why)
		ok, why = after(slash, SLASH.startup + 0.05)
		expect.truthy(ok, "asked for in the swing it waits")
		ok, why = after(nil, 0, caps({ limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = false } }))
		expect.truthy(not ok and why == "needs both legs", why)
		ok, why = after(nil, 0, caps({ winded = true }))
		expect.truthy(not ok and why == "stamina", why)
		local m = CombatState.new()
		for _, bad in { 0 / 0, math.huge } do expect.truthy(not CombatState.request(m, { kind = "Roll", yaw = bad }, 0, caps())) end
		CombatState.update(m, 0, caps())
		CombatState.interrupt(m, { kind = "Hit", duration = 0.5 }, 0)
		ok, why = CombatState.request(m, { kind = "Roll" }, 0.1, caps())
		expect.truthy(not ok and why == "staggered", why)
	end)

	t.test("roll: a recovery can be cut short only late, a recoil not at all", function()
		for _, id in { "Longsword", "Katana", "Hammer" } do
			local move = Weapons.get(id).moves[Weapons.get(id).slots.Heavy]
			local c = caps({ weapon = id })
			local m = CombatState.new()
			assert(CombatState.request(m, { kind = "Attack", move = move.id }, 0, c))
			local over = move.startup + move.active
			local free = over + 0.55 * move.recovery
			assert(CombatState.request(m, { kind = "Roll" }, free - 0.1, c))
			CombatState.update(m, free - 0.01, c)
			expect.equal(m.action.kind, "Attack", id)
			CombatState.update(m, free + 0.001, c)
			expect.equal(m.action.kind, "Roll", id)
		end
		local m = CombatState.new()
		assert(CombatState.request(m, { kind = "Attack", move = "Slash" }, 0, caps()))
		CombatState.interrupt(m, { kind = "Blocked", at = 0.3, duration = 0.4 }, 0.3)
		assert(CombatState.request(m, { kind = "Roll" }, 0.6, caps()))
		CombatState.update(m, 0.69, caps()); expect.equal(m.action.kind, "Attack", "still knocked back")
		CombatState.update(m, 0.701, caps()); expect.equal(m.action.kind, "Roll")
	end)

	t.test("roll: nobody strikes or guards in one; a blow asked for in it follows at its end", function()
		local m = CombatState.new()
		assert(CombatState.request(m, { kind = "Roll" }, 0, caps()))
		expect.truthy(not CombatState.request(m, { kind = "GuardUp" }, 0.1, caps()), "guard")
		expect.truthy(not CombatState.request(m, { kind = "Feint" }, 0.1, caps()), "feint")
		expect.truthy(CombatState.request(m, { kind = "Attack", move = "Chop" }, 0.25, caps()))
		CombatState.update(m, ROLL.time - 0.001, caps()); expect.equal(m.action.kind, "Roll")
		CombatState.update(m, ROLL.time + 0.001, caps()); expect.equal(m.action.move, "Chop")
		expect.near(m.action.startup, Weapons.get("Longsword").moves.Chop.startup, 1e-9)
		-- losing a leg ends it
		m = CombatState.new()
		CombatState.update(m, 0, caps())
		assert(CombatState.request(m, { kind = "Roll" }, 0, caps()))
		CombatState.update(m, 0.35, caps({ limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = false } }))
		expect.equal(m.action.kind, "Stagger")
	end)

	---------------------------------------------------------------- what it is worth
	local function duel(distance: number, legs: boolean?)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, evaded = 0, touched = 0, lost = 0, vitals = 0 }
		s.a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(), weapon = "Longsword" })
		s.v = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -distance), Vector3.zero), weapon = "Longsword" })
		if legs then Legs.new(s.v.character, { others = function() return { s.a.character } end }) end
		arena.listener = {
			impact = function(e) if e.on == s.v.id then if e.kind == "Evaded" then s.evaded += 1 else s.touched += 1 end end end,
			damaged = function(f, cells) if f == s.v then s.lost += #cells end end,
			vitals = function(f) if f == s.v then s.vitals += 1 end end,
		}
		function s.run(steps)
			for _ = 1, steps do arena:step(DT) end
		end
		function s.done()
			arena:clear()
			folder:Destroy()
		end
		s.run(3)
		return s
	end

	-- One blow at a body that rolls `wait` steps after it began, without moving away: only the roll can save it.
	--   x: it was hit   o: a contact did not count, and nothing is lost   +: hit, and the rest of the blow did not count
	--   .: no contact at all, the blow went over a body that is down
	local function rolled(move: string, pitch: number, wait: number, rtt: number): string
		local s = duel(3.3)
		local function attack() assert(s.arena:request(s.a, { kind = "Attack", move = move, pitch = pitch }, rtt)) end
		local function roll() s.arena:request(s.v, { kind = "Roll", yaw = 0 }) end -- refused when the blade was faster
		if wait < 0 then roll() else attack() end
		s.run(math.abs(wait))
		if wait < 0 then attack() else roll() end
		for _ = 1, 45 do
			local blow = s.a.character.attack
			if blow and blow.elapsed > blow.startup + blow.active + 2 * DT then break end
			s.run(1)
		end
		expect.truthy(s.evaded <= 1, "told once")
		expect.equal(s.lost > 0, s.touched > 0, "what is told and what is lost")
		s.done()
		return if s.lost > 0 then (if s.evaded > 0 then "+" else "x") elseif s.evaded > 0 then "o" else "."
	end

	-- A chop comes down through every height, so it meets a body however low its roll takes it.
	t.test("roll: a blade that arrives inside its window misses for good, before and after it cuts", function()
		local out = {}
		-- round trip, the first wait to try, and how far back the attacker's targets are posed (capped by Config.MaxRewind)
		for _, case in { { 0, 0, 0 }, { 0.08, -6, 0.11 }, { 0.16, -9, 0.15 } } do
			local rtt, first, rewind = case[1], case[2], case[3]
			local windows = {}
			local row = {}
			for wait = first, first + 24 + math.ceil(rewind / DT) do -- some to spare at the end: where the window begins depends on the stances
				local what = rolled("Chop", 0, wait, rtt)
				table.insert(row, what)
				if what == "o" then table.insert(windows, wait) end
				if wait % 8 == 0 then task.wait() end
			end
			local size = #windows * DT
			-- The blade's touch is one moment in each of the two views: a roll saves the body when it was in its window in
			-- either, and in no other case. Up to four starts fewer: the body is not equally high in both, so the views do not
			-- quite join.
			local most = ROLL.evadeTo - ROLL.evadeFrom + rewind
			expect.truthy(size <= most + DT and size >= most - 4 * DT, `rtt {rtt}: {size} s of {most}: {table.concat(row)}`)
			expect.truthy(row[1] ~= "o" and row[#row] ~= "o", `rtt {rtt}: too early and too late are hit: {table.concat(row)}`)
			expect.equal(windows[#windows] - windows[1] + 1, #windows, "without holes")
			table.insert(out, `rtt {rtt}: {table.concat(row)}`)
		end
		return table.concat(out, ", ")
	end)

	-- A level blade may also pass over it. That saves too, and says nothing of an evasion.
	t.test("roll: under a level blade it is safe whenever its window or its height says so, and hit when it is late", function()
		local row = {}
		for wait = 0, 24, 2 do
			table.insert(row, rolled("Slash", -0.1, wait, 0))
		end
		local line = table.concat(row)
		expect.truthy(string.find(line, "[o.][o.][o.][o.]"), line); expect.truthy(string.find(line, "[x+]$"), `the last start is too late: {line}`)
		return line
	end)

	t.test("roll: with legs it carries the body its distance, where it was asked to go", function()
		for _, yaw in { 0, math.pi / 2, math.pi, -2 } do
			local s = duel(20, true)
			local frame = s.v.character.now.frame
			assert(s.arena:request(s.v, { kind = "Roll", yaw = yaw }))
			s.run(40)
			local moved = s.v.character.now.frame.Position - frame.Position
			expect.near(moved.Magnitude, ROLL.distance, 0.5, `yaw {yaw}`)
			local facing = Locomotion.yawOf(frame.LookVector, 0)
			expect.truthy(moved.Unit:Dot(Locomotion.direction(facing, yaw)) > 0.99, `yaw {yaw}`)
			s.done()
		end
	end)

	t.test("roll: costs stamina when it starts, once; without enough of it there is none", function()
		local s = duel(20)
		for i = 1, 3 do
			local ok, why = s.arena:request(s.v, { kind = "Roll", yaw = 0 })
			expect.truthy(ok, `roll {i}: {why}`)
			s.run(34)
			expect.equal(s.vitals, i)
		end
		local left = s.v.vitals.stamina
		expect.truthy(left < Vitals.ROLL, `{left} left`)
		local ok, why = s.arena:request(s.v, { kind = "Roll", yaw = 0 })
		expect.truthy(not ok and why == "stamina", why)
		s.run(120)
		expect.truthy(s.v.vitals.stamina > Vitals.ROLL, "it comes back")
		-- asked for during a swing: paid when it happens
		local before = s.vitals
		assert(s.arena:request(s.v, { kind = "Attack", move = "Slash" }))
		s.run(math.round((SLASH.startup + SLASH.active + 0.05) / DT))
		assert(s.arena:request(s.v, { kind = "Roll", yaw = 0 }))
		expect.equal(s.vitals, before)
		s.run(20)
		expect.equal(s.v.machine.action.kind, "Roll"); expect.equal(s.vitals, before + 1)
		s.done()
	end)
end
