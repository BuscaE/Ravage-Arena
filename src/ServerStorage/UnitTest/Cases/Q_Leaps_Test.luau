--!nocheck
-- Leaps, a Ram and a player's own dash through a barricade over a simulated line: what the session with real clients does in its phase
-- "leaps" (Leaps, Multiplayer). Outside Studio only.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Checks, Game, Leaps, StepClock = require(UnitTest.MultiplayerChecks), require(UnitTest.Game), require(UnitTest.Leaps), require(UnitTest.StepClock)
	local LINES = { fair = { up = 0.03, down = 0.03, jitter = 0.01, loss = 0.01 }, bad = { up = 0.075, down = 0.075, jitter = 0.03, loss = 0.03 } }

	local function played(line, rounds, only, hang) -- hang: seconds that one frame in the middle of each film takes
		local link = table.clone(LINES[line]); link.arena = true
		local P = Game.new(here, link)
		local place, told, failed = P.game.scene.place, {}, {}
		local function row(s) return { clock = P.now(), t = s.time, p = s.frame.Position + Vector3.yAxis * s.air, move = s.action and s.action.move } end
		Leaps.run({
			arena = P.arena, place = place, wait = P.run, bound = P.bound,
			request = function(f, intent) return P.arena:request(f, intent) end,
			put = function(frame) P.place(frame.Position - Game.CENTRE, math.atan2(-frame.LookVector.X, -frame.LookVector.Z)) end,
			mend = function()
				P.run(8, function() return P.fighter() ~= nil and P.fighter().status.alive end)
				P.game.binding:mend()
				P.run(2, function() return P.fighter() ~= nil end) -- the screen has yet to hear whose the new body is
				if P.fighter().character.now.weapon ~= "Katana" then P.client.press("Draw2"); P.run(1) end
				P.game.probe("charge"); P.run(0.3)
			end,
			film = function(seconds, ids, b, toward, dash, begin)
				local film = { server = {}, gone = nil, screens = { { name = "me", own = P.client.world.yourId, bodies = {}, gone = nil, lacked = false, drawn = 0 } } }
				local screen, renders, began, pressed = film.screens[1], P.client.world.renders, P.now(), not dash
				P.yaw = math.atan2(-toward.X, -toward.Z)
				local clock = StepClock.start(P.arena, here.clock)
				for _, id in ids do film.server[id], screen.bodies[id] = {}, {} end
				begin()
				local hung = hang == nil
				while P.now() - began < seconds do
					if not pressed and P.now() - began > 0.4 then pressed = true; P.client.press("Ultimate") end
					local now = not hung and P.now() - began > 1.6
					hung = hung or now
					P.step(if now then hang else nil)
					local frame = clock.cut()
					film.slow = if not film.slow or frame.length > film.slow.length then frame else film.slow
					film.heavy = if not film.heavy or frame.scripts > film.heavy.scripts then frame else film.heavy
					for _, id in ids do
						for _, f in P.arena.fighters do if f.id == id then table.insert(film.server[id], row(f.character.now)) end end
						local f = P.client.world.fighters[id]
						if f and f.view then table.insert(screen.bodies[id], row(f.state)) end
					end
					film.gone = film.gone or if b.model then nil else P.now()
					screen.gone = screen.gone or if P.shows(b) then nil else P.now()
				end
				clock.stop()
				screen.drawn = P.client.world.renders - renders
				return film
			end,
			untested = function(name, why) table.insert(failed, `NOT TESTED {name}: {why}`) end,
			check = function(name, ok, detail) table.insert(if ok then told else failed, `{name}: {detail}`) end,
		}, rounds, only)
		P.stop()
		return told, failed
	end

	for line in LINES do
		t.test(`leaps: Drop, Pounce, Ram and a dash go through a barricade on a {line} line, and the screen shows what the server does`, function()
			local told, failed = played(line, 1)
			expect.equal(#failed, 0, table.concat(failed, "\n") .. "\n\n" .. table.concat(told, "\n"))
			expect.truthy(#told > 35, `only {#told} judged`)
			return "\n  " .. table.concat(told, "\n  ")
		end)
	end

	t.test("leaps: a server that hangs for a second in the middle of a Drop is told, and whoever was struck still comes to rest at one place", function()
		local told, failed = played("bad", 1, { "Drop" }, 1.25)
		expect.equal(#failed, 0, table.concat(failed, "\n") .. "\n\n" .. table.concat(told, "\n"))
		expect.truthy(table.concat(told, "\n"):find("it hung: 1.1", 1, true), "it does not say so")
		return "\n  " .. table.concat(told, "\n  ")
	end)

	t.test("leaps: what is judged can fail: another path, another end, a barricade nobody has gone through", function()
		local server, screen, off = {}, {}, {}
		for i = 0, 60 do
			local at = Vector3.new(0, 0, -i / 4)
			table.insert(server, { clock = 100 + i / 60, t = i / 60, p = at, move = if i > 30 then "Thrown" else nil })
			table.insert(screen, { clock = 100.1 + i / 60, t = i / 60, p = at })
			table.insert(off, { clock = 100.1 + i / 60, t = i / 60, p = if i < 40 then at else Vector3.new(2, 0, -10) })
		end
		local most, late = Checks.apart(server, screen)
		expect.near(most, 0, 1e-3); expect.near(late, 0.1, 1e-3); expect.near(Checks.rest(server, screen), 0, 1e-3)
		expect.truthy(Checks.apart(server, off) > 2); expect.truthy(Checks.rest(server, off) > 5)
		expect.equal((Checks.apart(server, {})), math.huge); expect.equal(Checks.rest(server, {}), math.huge)
		expect.near(Checks.did(server, { "Knockdown", "Thrown" }), 100 + 31 / 60, 1e-3); expect.equal(Checks.did(screen, { "Thrown" }), nil)
		-- the body's own time at a moment, what a hang has dropped of it, and whether it has come to rest
		expect.near(Checks.timeAt(server, 100.51), 0.51, 1e-3); expect.equal(Checks.timeAt(server, 99), nil); expect.near(Checks.timeAt(server, 200), 1, 1e-3)
		local lost, longest = Checks.lost(server)
		expect.near(lost, 0, 1e-3); expect.near(longest, 1 / 60, 1e-3)
		local hung = { server[1], server[2], { clock = 101.2, t = server[2].t + 0.1, p = server[3].p } }
		lost, longest = Checks.lost(hung)
		expect.near(lost, 101.2 - 100 - 1 / 60 - 0.1, 1e-3); expect.near(longest, 1.2 - 1 / 60, 1e-3); expect.equal((Checks.lost(hung, 102)), 0)
		expect.near(Checks.moving(server, 0.301), 4.5, 1e-3); expect.equal(Checks.moving(off, 0.3), 0)
		expect.truthy(Checks.storeless("DataStoreService: StudioAccessToApisNotAllowed: Studio access to APIs is not allowed.")); expect.equal(Checks.storeless("attempt to index nil"), false)
	end)
end
