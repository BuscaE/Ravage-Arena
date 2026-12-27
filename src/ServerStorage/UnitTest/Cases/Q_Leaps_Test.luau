--!nocheck
-- Leaps, a Ram and a player's own dash through a barricade over a simulated line: what the session with real clients does in its phase
-- "leaps" (Leaps, Multiplayer). Outside Studio only.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Checks, Game, Leaps = require(UnitTest.MultiplayerChecks), require(UnitTest.Game), require(UnitTest.Leaps)
	local LINES = { fair = { up = 0.03, down = 0.03, jitter = 0.01, loss = 0.01 }, bad = { up = 0.075, down = 0.075, jitter = 0.03, loss = 0.03 } }

	local function played(line, rounds, only)
		local link = table.clone(LINES[line]); link.arena = true
		local P = Game.new(here, link)
		local place, told, failed = P.game.scene.place, {}, {}
		P.client.press("Draw2"); P.run(1)
		local function row(s) return { clock = P.now(), t = s.time, p = s.frame.Position + Vector3.yAxis * s.air, move = s.action and s.action.move } end
		Leaps.run({
			arena = P.arena, place = place, wait = P.run, bound = P.bound,
			request = function(f, intent) return P.arena:request(f, intent) end,
			put = function(frame) P.place(frame.Position - Game.CENTRE, math.atan2(-frame.LookVector.X, -frame.LookVector.Z)) end,
			mend = function()
				P.run(8, function() return P.fighter() ~= nil and P.fighter().status.alive end)
				P.game.binding:mend(); P.game.probe("charge"); P.run(0.3)
			end,
			film = function(seconds, ids, b, toward, dash, begin)
				local film = { server = {}, gone = nil, screens = { { name = "me", own = P.client.world.yourId, bodies = {}, gone = nil, lacked = false, drawn = 0 } } }
				local screen, renders, began, pressed = film.screens[1], P.client.world.renders, P.now(), not dash
				P.yaw = math.atan2(-toward.X, -toward.Z)
				for _, id in ids do film.server[id], screen.bodies[id] = {}, {} end
				begin()
				while P.now() - began < seconds do
					if not pressed and P.now() - began > 0.4 then pressed = true; P.client.press("Ultimate") end
					P.step()
					for _, id in ids do
						for _, f in P.arena.fighters do if f.id == id then table.insert(film.server[id], row(f.character.now)) end end
						local f = P.client.world.fighters[id]
						if f and f.view then table.insert(screen.bodies[id], row(f.state)) end
					end
					film.gone = film.gone or if b.model then nil else P.now()
					screen.gone = screen.gone or if P.shows(b) then nil else P.now()
				end
				screen.drawn = P.client.world.renders - renders
				return film
			end,
			note = function(text) table.insert(told, text) end,
			untested = function(name, why) table.insert(failed, `NOT TESTED {name}: {why}`) end,
			check = function(name, ok, detail) if not ok then table.insert(failed, `{name}: {detail}`) end end,
		}, rounds, only)
		P.stop()
		return told, failed
	end

	for _, line in { "fair", "bad" } do
		for _, name in { "Drop", "Pounce", "Ram", "dash" } do
			t.test(`leaps: {name} through a barricade on a {line} line, on the server and on the screen`, function()
				local told, failed = played(line, 1, { name })
				expect.truthy(#told > 0, "nothing was filmed")
				expect.equal(#failed, 0, table.concat(failed, "\n") .. "\n" .. table.concat(told, "\n"))
				return table.concat(told, "; ")
			end)
		end
	end
end
