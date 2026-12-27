-- What a player sees while the server hangs: lune run tools/localtest.luau --script tools/gap.luau
-- The real scripts of both sides on a line of 60 ms. For G seconds the server hears and sends nothing while time goes on, then it has
-- one frame of that length, of which it takes Config.MaxStep and drops the rest.
return function(here)
	local ServerStorage = game:GetService("ServerStorage")
	local Game = require(ServerStorage.UnitTest.Game)
	local MovementGuard = require(ServerStorage.VoxelLab.Net.MovementGuard)
	local PlayerBinding = require(ServerStorage.VoxelLab.Net.PlayerBinding)
	local FAIR = { up = 0.03, down = 0.03, jitter = 0.01, loss = 0 }
	local FLAT = Vector3.new(1, 0, 1)
	local GAPS = { 0, 0.2, 0.4, 0.9 }
	local out = {}
	local function say(...) table.insert(out, string.format(...)) end
	local function flat(v) return (v * FLAT).Magnitude end

	local function hang(P, seconds) if seconds > 0 then P.hang(seconds) end end
	local function foeOf(P, at, weapon)
		return P.arena:spawn({ kitName = "Player", weapon = weapon or "Longsword", frame = CFrame.new(Game.CENTRE + at) * CFrame.Angles(0, math.pi, 0) })
	end

	-- 0. The hang itself: time goes on for the screen, and the server's bodies fall behind by what it drops.
	for _, gap in GAPS do
		local P = Game.new(here, FAIR); P.place(Vector3.new(0, 0, 10))
		local shared, body, screen = workspace:GetServerTimeNow(), P.fighter().character.now.time, P.now()
		hang(P, gap); P.run(gap + 0.5)
		say("hang %.1f: shared time went on by %.2f s, the screen's by %.2f, the server's body by %.2f", gap, workspace:GetServerTimeNow() - shared, P.now() - screen, P.fighter().character.now.time - body)
		P.stop()
	end

	-- 1. Somebody walks by: an opponent of the server's, and another player whose own machine moves them all the time.
	for _, who in { "opponent", "other player" } do
		for _, gap in GAPS do
			local P = Game.new(here, FAIR); P.place(Vector3.new(0, 0, 10))
			local from = Vector3.new(-16, 0, 0)
			local foe = foeOf(P, from)
			local pace, x, began = PlayerBinding.WALK_SPEED, 0, P.now()
			local guard = MovementGuard.new(Game.CENTRE + from, P.now())
			foe.character.drive = function(dt)
				x = if who == "opponent" then x + pace * dt else (P.now() - began) * pace
				local wants = Game.CENTRE + from + Vector3.new(x, 0, 0)
				if who ~= "opponent" then guard:hung(P.now() - guard.at, P.now()); wants = guard:check(wants, P.now(), pace).position end
				return CFrame.new(wants) * CFrame.Angles(0, math.pi, 0), 0
			end
			P.run(0.8)
			local last, still, longest, jump = P.client.world.fighters[foe.id].state.frame.Position, 0, 0, 0
			-- what the packets tell of the time that the server has dropped: its own time against the body's clock
			local function behind() local l = P.client.world.fighters[foe.id].samples; return l[#l].time - l[#l].clock end
			local told = behind()
			hang(P, gap)
			for _ = 1, math.round((gap + 0.5) * 60) do
				P.step()
				local now = P.client.world.fighters[foe.id].state.frame.Position
				local moved = flat(now - last); last = now
				still = if moved < 0.1 * pace / 60 then still + 1 / 60 else 0
				longest, jump = math.max(longest, still), math.max(jump, moved)
			end
			say("walks, %s, gap %.1f: stands still for %.2f s, then %.1f studs in one frame (usual %.2f); the packets say that %.3f s were dropped", who, gap, longest, jump, pace / 60, behind() - told)
			P.stop()
		end
	end

	-- 2. The player walks on; whether the server puts them back.
	for _, gap in { 0.2, 0.4, 0.9, 1.4 } do
		local P = Game.new(here, FAIR); P.place(Vector3.new(0, 0, 25))
		P.wish = Vector3.new(0, 0, -1); P.run(0.5)
		local guard, rejected = P.bound().guard, P.bound().guard.rejected
		local last, least, most = P.own().state.frame.Position, 1e9, 0
		hang(P, gap)
		for _ = 1, math.round((gap + 0.8) * 60) do
			P.step(); local now = P.own().state.frame.Position
			local moved = flat(now - last) * 60; last = now; least, most = math.min(least, moved), math.max(most, moved)
		end
		say("own walk, gap %.1f: between %.1f and %.1f studs/s on the screen, %d samples refused, put back %d times", gap, least, most, guard.rejected - rejected, P.puts)
		P.stop()
	end

	-- 3. An opponent's heavy blow, and the server hangs 0.2 s after it is seen to begin. When the blade is live there and on the screen.
	-- lowers: seconds after the blade is seen to come through at which the guard is lowered again; nil: held to the end
	local function blow(gap, key, before, lowers)
		local P = Game.new(here, FAIR); P.place(Vector3.new(0, 0, 6))
		local foe = foeOf(P, Vector3.new(0, 0, 2), "Greatsword"); P.run(0.5)
		local f = P.fighter(); local whole = f.character.structure.grid.count
		assert(P.arena:request(foe, { kind = "Attack", move = "Chop", pitch = 0 }))
		local hung, pressed, live, seen, startup = false, false, nil, nil, nil
		local kinds = {}; local impact = P.arena.listener.impact
		P.arena.listener.impact = function(e) kinds[e.kind] = true; impact(e) end
		for _ = 1, math.round((gap + 2) * 60) do
			P.step()
			local s = P.client.world.fighters[foe.id].state
			local a = s.action
			if a and a.kind == "Attack" then
				startup = a.startup
				if not hung and s.actionT >= 0.2 then hung = true; hang(P, gap) end
				if not seen and s.actionT >= a.startup then seen = P.now() end
				if lowers and seen and P.now() - seen >= lowers then P.client.release("Guard"); lowers = nil end
				if key and not pressed and s.actionT >= a.startup - before then pressed = true; P.client.press(key) end
			end
			local c = foe.character
			if not live and c.attack and c.attack.live and c.attack:phase() == "Active" then live = P.now() end
		end
		if key == "Guard" then P.client.release("Guard") end
		local lost = whole - f.character.structure.grid.count
		P.stop()
		return (live or 0/0) - (seen or 0/0), lost, kinds, startup
	end
	for _, gap in GAPS do
		local late = blow(gap)
		say("a heavy blow, gap %.1f: the server strikes %.2f s after the screen shows it", gap, late)
	end
	for _, case in { { "Roll", 0.2 }, { "Guard", 0.1 } } do
		for _, gap in GAPS do
			local _, lost, kinds = blow(gap, case[1], case[2])
			local list = {}; for k in kinds do table.insert(list, k) end; table.sort(list)
			say("%s pressed %.2f s before the blade is seen to come, gap %.1f: %d cells lost (%s)", case[1], case[2], gap, lost, table.concat(list, ", "))
		end
	end

	-- Whoever guards in good time and lowers the guard when the blade has gone by.
	for _, gap in GAPS do
		local _, lost, kinds = blow(gap, "Guard", 0.25, 0.35)
		local list = {}; for k in kinds do table.insert(list, k) end; table.sort(list)
		say("Guard raised 0.25 s before the blade is seen and lowered 0.35 s after, gap %.1f: %d cells lost (%s)", gap, lost, table.concat(list, ", "))
	end
	-- The own roll, begun as the gap begins: how far it goes on the screen and whether it is taken back.
	for _, gap in GAPS do
		local P = Game.new(here, FAIR); P.place(Vector3.new(0, 0, 20)); P.wish = Vector3.new(0, 0, -1); P.run(0.3)
		local from, last, most, back = P.own().state.frame.Position, P.own().state.frame.Position, 0, 0
		hang(P, gap); P.client.press("Roll"); P.wish = Vector3.zero
		for _ = 1, math.round((gap + 1.5) * 60) do
			P.step(); local now = P.own().state.frame.Position
			if (now - last).Magnitude > 1.5 then back += 1 end
			most, last = math.max(most, flat(now - from)), now
		end
		say("own roll, gap %.1f: %.1f studs on the screen, %.1f in the end, jumped %d times, put back %d times", gap, most, flat(last - from), back, P.puts)
		P.stop()
	end

	-- 4. The own blow, pressed as the gap begins: how often it is seen to begin, and when the other is struck after it is seen to.
	for _, gap in GAPS do
		local P = Game.new(here, FAIR); P.place(Vector3.new(0, 0, 6))
		local foe = foeOf(P, Vector3.new(0, 0, 2)); P.run(0.5)
		local whole = foe.character.structure.grid.count
		local starts, was, touches, struck, ended = 0, nil, nil, nil, 0
		hang(P, gap); P.client.press("Attack1")
		for _ = 1, math.round((gap + 1.6) * 60) do
			P.step()
			local s = P.own().state; local a = s.action
			if a and a.kind == "Attack" then
				if not was then starts += 1 end
				if not touches and s.actionT >= a.startup then touches = P.now() end
			elseif was then ended += 1 end
			was = a and a.kind == "Attack" or nil
			local copy = P.client.world.fighters[foe.id]
			if not struck and copy and copy.grid.count < whole then struck = P.now() end
		end
		say("own blow, gap %.1f: seen to begin %d times, wound seen %s after the blade came", gap, starts, if struck and touches then string.format("%.2f s", struck - touches) else "never")
		P.stop()
	end
	return table.concat(out, "\n")
end
