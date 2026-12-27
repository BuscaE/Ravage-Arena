--!native
-- A blow asked for while the last one still runs. The server keeps it until it may begin; the screen must show it from then on
-- and from its beginning, on the same clock, and not from where the server is by the time its word has arrived.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Core = ReplicatedStorage.VoxelCore
	local Wire = require(game:GetService("ServerStorage").UnitTest.Wire)
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local CombatState = require(Core.CombatState)
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local expect = t.expect

	local FRAME = 1 / 60

	local function player(weapon, latency)
		local P = Wire.player(latency, {
			place = function() return CFrame.identity end, kit = Kit.get, pinned = true,
			spawn = function(_, frame) return { kitName = "Player", frame = frame, weapon = weapon } end,
		})
		P.run(0.4)
		local box = Weapons.all[weapon].boxes[1]
		function P.own() return P.world.fighters[P.fighter.id] end
		function P.strike(move)
			local seq = P.press({ kind = "Attack", move = table.find(Protocol.MOVES, move), pitch = 0 })
			return P.world:predict(move, 0, P.S.clock, seq)
		end
		-- One frame; how far hand, foot and the end of the blade went in it.
		local last
		function P.frame()
			P.step()
			local f, now, went = P.own(), {}, {}
			for _, name in { "RightArm", "RightLeg" } do
				local limb = f.kit.limbs[name]
				now[name] = (f.corner * f.poses[limb.tail or limb.lower] * CFrame.new(limb.tip * f.kit.unit)).Position
			end
			now.Blade = (P.world:gripOf(f, "RightArm") * box.offset * CFrame.new(0, 0, -box.size.Z / 2)).Position
			for name, at in now do went[name] = if last then (at - last[name]).Magnitude else 0 end
			last = now
			return went
		end
		-- So many seconds; the fastest frame of each. each: called after every frame.
		function P.watch(seconds, each)
			local most = { RightArm = 0, RightLeg = 0, Blade = 0 }
			for _ = 1, math.round(seconds / FRAME) do
				for name, went in P.frame() do most[name] = math.max(most[name], went) end
				if each then each(P.own().state) end
			end
			return most
		end
		return P
	end

	local function length(weapon, move)
		local m = (Weapons.all[weapon].moves[move] or Weapons.all.Kick.moves[move])
		return m.startup + m.active + m.recovery
	end

	for _, line in { { "Longsword", "Slash", "Chop", "Kick" }, { "Katana", "Kesa", "Crosscut", "Kesa" }, { "Hammer", "Swing", "Smash", "Kick" } } do
		local weapon, first = line[1], line[2]
		t.test(`series: {weapon}: the next blow begins on the screen when it begins on the server, from its beginning, and nothing jumps`, function()
			local notes = {}
			for i = 3, 4 do
				local next, limit = line[i], nil :: any
				for _, latency in { 0, 0.06, 0.12 } do
					local what = `{first}, {next}, {latency * 1000} ms`
					local P = player(weapon, latency)
					P.frame(); P.strike(first); P.watch(length(weapon, first) - 0.2)
					expect.equal(P.own().state.action.move, first, what)
					local blow = P.fighter.machine.action.id
					expect.truthy(not P.strike(next), "not yet")
					local from, since, start, was = nil, nil, nil, P.own().state.action
					local went = P.watch(length(weapon, next) + 0.35, function(state)
						local a, m = state.action, P.fighter.machine
						if a and a.kind == "Attack" and P.own().startTime > P.S.clock - 0.2 and a ~= was then from = from or state.actionT end
						if a and a.kind == "Attack" and a.move == next and a.id > blow then start = P.own().startTime end
						if m.action and m.action.id > blow then since = since or m.since end
					end)
					expect.equal(#P.refusals, 0, what)
					expect.truthy(from < 0.02, `{what}: from {from} s of it on`)
					local apart = since - P.S.arena.clock + P.S.clock - start
					-- more than the server gives back, a slow line is behind; no blow of a series is worse off than the first
					expect.truthy(math.abs(apart) <= math.max(0, latency - 0.06) + 0.025, `{what}: the server has it {apart} s later`)
					limit = limit or went -- how fast it is without any latency
					for name, studs in went do
						expect.truthy(studs <= limit[name] + 0.1, `{what}: {name} went {studs} studs in a frame, without latency {limit[name]}`)
					end
					if latency > 0 then table.insert(notes, string.format("%s: blade %.2f of %.2f, server %+.3f s", what, went.Blade, limit.Blade, apart)) end
					P.S.destroy()
				end
			end
			return table.concat(notes, "; ")
		end)
	end

	t.test("series: whoever presses at the last moment has the blow then, and the server gives the way of the request back", function()
		for _, latency in { 0.03, 0.06 } do
			local P = player("Longsword", latency)
			P.frame(); P.strike("Slash"); P.watch(length("Longsword", "Slash") - 0.03)
			expect.truthy(not P.strike("Kick"))
			local pressed = P.S.clock
			P.watch(0.05)
			local a, start = P.own().state.action, P.own().startTime
			expect.equal(a and a.move, "Kick"); expect.truthy(start - pressed < 0.05, `after {start - pressed} s`)
			P.watch(0.15)
			local m = P.fighter.machine
			expect.equal(m.action.move, "Kick")
			expect.near(m.since - P.S.arena.clock + P.S.clock, start, 0.02, "the same clock")
			P.S.destroy()
		end
	end)

	t.test("series: after a blow that iron has stopped the same one has to wait for its whole time, another one does not, on both sides", function()
		local slash = Weapons.all.Longsword.moves.Slash
		for _, next in { "Slash", "Kick" } do
			local P = player("Longsword", 0.06)
			P.frame(); P.strike("Slash")
			local m, pressed, stopped, start, since = P.fighter.machine, false, false, nil, nil
			local first
			P.watch(1.1, function(state)
				first = first or m.action
				if first and not stopped and P.S.arena.clock - m.since >= slash.startup + 0.05 then
					stopped = true
					CombatState.interrupt(m, { kind = "Clash", at = slash.startup + 0.05, duration = 0.3 }, P.S.arena.clock)
				end
				if stopped and not pressed and P.S.arena.clock - m.since > slash.startup + 0.2 then pressed = true; P.strike(next) end
				if first and m.action and m.action.id > first.id then since = m.since end
				if first and state.action and state.action.id > first.id then start = P.own().startTime end
			end)
			expect.equal(#P.refusals, 0, next)
			expect.near(since - P.S.arena.clock + P.S.clock, start, 0.02, `{next}: the same clock`)
			P.S.destroy()
		end
	end)

	t.test("series: a blow out of a guard begins with the key, a riposte too; what the screen could not foresee catches up within the windup", function()
		local notes = {}
		-- unheard: the word of the parry is not there yet, so that the server winds up twice as fast as the screen thought
		for _, case in { "guard", "riposte", "unheard" } do
			local limit = nil :: any
			-- at 0.12 s an unheard riposte has struck on the server before its word is here: nothing makes that smooth
			for _, latency in if case == "unheard" then { 0, 0.06 } else { 0, 0.06, 0.12 } do
				local P = player("Longsword", latency)
				P.world:raise(0, P.S.clock, P.press({ kind = "GuardUp", move = 0, pitch = 0 }))
				P.watch(0.5)
				if case ~= "guard" then CombatState.parried(P.fighter.machine, P.S.arena.clock + latency) end
				if case == "riposte" then
					P.world:receive({ type = "impact", kind = "Parried", stamp = Protocol.stamp(P.S.clock), point = Vector3.zero, direction = Vector3.xAxis, power = 1, by = 2, on = P.fighter.id })
				end
				expect.truthy(P.strike("Slash"), "at once")
				local seen, late = false, nil
				local most = P.watch(0.9, function(state)
					local a = state.action
					if a and a.kind == "Attack" then
						seen = true
						local real = P.S.clock - P.own().startTime
						if real >= a.startup and not late then late = real - state.actionT end
					end
				end)
				local what = `{case}, {latency * 1000} ms`
				expect.truthy(seen, what)
				expect.truthy(late < 0.02, `{what}: {late} s behind when the blade is live`)
				limit = limit or most
				expect.truthy(most.RightArm <= limit.RightArm * (if case == "unheard" then 1.8 else 1.1), `{what}: the hand went {most.RightArm} studs in a frame, without latency {limit.RightArm}`)
				if latency > 0 then table.insert(notes, string.format("%s: hand %.2f of %.2f, blade %.2f of %.2f", what, most.RightArm, limit.RightArm, most.Blade, limit.Blade)) end
				P.S.destroy()
			end
		end
		return table.concat(notes, "; ")
	end)

	t.test("series: the last word counts, a refusal and a stagger end the waiting, and it does not wait for ever", function()
		local function waiting(press)
			local P = player("Longsword", 0.06)
			P.frame(); P.strike("Slash"); P.watch(press or length("Longsword", "Slash") - 0.15)
			expect.truthy(not P.strike("Kick")); expect.equal(P.world.wanted.move, "Kick")
			return P
		end
		local P = waiting()
		expect.truthy(P.world:roll(0, P.S.clock, 90)); expect.truthy(P.world.wanted == nil or P.world.wanted.move == nil, "a roll instead"); P.S.destroy()
		P = waiting()
		P.world:receive({ type = "refused", seq = P.seq, reason = "busy" }); expect.equal(P.world.wanted, nil); expect.equal(P.own().state.action.move, "Slash", "the last blow goes on"); P.S.destroy()
		P = waiting()
		CombatState.interrupt(P.fighter.machine, { kind = "Hit", duration = 0.4, yaw = 0 }, P.S.arena.clock)
		P.watch(0.4)
		expect.truthy(P.own().state.action == nil or P.own().state.action.kind ~= "Attack"); expect.equal(P.world.wanted, nil); P.S.destroy()
		P = waiting(Weapons.all.Longsword.moves.Slash.startup + 0.02)
		local kicked = false
		P.watch(1, function(state) kicked = kicked or (state.action ~= nil and state.action.move == "Kick") end)
		expect.truthy(not kicked, "forgotten on the screen"); expect.equal(P.world.wanted, nil); P.S.destroy()
	end)

	t.test("series: the server gives back what the request took, never more, and nothing to those who need none", function()
		local caps = { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = "Longsword", hand = "RightArm" }
		local slash, chop = Weapons.all.Longsword.moves.Slash, Weapons.all.Longsword.moves.Chop
		local may = slash.startup + slash.active + slash.chainAt
		local function series(asked, advance, update)
			local m = CombatState.new()
			expect.truthy(CombatState.request(m, { kind = "Attack", move = "Slash" }, 0, caps))
			CombatState.update(m, asked - 0.01, caps)
			expect.truthy(CombatState.request(m, { kind = "Attack", move = "Chop", advance = advance }, asked, caps))
			CombatState.update(m, update, caps)
			expect.equal(m.action.move, "Chop")
			return m
		end
		expect.near(series(may - 0.1, 0.05, may + 0.01).since, may, 1e-6, "asked for in time: when it may begin")
		expect.near(series(may + 0.03, 0.05, may + 0.03).since, may, 1e-6, "the key was down before that")
		expect.near(series(may + 0.03, 0.02, may + 0.03).since, may + 0.01, 1e-6, "not before the key")
		expect.near(series(may - 0.1, 0, may + 0.01).since, may + 0.01, 1e-6, "no latency: when the step finds it")
		expect.near(series(may - 0.1, 0.05, may + 0.01).advance, 0.05, 1e-6, "so far behind is the view of whoever strikes")
		expect.near(series(may - 0.1, 0.06, may + 0.14).since, may + 0.14 - chop.chainStartup / 2, 1e-6, "never past half of the windup")
	end)
end
