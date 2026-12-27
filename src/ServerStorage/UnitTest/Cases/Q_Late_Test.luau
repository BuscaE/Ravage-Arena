--!nocheck
-- What a line that is late, uneven and loses things does to the fight: the real scripts of both sides, 60 and 150 ms there
-- and back (UnitTest/Game). The numbers are what was measured when this was written, with a little room.
return function(t)
	if not t.here then
		return -- only the local runner has a line of its own; in Studio the scenario Multiplayer does this
	end
	local ServerStorage = game:GetService("ServerStorage")
	local Game = require(ServerStorage.UnitTest.Game)
	local Locomotion = require(game:GetService("ReplicatedStorage").VoxelCore.Locomotion)
	local expect = t.expect
	local FLAT = Vector3.new(1, 0, 1)
	local FAIR = { up = 0.03, down = 0.03, jitter = 0.01, loss = 0.01 }
	local BAD = { up = 0.075, down = 0.075, jitter = 0.03, loss = 0.03 }
	local TIP = Vector3.new(0, 0, -4)

	local function flat(v) return (v * FLAT).Magnitude end
	local function opponent(P, z, weapon)
		return P.arena:spawn({ kitName = "Player", weapon = weapon, frame = CFrame.new(Game.CENTRE + Vector3.new(0, 0, z)) * CFrame.Angles(0, math.pi, 0) })
	end

	-- Presses a blow on the way along a path; the largest and the mean distance between the tip the player sees and the one that
	-- cuts, at the same moment of the blow. cutting: only as long as it does cut, without what comes after it.
	local function blade(P, path, cutting)
		P.place(Vector3.new(0, 0, 8))
		local began, pressed = P.now() + 0.6, false
		local seen, cuts = {}, {}
		local f = P.fighter()
		P.each = function()
			local own, c = P.own().state, f.character
			if own.action and own.action.kind == "Attack" then table.insert(seen, { t = own.actionT, frame = own.frame }) end
			if c.attack and c.attack.live and c.now.action and (not cutting or c.attack:phase() == "Active") then table.insert(cuts, { t = c.now.actionT, frame = c:led(1, c.now.frame) }) end
		end
		for _ = 1, 90 do
			local at = P.now() - began
			P.wish, P.yaw = path(at)
			if not pressed and at >= 0 then pressed = true; P.client.press("Attack1") end
			P.step()
		end
		P.each, P.wish = nil, Vector3.zero
		local sum, worst, n = 0, 0, 0
		for _, s in cuts do
			for i = 2, #seen do
				local a, b = seen[i - 1], seen[i]
				if a.t <= s.t and b.t > s.t then
					local off = flat(s.frame * TIP - a.frame:Lerp(b.frame, (s.t - a.t) / (b.t - a.t)) * TIP)
					sum += off; worst = math.max(worst, off); n += 1
				end
			end
		end
		expect.truthy(n >= 5, `the blow was seen {n} times`)
		return sum / n, worst
	end

	t.test("late: the blade that cuts is where the player sees it, walking, stopping and turning", function()
		local told = {}
		for _, line in { FAIR, BAD } do
			local P = Game.new(t.here, line)
			for name, path in {
				runs = function() return Vector3.new(0, 0, -1), 0 end,
				stops = function(at) return if at < 0.15 then Vector3.new(0, 0, -1) else Vector3.zero, 0 end,
				curve = function(at) local a = 2.5 * at; return Vector3.new(-math.sin(a), 0, -math.cos(a)), a end,
			} do
				local mean, worst = blade(P, path)
				table.insert(told, string.format("%s %.2f/%.2f", name, mean, worst))
				expect.truthy(mean < 0.4, `{name}: {mean} studs off on the average`)
				expect.truthy(worst < 0.9, `{name}: {worst} studs off`)
			end
			expect.equal(P.puts, 0, "an honest player is never put back")
			P.stop()
		end
		return table.concat(told, ", ") .. " studs off"
	end)

	t.test("late: whoever throws the camera round while the blade cuts still sees it about where it cuts", function()
		local told = {}
		local limit = Locomotion.CUT_TURN
		for i, line in { FAIR, BAD } do
			for _, rate in { math.huge, limit } do
				Locomotion.CUT_TURN = rate
				local P = Game.new(t.here, line)
				local far = 0
				for _, from in { 0.27, 0.32 } do -- a quarter turn within a tenth of a second
					local _, worst = blade(P, function(at) return Vector3.zero, math.rad(90) * math.clamp((at - from) / 0.1, 0, 1) end, true)
					far = math.max(far, worst)
				end
				Locomotion.CUT_TURN = limit
				local own = P.own().state.frame.LookVector
				expect.near(math.deg(math.atan2(-own.X, -own.Z)), 90, 1, "in the end it looks where the camera does")
				P.stop()
				table.insert(told, string.format("%.1f %s", far, if rate == limit then "with the limit" else "without"))
				if rate == limit then expect.truthy(far < (if i == 1 then 2.4 else 3.2), `{far} studs off`) end
			end
		end
		return table.concat(told, ", ") .. " (studs, good line, then bad)"
	end)

	t.test("late: a dash and a roll out of a run are the same on both sides", function()
		local told = {}
		for _, line in { FAIR, BAD } do
			local P = Game.new(t.here, line)
			P.client.press("Draw2"); P.run(1)
			for _, kind in { "Ultimate", "Roll" } do
				P.place(Vector3.new(0, 0, 10))
				local victim
				if kind == "Ultimate" then
					P.game.probe("charge"); P.run(0.6)
					victim = opponent(P, 4.5)
				end
				local whole = victim and victim.character.structure.grid.count
				local go = P.now()
				-- a curve: the way of the roll hangs on the facing, which the capsule tells late
				local function steer()
					local a = if kind == "Roll" then 3 * (P.now() - go - 0.4) else 0
					P.yaw, P.wish = a, Vector3.new(-math.sin(a), 0, -math.cos(a))
				end
				for _ = 1, 25 do steer(); P.step() end
				local f, seen = P.fighter(), {}
				local gap, fastest, last, ridden = 0, 0, f.character.now.frame.Position, false
				P.each = function()
					local s, own = f.character.now, P.own().state
					if own.action then table.insert(seen, { t = own.actionT, at = own.frame.Position }) end
					if s.action then
						ridden = true
						-- the least of them: while a blow that struck home is held on the screen, its time stands still
						local off = math.huge
						for _, x in seen do if math.abs(x.t - s.actionT) < 0.009 then off = math.min(off, flat(x.at - s.frame.Position)) end end
						gap = if off < math.huge then math.max(gap, off) else gap
					elseif ridden then
						fastest = math.max(fastest, flat(s.frame.Position - last) * 60)
					end
					last = s.frame.Position
				end
				P.client.press(kind)
				for i = 1, 130 do if i < 60 then steer() else P.wish = Vector3.zero end; P.step() end
				P.each = nil
				expect.truthy(ridden, kind)
				table.insert(told, string.format("%s %.2f studs apart, then %.0f studs/s", kind, gap, fastest))
				expect.truthy(gap < 1.6, `{kind}: {gap} studs apart at the same moment`)
				expect.truthy(fastest < 18, `{kind}: {fastest} studs/s afterwards`)
				expect.truthy(flat(f.character.now.frame.Position - P.own().state.frame.Position) < 0.1, "together again")
				if victim then
					expect.truthy(whole - victim.character.structure.grid.count > 200, "the dash cuts")
					P.arena:remove(victim)
				end
			end
			expect.equal(P.puts, 0); P.stop()
		end
		return table.concat(told, "; ")
	end)

	-- An opponent strikes with a heavy blow, and the player answers so many seconds after the blow has begun on the screen.
	local function answer(P, key, after)
		P.place(Vector3.new(0, 0, 6))
		local foe = opponent(P, 2, "Greatsword")
		P.run(0.5)
		local f, kinds = P.fighter(), {}
		local whole = f.character.structure.grid.count
		local impact = P.arena.listener.impact
		P.arena.listener.impact = function(e) kinds[e.kind] = true; impact(e) end
		assert(P.arena:request(foe, { kind = "Attack", move = "Chop", pitch = 0 }))
		local pressed, up = false, nil
		for _ = 1, 100 do
			P.step()
			local shown = P.client.world.fighters[foe.id].state
			if shown.action and shown.action.kind == "Attack" and shown.actionT >= after and not pressed then
				pressed = true
				P.client.press(key); P.step()
				up = P.own().state.action
			end
		end
		P.arena.listener.impact = impact
		if key == "Guard" then P.client.release("Guard") end
		P.arena:remove(foe); P.run(0.5)
		return kinds, whole - f.character.structure.grid.count, up and up.kind
	end

	t.test("late: whoever sees a heavy blow coming has the time to guard it or to roll away", function()
		-- a person takes 0.2 to 0.25 s to answer what they see; the blow is live after 0.5. What is lost on the way comes later:
		-- one of three may fail on the bad line.
		local told = {}
		for _, case in { { FAIR, 0.28, 0 }, { BAD, 0.2, 1 } } do
			local P = Game.new(t.here, case[1])
			for _, key in { "Guard", "Roll" } do
				local failed = 0
				for _ = 1, 3 do
					local kinds, lost, shown = answer(P, key, case[2])
					expect.equal(shown, key, "it is shown with the key")
					if lost > 0 or (key == "Guard" and not (kinds.Blocked or kinds.Parried)) then failed += 1 end
				end
				table.insert(told, `{key} {3 - failed} of 3`)
				expect.truthy(failed <= case[3], `{key} {case[2]} s after the blow is seen: {failed} of 3 failed`)
			end
			expect.equal(P.puts, 0); P.stop()
		end
		return table.concat(told, ", ")
	end)

	t.test("late: after the machine has hung the own body stands on the screen as it does on the server", function()
		-- the server drops what is longer than a step of its own (Config.MaxStep), the client does not
		local P = Game.new(t.here, FAIR)
		local function apart()
			local ch, own, worst = P.fighter().character, P.own(), 0
			local corner, poses = ch:solve(ch.now)
			for _, box in ch.structure.grid:boneBounds() do
				for _, x in { box.x0, box.x1 + 1 } do for _, y in { box.y0, box.y1 + 1 } do for _, z in { box.z0, box.z1 + 1 } do
					local p = Vector3.new(x, y, z) * ch.structure.grid.voxelSize
					worst = math.max(worst, (corner * poses[box.bone] * p - own.corner * own.poses[box.bone] * p).Magnitude)
				end end end
			end
			return worst, math.abs(ch.now.time - own.state.time)
		end
		P.place()
		for _ = 1, 6 do P.step(0.3); P.run(0.1) end
		P.run(6) -- it catches up too slowly to be seen
		local far, clock = 0, 0
		for _ = 1, 30 do
			P.run(0.1)
			local d, c = apart()
			far, clock = math.max(far, d), math.max(clock, c)
		end
		P.stop()
		expect.truthy(clock < 0.15, `the clocks are {clock} s apart`)
		expect.truthy(far < 0.1, `{far} studs apart`)
		return string.format("%.3f studs, clocks %.2f s apart", far, clock)
	end)

	t.test("late: one long hang of the server, and the own clock is back within two seconds without ever standing still", function()
		local P = Game.new(t.here, FAIR)
		P.place(); P.run(1)
		local function off() return P.own().state.time - P.fighter().character.now.time end
		local usual = off()
		-- only the server hangs: nothing from it for 1.4 s, then one long step, while the screen goes on
		P.hang(1.4); P.run(1.4)
		local after, slowest, back = 0, math.huge, 0
		for i = 1, 300 do
			local before = P.own().state.time
			P.step()
			slowest = math.min(slowest, (P.own().state.time - before) * 60)
			local now = math.abs(off() - usual) -- what the server has dropped the client only hears from the next packet
			after, back = math.max(after, now), if now > 0.25 then i / 60 else back
		end
		P.stop()
		expect.truthy(after > 0.6, `it is only {after} s off, so this shows nothing`)
		expect.truthy(back > 0 and back < 2, `back after {back} s`)
		expect.truthy(slowest > 0.2, `at {slowest} of its pace`)
		expect.truthy(math.abs(off() - usual) < 0.05, `{off() - usual} s off in the end`)
		return string.format("%.2f s off, within 0.25 s after %.2f s, at %.2f of its pace at the slowest", after, back, slowest)
	end)

	t.test("late: whoever walks, rolls and strikes while the server hangs is not put back, and sees each of it once", function()
		local told = {}
		for _, gap in { 0.4, 0.9, 1.4 } do
			for _, key in { "Roll", "Attack1" } do
				local P = Game.new(t.here, FAIR)
				P.place(Vector3.new(0, 0, 20)); P.wish = Vector3.new(0, 0, -1); P.run(0.5)
				P.hang(gap); P.client.press(key)
				local begun, was, last, leap = 0, false, P.own().state.frame.Position, 0
				local kind = if key == "Roll" then "Roll" else "Attack"
				for _ = 1, math.round((gap + 1.2) * 60) do
					P.step()
					local s = P.own().state
					local is = s.action ~= nil and s.action.kind == kind
					begun += if is and not was then 1 else 0
					was, leap, last = is, math.max(leap, (s.frame.Position - last).Magnitude), s.frame.Position
				end
				local why = P.bound().guard.why
				P.stop()
				expect.equal(begun, 1, `{key} in a hang of {gap} s`); expect.equal(P.puts, 0, `{key}, {gap} s: {why}`)
				expect.truthy(leap < 0.6, `{key}, {gap} s: {leap} studs in one frame`)
				table.insert(told, string.format("%.2f", leap))
			end
		end
		return `studs in one frame at most: {table.concat(told, " ")}`
	end)

	t.test("late: at the same place the own feet are at the same step as the server's, even after the machine has hung", function()
		local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end
		local told = {}
		for name, line in { fair = FAIR, bad = BAD } do
			local P = Game.new(t.here, line)
			P.place()
			local seen, there = {}, {}
			P.each = function()
				for list, s in { [seen] = P.own().state, [there] = P.fighter().character.now } do
					table.insert(list, { t = P.now(), p = s.frame.Position, a = s.phase, w = s.walk })
				end
			end
			local began, most, last = P.now(), 0, nil
			for i = 1, 60 * 7 do
				local a = 1.2 * (P.now() - began)
				P.wish, P.yaw = Vector3.new(-math.sin(a), 0, -math.cos(a)), a
				if i < 180 and i % 60 == 30 then P.step(0.3) else P.step() end
				-- it hurries, it does not jump: that would be a foot that slides
				local s = P.own().state
				if last and i > 200 and s.walk > 0.5 then
					local went = (s.frame.Position - last.p).Magnitude + 0.6 * math.abs(1.2 / 60)
					most = math.max(most, wrap(s.phase - last.a) / math.max(went, 0.05))
				end
				last = { p = s.frame.Position, a = s.phase }
			end
			P.each, P.wish = nil, Vector3.zero
			local sum, worst, n = 0, 0, 0
			for i, b in there do
				if b.w > 0.8 and i > 60 * 5 then
					local best, near
					for k = i - 40, i do
						local d = ((seen[k].p - b.p) * FLAT).Magnitude
						if not near or d < near then best, near = seen[k], d end
					end
					if near < 0.12 then
						local off = math.abs(wrap(b.a - best.a))
						sum += off; n += 1; worst = math.max(worst, off)
					end
				end
			end
			P.stop()
			expect.truthy(n > 60, `compared {n} times`)
			table.insert(told, string.format("%s %.2f/%.2f rad, at most %.2f rad a stud", name, sum / n, worst, most))
			expect.truthy(sum / n < 0.25 and worst < 0.6, told[#told])
			expect.truthy(most < 1.35 * 2 * math.pi / P.own().kit.STRIDE, told[#told])
		end
		return table.concat(told, "; ")
	end)

	t.test("late: two blows that cross meet as often as on a good line", function()
		for _, line in { FAIR, BAD } do
			local P = Game.new(t.here, line)
			local met = 0
			for _, later in { 0, 0.04, 0.08, 0.12 } do -- the opponent begins so much later, in truth
				P.place(Vector3.new(0, 0, 6.2))
				local foe = opponent(P, 2, "Longsword")
				P.run(0.4)
				local impact = P.arena.listener.impact
				P.arena.listener.impact = function(e) met += if e.kind == "Clash" then 1 else 0; impact(e) end
				P.client.press("Attack1")
				P.run(later)
				assert(P.arena:request(foe, { kind = "Attack", move = "Backslash", pitch = 0 }))
				P.run(1)
				P.arena.listener.impact = impact
				P.arena:remove(foe); P.game.binding:respawn(P.player); P.run(0.5)
			end
			expect.truthy(met >= 2, `{met} of 4 met`); P.stop()
		end
	end)
end
