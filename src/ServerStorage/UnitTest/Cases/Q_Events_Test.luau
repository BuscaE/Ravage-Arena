--!nocheck
-- What an arena does of its own, with the real scripts of both sides (UnitTest/Game): that it is told, comes, can be escaped, and goes.
-- How it looks and sounds is for Studio.
return function(t)
	if not t.here then
		return
	end
	local ServerStorage = game:GetService("ServerStorage")
	local Game = require(ServerStorage.UnitTest.Game)
	local Events = require(ServerStorage.VoxelLab.Modes.Events)
	local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
	local expect = t.expect
	local FLAT = Vector3.new(1, 0, 1)

	-- A way out of a mark for a man who stands at `from`, both seen from the middle of the arena: the nearest place he gets to in a straight line.
	local MAN = { radius = 1.1, heavy = false }
	local function open(grid, from, to)
		local far = ((to - from) * FLAT).Magnitude
		for s = 1, far do -- not Grid.straight: that one goes round what is dangerous, and this one stands in it
			local n = grid:under(from:Lerp(to, s / far) + Vector3.yAxis)
			if not n or not grid:free(n, MAN) then return false end
		end
		return true
	end
	local function out(grid, from, mark)
		local best, least = nil, math.huge
		for _, n in grid:inside(CFrame.new(mark.X, mark.Y - 4, mark.Z), Vector3.new(22, 8, 22)) do
			local to = Vector3.new(grid.x[n], grid.y[n], grid.z[n])
			local far = ((to - from) * FLAT).Magnitude
			if ((to - mark) * FLAT).Magnitude > 5.8 and far < least and grid:free(n, MAN) and open(grid, from, to) then best, least = to, far end
		end
		return best
	end

	-- In the first fight of all, and for certain.
	local function played(layout, run)
		local wave, least, often = Events.WAVE, Events.LEAST, Events.OFTEN
		Events.WAVE, Events.LEAST, Events.OFTEN = 1, 0, 1
		local P = Game.new(t.here, { up = 0.03, down = 0.03, arena = true, waves = true, layout = layout })
		local ok, result = xpcall(run, function(e)
			return if tostring(e):find(": expected ", 1, true) then e else `{tostring(e):gsub("\nstack traceback.*", "")} @@ {debug.traceback(nil, 2):gsub("%s*\n%s*", " < "):sub(1, 900)}`
		end, P, P.game.net)
		P.stop()
		Events.WAVE, Events.LEAST, Events.OFTEN = wave, least, often
		if not ok then error(result, 0) end
		return result
	end

	for _, layout in { "TheCrater", "TheSlagworks", "FallenTower" } do
		t.test(`events: the old engine in {layout}: told four seconds ahead, whoever steps out of the mark stays whole, whoever stands is hit, and nothing is left of it`, function()
			return played(layout, function(P, net)
				local scene, reacts = P.game.scene, 0.45 -- seconds until a player who sees the mark goes
				local center, grid, goal = scene.place.center, scene.place.grid, nil
				local function course() return SessionModel.read(net:GetAttributes()).course end
				expect.truthy(P.run(60, function() return net:GetAttribute("Phase") == "Fight" end), "a fight")
				local began = P.now()
				local stones, hits, own = {}, {}, 0
				local cast, damaged = scene.hazards.cast, P.arena.listener.damaged
				scene.hazards.cast = function(self, spot)
					local trap = cast(self, spot)
					if trap then table.insert(stones, { at = (scene.place.center * spot.at).Position, since = P.now(), spot = spot }) end
					return trap
				end
				P.arena.listener.damaged = function(f, cells, velocity, by, what)
					if what == "HurledStone" then
						if f == P.fighter() then own += 1 else hits[f] = true end
					end
					return damaged(f, cells, velocity, by, what)
				end
				expect.truthy(P.run(10, function() return course().event ~= nil end), "it is told")
				local event, now = course().event, workspace:GetServerTimeNow()
				expect.equal(event.id, "Engine"); expect.near(event.at - now, Events.WARNING, 0.2); expect.near(event.ends - event.at, 25, 0.1)
				expect.truthy(P.now() - began < Events.LATER + 0.3); expect.equal(#stones, 0)
				P.run(3); P.game.probe("calm") -- they are in by now, and from here on only the stones do anything
				local most, atMe, late = 0, 0, 0
				while course() and course().event and P.now() - began < 60 do
					local last, me = stones[#stones], P.fighter()
					P.wish = Vector3.zero
					local flying = 0
					for _, stone in stones do if P.now() - stone.since < 2.4 then flying += 1 end end
					most = math.max(most, flying)
					if last and me and P.now() - last.since < 2.6 then
						local off = (me.character.now.frame.Position - last.at) * FLAT
						if P.now() - last.since <= 1 / 60 + 1e-6 and off.Magnitude < 7 then atMe += 1 end
						if P.now() - last.since > reacts and off.Magnitude < 5.5 then
							local at = center:PointToObjectSpace(me.character.now.frame.Position) * FLAT
							goal = goal or out(grid, at, last.spot.at.Position)
							expect.truthy(goal, `no way out for somebody at {at}, the mark at {last.spot.at.Position}`)
							P.wish = center:VectorToWorldSpace(((goal - at) * FLAT).Unit)
							late = math.max(late, P.now() - last.since)
						end
					else
						goal = nil
					end
					P.step()
				end
				P.wish = Vector3.zero
				expect.equal(net:GetAttribute("Phase"), "Fight", "the fight goes on")
				local n = 0; for _ in hits do n += 1 end
				expect.truthy(#stones >= 6, `{#stones} stones`); expect.truthy(most <= 1, `{most} marks at once`)
				expect.truthy(atMe >= 3, `{atMe} of them at the player`); expect.equal(own, 0, "whoever goes out of the mark stays whole")
				expect.truthy(n >= 1, "monsters are hit as well")
				P.run(7)
				for _, trap in scene.hazards.traps do expect.truthy(trap.kind.name ~= "HurledStone", "nothing is left of it") end
				return `{#stones} stones, {atMe} at the player, who needs until {string.format("%.1f", late)} s to be out; {n} opponents hit`
			end)
		end)
	end
end
