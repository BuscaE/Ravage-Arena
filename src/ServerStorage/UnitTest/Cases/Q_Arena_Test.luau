--!nocheck
-- The game in its arena, with the real scripts of both sides (UnitTest/Game): the gates, who comes through them, the way they
-- take, and where players stand. What it looks like, and what the engine's own physics does with walls and capsules, is for
-- Studio.
return function(t)
	if not t.here then
		return
	end
	local ServerStorage = game:GetService("ServerStorage")
	local Game = require(ServerStorage.UnitTest.Game)
	local Encounters = require(ServerStorage.VoxelLab.Encounters.Encounters)
	local expect = t.expect
	local FLAT = Vector3.new(1, 0, 1)
	local C = Game.CENTRE

	local function played(run, layout)
		local P = Game.new(t.here, { up = 0.03, down = 0.03, arena = true, waves = true, layout = layout })
		local ok, result = xpcall(run, function(e) -- the place is lost with the next error()
			return if tostring(e):find(": expected ", 1, true) then e else `{tostring(e):gsub("\nstack traceback.*", "")} @@ {debug.traceback(nil, 2):gsub("%s*\n%s*", " < "):sub(1, 900)}`
		end, P, P.game.place, P.game.net)
		P.stop()
		if not ok then error(result, 0) end
		return result
	end
	local function others(P)
		local out = {}
		for _, f in P.arena.fighters do if f ~= P.fighter() and f.status.alive then table.insert(out, f) end end
		return out
	end
	-- After a change of arena: the body is one the server fights with, somebody goes for it, and blows count, both ways.
	local function inIt(P, net)
		local own = P.fighter()
		expect.truthy(own and table.find(P.arena.fighters, own), "the server knows this body"); expect.equal(own.character.structure.grid.count, P.bound().voxels, "a whole one")
		expect.truthy(P.run(25, function() return net:GetAttribute("Phase") == "Fight" end), "a fight there too"); P.run(1)
		expect.equal(P.fighter(), own); expect.truthy(table.find(P.arena.fighters, own), "and later too"); expect.equal(P.game.binding:standing(P.player), true)
		-- the player stands in front of whoever comes, and strikes
		local foe, whole = nil, own.character.structure.grid.count
		expect.truthy(P.run(40, function()
			foe = nil
			for _, f in others(P) do if ((f.character.now.frame.Position - own.character.now.frame.Position) * FLAT).Magnitude < 7 then foe = f end end
			return foe ~= nil or own.character.structure.grid.count < whole
		end), "somebody goes for it")
		expect.truthy(P.run(40, function() return own.character.structure.grid.count < whole end), "and a blow counts")
	end
	local function out(f) return ((f.character.now.frame.Position - C) * FLAT).Magnitude end

	t.test("arena: who comes stands behind the bars first, the gate is pointed to, rises with the fight and shuts behind them", function()
		return played(function(P, place, net)
			local own = P.fighter()
			local stands = false
			for _, start in place.starts do stands = stands or ((start.Position - own.character.now.frame.Position) * FLAT).Magnitude < 0.5 end
			expect.truthy(stands, "the player begins at one of the places for it")
			expect.truthy(P.run(8, function() return net:GetAttribute("Gate1") ~= nil end), "a gate is called")
			local ends = net:GetAttribute("Until") - workspace:GetServerTimeNow()
			expect.truthy(ends > 1 and ends <= Encounters.CALL + 0.1, `{ends} s before the fight`)
			local at = net:GetAttribute("Gate1")
			local look = own.character.now.frame.LookVector
			expect.truthy(((at - own.character.now.frame.Position) * FLAT).Unit:Dot(look) > 0.7, "the one in view")
			expect.equal(net:GetAttribute("Gate2"), nil, "one gate in the first act")
			P.run(0.5)
			local foe = others(P)[1]
			expect.truthy(foe and out(foe) > 55, "somebody waits behind it"); expect.equal(#others(P), 1)
			local gui = P.client.gui:FindFirstChild("CombatHud")
			expect.equal(gui.Gate1.Visible, true, "the player is told"); expect.equal(gui.Gate2.Visible, false)
			local gate
			for i, g in place.gates do if (g.frame.Position - at).Magnitude < 0.1 then gate = i end end
			while net:GetAttribute("Phase") == "Breath" do
				expect.truthy(place:shut(gate) and out(foe) > 55, "and waits")
				P.step()
			end
			expect.truthy(P.run(0.2, function() return not place:shut(gate) end), "with the fight the bars rise")
			local rose, came = P.now(), nil
			expect.truthy(P.run(9, function()
				if not came and out(foe) < 50 then came = P.now() end
				expect.truthy(not place.gates[gate].bar.CanCollide or out(foe) > 52 or out(foe) < 47, "nobody walks through bars")
				return place:shut(gate)
			end), "and they fall again")
			expect.truthy(came and out(foe) < 47, "behind the opponent"); expect.equal(gui.Gate1.Visible, false)
			expect.truthy(P.run(12, function() return ((foe.character.now.frame.Position - P.fighter().character.now.frame.Position) * FLAT).Magnitude < 12 end), "who knows where to go") -- a cautious one circles at 11
			-- fallen: a result, and the next run begins in an arena that stands somewhere else, whole; the first one is gone
			local b = place.barricades[1]
			local fallen = P.fighter()
			P.game.probe("cut", fallen.id, "Neck")
			expect.truthy(P.run(6, function() return net:GetAttribute("Phase") == "Lost" end), "lost")
			place:struck({ kind = "Wall", point = (b.at * CFrame.new(0, 2, -0.7)).Position, direction = -b.at.LookVector, power = 1 }); expect.equal(b.model, nil)
			expect.truthy(P.run(20, function() return P.fighter() ~= nil and P.fighter() ~= fallen and P.fighter().status.alive end), "back again")
			P.run(0.5)
			local new = P.game.scene.place
			expect.truthy(new ~= place and (new.center.Position - place.center.Position).Magnitude > 200, "another arena"); expect.equal(#place.solids, 0, "the old one is gone")
			for _, one in new.barricades do expect.truthy(one.model, "every barricade stands") end
			local p, near = P.fighter().character.now.frame.Position, math.huge
			for _, start in new.starts do near = math.min(near, ((start.Position - p) * FLAT).Magnitude) end
			expect.truthy(near < 0.5, `{near} studs from the nearest place`)
			for _, s in new.solids do expect.truthy(((s.position - p) * FLAT).Magnitude > s.radius + 0.5, "clear of everything") end
			expect.truthy(P.run(10, function() return net:GetAttribute("Gate1") ~= nil end), "a gate is called there too")
			expect.truthy((net:GetAttribute("Gate1") - new.center.Position).Magnitude < 60, "of this arena")
			inIt(P, net)
			return string.format("out %.1f s after the bars began to rise", came - rose)
		end)
	end)

	t.test("before a duel: whoever holds the keys down stays, turns and is never put back; with Fight the same keys walk", function()
		local P = Game.new(t.here, { up = 0.06, down = 0.06, auto = "Duel" })
		local ok, why = pcall(function()
			local G = P.game
			local other = { Name = "other", DisplayName = "other", UserId = 99, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
			local Protocol = require(game:GetService("ReplicatedStorage").VoxelNet.Protocol)
			G.join(other); G.fire("Hello", other, Protocol.encodeHello())
			local net = G.net
			expect.truthy(P.run(12, function() return net:GetAttribute("Phase") == "Ready" and P.fighter() ~= nil and P.fighter() == P.bound().fighter end), "before the first round"); P.run(0.5)
			local own, guard = P.fighter(), P.bound().guard
			local from, rejected = own.character.now.frame.Position, guard.rejected
			P.wish = Vector3.new(1, 0, 0)
			local turned = P.yaw + 1; P.yaw = turned
			expect.equal(P.run(4.5, function() return net:GetAttribute("Phase") == "Fight" end), false, "the other sees nothing yet: no fight")
			G.fire("Hello", other, Protocol.encodeSeen(G.binding:fighterOf(other).id))
			local seen = P.now(); expect.truthy(P.run(5, function() return net:GetAttribute("Phase") == "Fight" end), "the fight")
			expect.truthy(P.now() - seen < 3.2, `{P.now() - seen} s after the other has begun to see`)
			expect.equal(P.fighter(), own); expect.truthy(((own.character.now.frame.Position - from) * FLAT).Magnitude < 0.2, "stays")
			expect.truthy(math.abs(select(2, own.character.now.frame:ToOrientation()) - select(2, CFrame.Angles(0, turned, 0):ToOrientation())) < 0.1, "but turns")
			P.run(1); local walked = ((own.character.now.frame.Position - from) * FLAT).Magnitude
			expect.truthy(walked > 5, `{walked} studs`); expect.equal(guard.rejected, rejected, "never put back")
			return string.format("%.1f studs in the first second", walked)
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)

	t.test("arena: nobody is out of reach on a platform: opponents of a run find the ramp", function()
		return played(function(P, place, net)
			expect.truthy(P.run(12, function() return net:GetAttribute("Phase") == "Fight" end)); local began = P.now()
			P.place(place.center:PointToWorldSpace(Vector3.new(27, 5, -6)) - C, 0); P.run(0.5)
			local own = P.fighter(); local high = own.character.now.frame.Position.Y; expect.truthy(high - place.center.Y > 3, "the player is up there")
			local whole = own.character.structure.grid.count
			expect.truthy(P.run(30, function()
				for _, f in others(P) do
					local away = f.character.now.frame.Position - own.character.now.frame.Position
					if math.abs(away.Y) < 1.5 and (away * FLAT).Magnitude < 12 then return true end
				end
				return own.character.structure.grid.count < whole
			end), "somebody comes up")
			return string.format("%.1f s after the fight began", P.now() - began)
		end, "FallenArena")
	end)

	t.test("arena: the first one walks in, the others run, and nobody gets stuck on the way to a player who goes behind pillars and barricades", function()
		return played(function(P, place, net)
			-- behind a pillar, behind a barricade, beside a gate, in the middle
			local spots = { Vector3.new(27, 0, 22), Vector3.new(-13, 0, 15), Vector3.new(15, 0, -40), Vector3.new(0, 0, 0), Vector3.new(-27, 0, -22) }
			local watched, told, at = {}, {}, 1
			local fights, began = 0, nil
			for i = 1, 60 * 150 do
				P.step()
				local own, phase = P.fighter(), net:GetAttribute("Phase")
				if i % 480 == 0 then at = at % #spots + 1 end
				if not own then continue end
				local capsule = P.client.character and P.client.character:FindFirstChild("HumanoidRootPart")
				if capsule then
					local to = (C + spots[at] - capsule.CFrame.Position) * FLAT
					P.wish = if to.Magnitude > 1 then to.Unit * 0.6 else Vector3.zero
				end
				if own.character.structure.grid.count < 1100 then P.game.binding:mend() end
				if phase ~= "Fight" then
					if phase == "Won" and next(watched) then
						fights += 1
						for _, w in watched do table.insert(told, string.format("%s stood %.1f s, near after %.1f s at %.0f studs/s", w.kind, w.still, w.close or -1, w.fastest)); expect.truthy(w.near > 0, `{w.kind} never reached the player`) end
						table.clear(watched)
						if fights == 2 then break end
					end
					continue
				end
				for _, f in others(P) do
					local p = f.character.now.frame.Position
					local away = ((p - own.character.now.frame.Position) * FLAT).Magnitude
					local w = watched[f] or { kind = f.character.kit.name, from = p, since = P.now(), came = P.now(), near = 0, still = 0, free = P.now(), last = p, fastest = 0 }
					watched[f] = w
					if away < 6 then w.near += 1 / 60 end
					w.fastest, w.last = math.max(w.fastest, ((p - w.last) * FLAT).Magnitude * 60), p
					if away < 26 and not w.close then
						w.close = P.now() - w.came -- the second may enter when the first has fallen
						if fights == 0 then expect.truthy(w.fastest < 12.5, `the first one comes at {w.fastest} studs/s`) else
							expect.truthy(w.fastest > 14, `{w.kind} runs at {w.fastest} studs/s`)
							expect.truthy(w.close < 6.5, `{w.kind} is near after {w.close} s`)
						end
					end
					-- still: neither at the player nor on its way, and not behind the bars. Somebody who wants to go and cannot is
					-- stuck; somebody who waits and watches is not, but does not do it for long.
					local mind
					for _, o in P.game.director.opponents do mind = if o.fighter == f then o.brain else mind end
					local moved = ((p - w.from) * FLAT).Magnitude > 1 or away < 9 or out(f) > 46
					if moved then w.from, w.since = p, P.now() end
					if moved or not mind or mind.move.Magnitude < 0.3 or f.character.now.action then w.free = P.now() end
					w.still = math.max(w.still, P.now() - w.since)
					local where = `at {p - C}, the player {away} studs away: {mind and mind.state}, wants {mind and mind.move}`
					expect.truthy(P.now() - w.free < 0.8, `{w.kind} cannot get away {where}`)
					expect.truthy(w.still < 2.5, `{w.kind} stands for {w.still} s {where}`)
					if w.near > 2.5 then P.game.probe("cut", f.id, "Neck") end
				end
			end
			expect.equal(fights, 2, "two fights in two and a half minutes")
			return table.concat(told, "; ")
		end)
	end)

	t.test("arena: a run through five waves into another arena, with its dangers: awake in a fight only, and everybody goes along", function()
		return played(function(P, _, net)
			local scene, told, waves = P.game.scene, {}, 0
			local function phase() return net:GetAttribute("Phase") end
			local function asleep() for _, trap in scene.hazards.traps do if not trap.asleep then return false end end return true end
			local first = scene.place
			local function win()
				expect.truthy(P.run(40, function() return phase() == "Fight" end), `wave {waves + 1}`)
				expect.equal(net:GetAttribute("Wave"), waves + 1); P.game.binding:mend(); P.run(0.2)
				expect.truthy(#scene.hazards.traps == 0 or not asleep(), "awake")
				local ends = P.now() + 60
				while phase() == "Fight" and P.now() < ends do
					for _, f in others(P) do P.game.probe("cut", f.id, "Neck") end
					P.run(0.5)
				end
				expect.equal(phase(), "Won"); P.run(0.1); expect.equal(asleep(), true, "asleep"); waves += 1
			end
			for _ = 1, 5 do win() end
			expect.equal(scene.place, first, "still the same")
			table.insert(told, `{first.configuration.layout} with {#scene.hazards.traps} traps`)
			expect.truthy(P.run(12, function() return phase() == "Move" end), "the arena changes")
			local before, since = P.fighter(), P.now()
			expect.truthy(P.run(40, function() return phase() == "Breath" end), "and it goes on")
			expect.truthy(P.now() - since < Encounters.MOVE + 0.5, `after {P.now() - since} s`)
			local new = scene.place
			expect.truthy(new ~= first and new.configuration.layout ~= first.configuration.layout, "another one"); expect.equal(net:GetAttribute("Wave"), 6); expect.equal(net:GetAttribute("Layout"), new.configuration.title)
			P.run(1); expect.truthy(P.fighter() and P.fighter() ~= before, "a body in the new one")
			expect.truthy((P.fighter().character.now.frame.Position - new.center.Position).Magnitude < 60, "in the new one"); expect.truthy(P.own().view, "on the screen too")
			expect.equal(#first.solids, 0, "the old one is gone")
			P.game.fire("Session", P.player, { kind = "ready", yes = true }); P.run(0.2)
			expect.truthy(net:GetAttribute("Until") - workspace:GetServerTimeNow() < 3.1, "nobody waits for somebody who is alone and ready")
			inIt(P, net)
			win(); table.insert(told, `then {new.configuration.layout} with {#scene.hazards.traps} traps`)
			return table.concat(told, ", ")
		end, false)
	end)
end
