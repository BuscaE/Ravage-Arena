--!native
-- What a full meter buys, what it costs, and that nothing of it is ever left on.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local CombatState = require(Core.CombatState)
	local Locomotion = require(Core.Locomotion)
	local Vitals = require(Core.Vitals)
	local Arena = require(Lab.Arena)
	local Obstacles = require(Lab.Obstacles)
	local Ultimates = require(Lab.Ultimates)
	local expect = t.expect

	local DT = 1 / 60
	local AIR, DASH, TITAN = Weapons.get("Longsword").moves.AirSlash, Weapons.get("Katana").moves.FlashDash, Weapons.get("Hammer").moves.Titan

	-- places: { x, z, kit?, weapon? }; the first fighter stands at the origin, holds `weapon` and looks along -Z.
	local function stage(weapon, places, full)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, f = {}, told = {}, lost = {} }
		s.f[1] = arena:spawn({ kitName = "Player", frame = CFrame.new(), weapon = weapon, loadout = { weapon, "Sword" } })
		for _, p in places do
			local at = Vector3.new(p[1], 0, p[2])
			table.insert(s.f, arena:spawn({ kitName = p[3] or "Player", frame = CFrame.lookAt(at, Vector3.zero), weapon = p[4] }))
		end
		arena.listener = {
			impact = function(e) table.insert(s.told, e) end,
			damaged = function(f, cells) s.lost[f] = (s.lost[f] or 0) + #cells end,
		}
		if full ~= false then s.f[1].vitals.meters[weapon] = 1 end
		function s.run(seconds, each)
			for _ = 1, math.round(seconds / DT) do
				arena:step(DT)
				if each then each() end
			end
		end
		function s.count(kind, on)
			local n = 0
			for _, e in s.told do
				if e.kind == kind and (on == nil or e.on == on.id) then n += 1 end
			end
			return n
		end
		function s.done()
			arena:clear()
			folder:Destroy()
		end
		s.run(0.1)
		return s
	end
	local function use(s, move, pitch)
		return s.arena:request(s.f[1], { kind = "Attack", move = move, pitch = pitch or 0 })
	end
	-- What a legged mover would do: carries the body of a dash.
	local function carry(f, wallZ)
		local start, far = f.character.now.frame, 0
		f.character.drive = function(dt)
			local now = f.character.now
			far = math.max(far, (Locomotion.carried(now.action, now.actionT + dt)))
			local z = -far
			return start * CFrame.new(0, 0, if wallZ then math.max(z, wallZ) else z), 0
		end
	end
	-- Runs with something solid in the world: `hit` and `visible` replace the raycasts.
	local function solid(hit, visible, body)
		local oldHit, oldVisible = Obstacles.hit, Obstacles.visible
		Obstacles.hit, Obstacles.visible = hit or oldHit, visible or oldVisible
		local ok, why = pcall(body)
		Obstacles.hit, Obstacles.visible = oldHit, oldVisible
		assert(ok, why)
	end

	---------------------------------------------------------------- the meter
	t.test("meter: only a full one starts an ultimate, using it empties it, and it is spent even if the windup fails", function()
		for weapon, move in { Longsword = "AirSlash", Katana = "FlashDash", Hammer = "Titan" } do
			local s = stage(weapon, {}, false)
			local f = s.f[1]
			for _, level in { 0, 0.5, 0.999 } do
				f.vitals.meters[weapon] = level
				local ok, why = use(s, move)
				expect.truthy(not ok, weapon); expect.equal(why, "meter"); expect.equal(f.vitals.meters[weapon], level)
			end
			f.vitals.meters[weapon] = 1
			s.run(3)
			expect.equal(f.vitals.meters[weapon], 1, "it waits")
			assert(use(s, move))
			expect.equal(f.vitals.meters[weapon], 0)
			expect.truthy(not s.arena:request(f, { kind = "Feint" }), "no taking it back")
			expect.truthy(not s.arena:request(f, { kind = "Roll", yaw = 0 }), "nor rolling out of the windup")
			CombatState.interrupt(f.machine, { kind = "Hit", duration = 0.5 }, s.arena.clock)
			s.run(2)
			expect.equal(f.vitals.meters[weapon], 0); expect.equal(s.count("Ultimate"), 0); expect.equal(f.growth, nil); expect.equal(#s.arena.waves, 0)
			expect.truthy(not use(s, move), "not twice")
			s.done()
		end
	end)

	t.test("meter: real cuts fill it, an ultimate does not, and another weapon has its own", function()
		local s = stage("Longsword", { { 0, -3 } }, false)
		local f = s.f[1]
		assert(use(s, "Slash"))
		s.run(1)
		local earned = f.vitals.meters.Longsword or 0
		expect.truthy(earned > 0 and earned < 1, `a slash earns {earned}`)
		expect.equal(f.vitals.meters.Katana, nil)
		s.done()
		for weapon, move in { Longsword = "AirSlash", Katana = "FlashDash" } do
			local u = stage(weapon, { { 0, -4 } })
			if weapon == "Katana" then carry(u.f[1]) end
			assert(use(u, move))
			u.run(1.5)
			expect.truthy((u.lost[u.f[2]] or 0) > 50, `{move} cuts: {u.lost[u.f[2]]}`)
			expect.equal(u.f[1].vitals.meters[weapon], 0, move)
			u.done()
		end
	end)

	---------------------------------------------------------------- air slash
	t.test("air slash: cuts the first three in its way once each, in the order of the way and not of the list", function()
		for _, order in { { -6, -10, -14, -18 }, { -18, -14, -10, -6 } } do
			local places = {}
			for _, z in order do table.insert(places, { 0, z }) end
			local s = stage("Longsword", places)
			assert(use(s, "AirSlash"))
			s.run(1.6)
			for i, z in order do
				local f = s.f[i + 1]
				if z == -18 then
					expect.equal(s.lost[f], nil, "the fourth is spared")
				else
					expect.truthy((s.lost[f] or 0) > 50, `{z}: {s.lost[f]}`); expect.equal(s.count("Flesh", f), 1); expect.truthy(not f.status.alive, `{z} is cut in two`)
				end
			end
			expect.equal(s.count("Ultimate"), 1); expect.equal(#s.arena.waves, 0)
			expect.equal(next(s.arena.world.contacts), nil); expect.equal(next(s.arena.world.left), nil)
			s.done()
		end
	end)

	t.test("air slash: no guard stops it, a roll does, and it ends at its range", function()
		local s = stage("Longsword", { { 0, -8, "Player", "Longsword" }, { 0, -12 }, { 0, -40 } })
		local guard, roller, far = s.f[2], s.f[3], s.f[4]
		assert(s.arena:request(guard, { kind = "GuardUp", move = "Left", pitch = 0 }))
		s.run(0.3)
		assert(use(s, "AirSlash", -0.13)) -- low enough to meet a body that is curled up
		local arrives = AIR.startup + 10.5 / AIR.ultimate.speed
		s.run(arrives - 0.15)
		assert(s.arena:request(roller, { kind = "Roll", yaw = 0 }))
		s.run(1.5)
		expect.truthy((s.lost[guard] or 0) > 50, "through the guard"); expect.equal(s.count("Blocked"), 0)
		expect.equal(s.lost[roller], nil); expect.equal(s.count("Evaded", roller), 1)
		expect.equal(s.lost[far], nil); expect.equal(#s.arena.waves, 0)
		s.done()
	end)

	t.test("air slash: something solid ends it, and shelters what is beside it", function()
		solid(function(from, to)
			local wall = -9
			if from.Z >= wall and to.Z < wall then
				return from:Lerp(to, (from.Z - wall) / (from.Z - to.Z))
			end
			return nil
		end, nil, function()
			local s = stage("Longsword", { { 0, -6 }, { 0, -12 } })
			assert(use(s, "AirSlash"))
			s.run(1.6)
			expect.truthy(s.lost[s.f[2]], "before the wall"); expect.equal(s.lost[s.f[3]], nil, "behind it")
			expect.equal(s.count("Wall"), 1)
			for _, e in s.told do
				if e.kind == "Wall" then expect.near(e.point.Z, -9, 0.01) end
			end
			s.done()
		end)
		solid(nil, function(_, to) return to.X < 0 end, function()
			local s = stage("Longsword", { { -1.5, -6 }, { 2.2, -8 } })
			assert(use(s, "AirSlash"))
			s.run(1.6)
			expect.truthy(s.lost[s.f[2]], "in the open"); expect.equal(s.lost[s.f[3]], nil, "behind a corner")
			s.done()
		end)
	end)

	t.test("air slash: the same whatever the frame rate, and gone with whoever sent it", function()
		local lost = {}
		for i, rate in { 30, 60, 144 } do
			local s = stage("Longsword", { { 0.4, -7 }, { -0.5, -13 } })
			assert(use(s, "AirSlash"))
			for _ = 1, math.round(1.6 * rate) do s.arena:step(1 / rate) end
			lost[i] = { s.lost[s.f[2]] or 0, s.lost[s.f[3]] or 0 }
			s.done()
		end
		for i = 2, 3 do
			for k = 1, 2 do
				expect.truthy(math.abs(lost[i][k] - lost[1][k]) <= 0.05 * lost[1][k] + 2, `body {k}: {lost[1][k]} and {lost[i][k]} voxels`)
			end
		end
		local s = stage("Longsword", { { 0, -14 } })
		assert(use(s, "AirSlash"))
		s.run(AIR.startup + 0.05)
		expect.equal(#s.arena.waves, 1)
		s.arena:remove(s.f[1])
		s.run(1)
		expect.equal(#s.arena.waves, 0); expect.equal(s.lost[s.f[2]], nil)
		s.done()
	end)

	---------------------------------------------------------------- flash dash
	t.test("flash dash: through everybody in the way, each cut once, beyond them at the end", function()
		local s = stage("Katana", { { 0, -3.5 }, { 0.5, -6.5 } })
		local f = s.f[1]
		carry(f)
		assert(use(s, "FlashDash"))
		s.run(1.2)
		expect.near(-f.character.now.frame.Position.Z, DASH.ultimate.distance, 0.05)
		for i = 2, 3 do
			expect.truthy((s.lost[s.f[i]] or 0) > 50, `{i}: {s.lost[s.f[i]]}`); expect.equal(s.count("Flesh", s.f[i]), 1)
		end
		expect.equal(s.count("Ultimate"), 1)
		s.done()
	end)

	t.test("flash dash: nothing hits it in its active window, everything does before and after, whatever interrupts it", function()
		local a = { id = 1, kind = "Attack", weapon = "Katana", move = "FlashDash", limb = "RightArm", pitch = 0, startup = DASH.startup, duration = 1 }
		for time = 0, 1.2, 0.005 do
			local u = (time - DASH.startup) / DASH.active
			if math.abs(u) > 0.01 and math.abs(u - 1) > 0.01 then
				expect.equal(CombatState.evading(a, time), u > 0 and u < 1, `{time}`)
			end
		end
		local stopped = table.clone(a)
		stopped.stopAt = DASH.startup + 0.05
		expect.truthy(CombatState.evading(stopped, DASH.startup + 0.04)); expect.truthy(not CombatState.evading(stopped, DASH.startup + 0.06), "stopped")
		local short = table.clone(a)
		short.startup /= 2
		expect.truthy(CombatState.evading(short, short.startup + 0.05), "as a riposte"); expect.truthy(not CombatState.evading(short, short.startup + DASH.active + 0.01))

		-- Everything that may end the action in the middle of the window ends the evasion with it.
		for _, event in { "Hit", "Knockdown", "WeaponLost", "Parried", "Wall", "Clash" } do
			local s = stage("Katana", {})
			local f = s.f[1]
			assert(use(s, "FlashDash"))
			s.run(DASH.startup + 0.07)
			local c = f.character
			expect.truthy(c.structure.evades(1), "in the window")
			CombatState.interrupt(f.machine, { kind = event, duration = 0.5 }, s.arena.clock)
			s.run(DT)
			expect.truthy(not c.structure.evades(1), event)
			s.run(1.5, function() expect.truthy(not c.structure.evades(1), `{event}, later`) end)
			s.done()
		end

		-- And in a fight: a slash that would cut it during the window, and one that comes later.
		local hits = {}
		for _, wait in { 0, 0.5 } do
			local s = stage("Katana", { { 0, -3, "Player", "Longsword" } })
			local slash = Weapons.get("Longsword").moves.Slash
			local lead = DASH.startup + 0.03 + wait - slash.startup - 0.02
			assert(use(s, "FlashDash")) -- nobody carries the body: it stays in reach
			s.run(math.max(0, lead))
			s.arena:request(s.f[2], { kind = "Attack", move = "Slash", pitch = 0 })
			s.run(1.2)
			table.insert(hits, { s.lost[s.f[1]] or 0, s.count("Evaded", s.f[1]), (s.lost[s.f[2]] or 0) > 0 })
			s.done()
		end
		expect.equal(hits[1][1], 0, "untouched in the window"); expect.truthy(hits[1][2] > 0, "though it would have been hit")
		expect.truthy(hits[2][1] > 0, "and cut afterwards")
	end)

	t.test("flash dash: a wall in its way holds the body and the cut", function()
		local s = stage("Katana", { { 0, -8 } })
		carry(s.f[1], -4)
		assert(use(s, "FlashDash"))
		s.run(1.2)
		expect.near(s.f[1].character.now.frame.Position.Z, -4, 1e-3); expect.equal(s.lost[s.f[2]], nil)
		s.done()
	end)

	---------------------------------------------------------------- titan
	local function grownNow(f) return f.character.active and f.character.now.grown or 0 end

	t.test("titan: grows, stays, shrinks back by itself, and is drawn as large as it hits", function()
		local grow = TITAN.ultimate
		expect.equal(Weapons.grown(grow, 0), 0); expect.equal(Weapons.grown(grow, grow.rise), 1)
		expect.equal(Weapons.grown(grow, grow.rise + grow.time), 1); expect.near(Weapons.grown(grow, grow.rise + grow.time + grow.sink), 0, 1e-9)
		expect.equal(Weapons.scale(grow, 1), 10); expect.equal(Weapons.scale(nil, 1), 1)
		local s = stage("Hammer", {})
		local f = s.f[1]
		assert(use(s, "Titan"))
		s.run(TITAN.startup - 0.05)
		expect.equal(f.growth, nil, "not in the windup")
		local seen, high, before = 0, 0, 0
		s.run(6, function()
			local g = grownNow(f)
			expect.truthy(math.abs(g - before) < 0.06, "without a jump")
			before = g
			if g > 0 then seen += DT end
			if g == 1 then high += DT end
		end)
		expect.near(seen, grow.rise + grow.time + grow.sink, 0.04); expect.near(high, grow.time, 0.04)
		expect.equal(f.growth, nil); expect.equal(f.character.now.grown, nil)
		s.done()
	end)

	t.test("titan: always shrinks back: struck, thrown down, disarmed, weapon changed, dead", function()
		local ends = {
			struck = function(s, f) CombatState.interrupt(f.machine, { kind = "Hit", duration = 0.4 }, s.arena.clock) end,
			down = function(s, f) CombatState.interrupt(f.machine, { kind = "Knockdown" }, s.arena.clock) end,
			disarmed = function(_, f) f.character:dropWeapon() end,
			changed = function(s, f) assert(s.arena:request(f, { kind = "Equip", place = 2 })) end,
			dead = function(s, f)
				local st = f.character.structure
				local attack = { id = 7e7, elapsed = 0, profile = Weapons.TITAN, told = {} }
				s.arena.world:crush(attack, st, f.character.now.frame.Position + Vector3.yAxis * 2.5, 2, 5000, Vector3.zAxis)
				s.arena.world:commitAll({ attack })
			end,
		}
		for name, stop in ends do
			local s = stage("Hammer", {})
			local f = s.f[1]
			assert(use(s, "Titan"))
			s.run(1.6)
			expect.equal(grownNow(f), 1, name)
			stop(s, f)
			s.run(TITAN.ultimate.sink + 2 * DT)
			expect.equal(grownNow(f), 0, name); expect.equal(f.growth, nil, name)
			s.run(1, function() expect.equal(grownNow(f), 0, name) end)
			s.done()
		end
	end)

	t.test("titan: a blow destroys everybody it meets, near and far, with a bounded number of voxels", function()
		local s = stage("Hammer", { { 0, -14 }, { 6, -24 }, { -8, -27, "Brute" }, { 0, -60 }, { 0, 14 } })
		assert(use(s, "Titan"))
		s.run(TITAN.startup + 0.5)
		local worst = 0
		s.arena.listener.damaged = function(f, cells)
			s.lost[f] = (s.lost[f] or 0) + #cells
			worst = math.max(worst, #cells)
		end
		assert(use(s, "Swing"))
		local slowest = 0
		for _ = 1, 84 do
			local t0 = os.clock()
			s.arena:step(DT)
			slowest = math.max(slowest, os.clock() - t0)
		end
		for i = 2, 4 do
			expect.truthy(not s.f[i].status.alive, `{i} is destroyed ({s.lost[s.f[i]]})`)
			expect.equal(s.count("Crush", s.f[i]) + s.count("Heavy", s.f[i]) > 0, true, `{i} is told`)
		end
		expect.truthy(s.f[5].status.alive and not s.lost[s.f[5]], "out of reach"); expect.truthy(s.f[6].status.alive, "behind its back")
		expect.truthy(worst <= Ultimates.MOST + 200, `{worst} voxels at once`)
		expect.equal(s.f[1].vitals.meters.Hammer, 0, "it earns nothing")
		s.done()
		return `at most {worst} voxels of a body, slowest step {math.round(slowest * 1000)} ms here`
	end)

	t.test("titan: the haft strikes as thin as it is drawn, from the hand to the head", function()
		local boxes = Ultimates.scaled(Weapons.get("Hammer").boxes, Weapons.scale(TITAN.ultimate, 1), Weapons.shaft(TITAN.ultimate, 1))
		local head, haft = boxes[1], boxes[2]
		expect.near(head.size.X, 17, 1e-6); expect.near(haft.size.X, 0.6, 1e-6)
		local near, far = -haft.offset.Z - haft.size.Z / 2, -haft.offset.Z + haft.size.Z / 2
		expect.near(near, 0.77, 1e-6); expect.truthy(far >= -head.offset.Z - head.size.Z / 2 and far < -head.offset.Z, `reaches the head: {far}`)
		local grip = CFrame.new(0, 3, 0)
		expect.truthy(Ultimates.meets(boxes, grip, Vector3.new(0, 0, -3), 5, 1), "somebody right in front")
		expect.truthy(Ultimates.meets(boxes, grip, Vector3.new(1.2, 0, -14), 5, 1), "beside the haft")
		expect.equal(Ultimates.meets(boxes, grip, Vector3.new(1.6, 0, -14), 5, 1), nil, "where only a haft ten times as thick would be")
		-- And in a fight: close up and between hand and head.
		local s = stage("Hammer", { { 0, -3.5 }, { -3, -9 } })
		assert(use(s, "Titan"))
		s.run(TITAN.startup + 0.5)
		assert(use(s, "Swing"))
		s.run(1.2)
		expect.truthy(not s.f[2].status.alive and not s.f[3].status.alive, "both are struck")
		s.done()
	end)

	t.test("titan: whoever it kills bursts, one body in a step; a giant that lives through it does not", function()
		local Monsters = require(game:GetService("ServerStorage").UnitTest.Monsters)
		-- Three so close together that the head crosses two of them in the same step.
		local s = stage("Hammer", { { -2, -20 }, { 0, -20 }, { 2, -20 } })
		local giant = s.arena:spawn({ kit = Kit.load(Monsters.Colossus()), frame = CFrame.lookAt(Vector3.new(14, 0, -16), Vector3.zero) })
		assert(use(s, "Titan"))
		s.run(TITAN.startup + 0.5)
		local world, step = s.arena.world, 0
		local burst, killed, by, reported = {}, {}, {}, 0
		local shatter = world.shatter
		world.shatter = function(...)
			local report = shatter(...)
			local _, part, _, _, pieces = ...
			table.insert(burst, { step = step, of = part.source, chunks = report.components, pieces = pieces, cells = part.grid.count })
			return report
		end
		s.arena.listener.damaged = function(f, cells, _, from)
			by[f] = from
		end
		s.arena.listener.died = function(f) killed[f] = step end
		assert(use(s, "Swing"))
		for i = 1, 90 do
			step = i
			for _, report in s.arena:step(DT) do reported += if report.components > 1 and report.destroyed == 0 and #report.attacks == 0 then 1 else 0 end
		end
		local together = false
		for i, b in burst do
			expect.truthy(b.chunks > 1, "into chunks")
			if i > 1 then expect.truthy(b.step > burst[i - 1].step, "one in a step") end
		end
		for i = 2, 4 do
			local f = s.f[i]
			expect.truthy(killed[f], `{i} is dead`)
			for j = 2, i - 1 do together = together or killed[f] == killed[s.f[j]] end
			-- However the crater has cut it: what is left of it is in pieces, and no lump of it lies there whole.
			local chunks = 0
			for _, b in burst do
				if b.of == f.character.structure.source then
					chunks += b.chunks
					expect.truthy(b.step > killed[f] and b.step <= killed[f] + 9, `{b.step - killed[f]} steps later`)
				end
			end
			expect.truthy(chunks >= 8 and chunks <= 14, `{i} bursts into {chunks}`)
			for _, piece in world.structures do
				if piece.source == f.character.structure.source then expect.truthy(piece.grid.count < 220, `a lump of {piece.grid.count}`) end
			end
			expect.equal(by[f], s.f[1].id, "and it is known who did it")
		end
		expect.truthy(together, "two were killed in one step"); expect.equal(reported, #burst, "every burst is in the reports")
		expect.truthy((s.count("Crush", giant) + s.count("Heavy", giant)) > 0 and giant.status.alive, "the giant is struck and lives")
		s.done()
	end)

	t.test("titan: a roll and something solid save, a guard does not, and a normal blow follows when it is over", function()
		solid(nil, function(_, to) return to.X < 6 end, function()
			local s = stage("Hammer", { { 0, -14, "Player", "Longsword" }, { -5, -14 }, { 9, -12 } })
			local guard, roller, hidden = s.f[2], s.f[3], s.f[4]
			assert(use(s, "Titan"))
			s.run(TITAN.startup + 0.5)
			assert(s.arena:request(guard, { kind = "GuardUp", move = "Left", pitch = 0 }))
			local swing = Weapons.get("Hammer").moves.Swing
			assert(use(s, "Swing"))
			s.run(swing.startup)
			assert(s.arena:request(roller, { kind = "Roll", yaw = 0 }))
			s.run(1)
			expect.truthy(not guard.status.alive, "through the guard"); expect.equal(s.count("Blocked"), 0)
			expect.equal(s.lost[hidden], nil, "behind something solid")
			expect.equal(s.lost[roller], nil, "rolled"); expect.equal(s.count("Evaded", roller), 1)
			s.run(5)
			expect.equal(s.f[1].growth, nil)
			assert(use(s, "Swing"))
			s.run(1.4)
			expect.equal(s.lost[roller], nil, "its own size again")
			s.done()
		end)
	end)

	t.test("titan: the size is told to the clients, also when it ends early", function()
		local g = Ultimates.grow("Hammer", "Titan", 10)
		local grow = TITAN.ultimate
		local full = Ultimates.shrink(g, 12)
		expect.near(full.t, grow.rise + grow.time, 1e-9); expect.near((Ultimates.grown(full, 12)), 1, 1e-9)
		expect.near((Ultimates.grown(full, 12 + grow.sink / 2)), 0.5, 1e-9)
		local half = Ultimates.shrink(g, 10 + grow.rise / 2)
		expect.near((Ultimates.grown(half, 10 + grow.rise / 2)), 0.5, 1e-9, "from the size it has")
		expect.equal(Ultimates.shrink(full, 12.1), full, "once")
	end)
end
