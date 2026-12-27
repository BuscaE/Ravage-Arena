--!nocheck
-- Rolls and dashes of players whose capsule reaches the server late and drawn out, as it does in the engine. The server's
-- own path decides; both must come together again without a jump. Outside Studio only: the walls are boxes a test puts up.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)
	local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
	local Wire = require(game:GetService("ServerStorage").UnitTest.Wire)
	local FLASH = Weapons.all.Katana.moves.FlashDash
	local FLOOR = { CFrame = CFrame.new(0, -0.5, 0), Size = Vector3.new(200, 1, 200) }
	local FLAT = Vector3.new(1, 0, 1)

	-- drawn: studs/s the capsule makes good at the most; a dash of 9 studs then takes a second.
	local function player(latency, behind, others, options)
		table.insert(here.walls, FLOOR)
		local o = { fighters = 1 + #others, weapon = "Katana", behind = behind, drawn = 9, place = function(i)
			return if i == 1 then CFrame.new() else CFrame.new(others[i - 1]) * CFrame.Angles(0, math.pi, 0)
		end }
		for k, v in options or {} do o[k] = v end
		local P = Wire.player(latency, o)
		P.fighter.vitals.meters.Katana = 1
		P.body = function() return P.fighter.character.now.frame.Position end
		return P
	end
	local function dash(P)
		local seq = P.press({ kind = "Attack", move = table.find(Protocol.MOVES, "FlashDash"), pitch = 0 })
		expect.truthy(P.world:predict("FlashDash", 0, P.S.clock, seq))
	end
	-- Runs on; returns the fastest the server's body went outside a ride, and where it was at the end of the window.
	local function watch(P, seconds)
		local fastest, last, atEnd = 0, P.body(), nil
		for _ = 1, math.round(seconds * 60) do
			P.step()
			local now = P.fighter.character.now
			local at = P.body()
			if select(3, Locomotion.carried(now.action, now.actionT)) then
				atEnd = nil
			else
				if atEnd then fastest = math.max(fastest, ((at - last) * FLAT).Magnitude * 60) end
				atEnd = atEnd or at
			end
			last = at
		end
		return fastest, atEnd
	end
	local function voxels(f) return f.character.structure.grid.count end

	t.test("ride: a flash dash cuts whoever stands in its way, however late the capsule comes", function()
		local notes = {}
		for _, case in { { 0.03, 0.03 }, { 0.05, 0.05 }, { 0.08, 0.07 } } do
			local label = string.format("%.0f ms late", (case[1] + case[2]) * 1000)
			for _, old in { true, false } do
				table.clear(here.walls)
				local P = player(case[1], case[2], { Vector3.new(0, 0, -5) }, { old = old })
				local victim = P.S.fighters[2]
				local whole = voxels(victim)
				P.run(0.3); dash(P)
				local fastest = watch(P, 2.5)
				local cut = whole - voxels(victim)
				if old then
					expect.equal(cut, 0, `{label}: the capsule alone misses, or this test shows nothing`)
				else
					expect.truthy(cut > 20, `{label}: {cut} voxels`)
					expect.truthy(fastest <= 8.5, `{label}: no jump, at most {fastest} studs/s`)
					expect.near((P.body() - P.position).Magnitude, 0, 0.05, `{label}: they are together again`)
					expect.near(P.body().Z, -FLASH.ultimate.distance, 0.25, label)
					expect.equal(P.guard.rejected, 0, `{label}: {P.guard.why}`)
					table.insert(notes, string.format("%s: %d voxels, then at most %.1f studs/s", label, cut, fastest))
				end
				P.S.destroy()
			end
		end
		table.clear(here.walls)
		return table.concat(notes, "; ")
	end)

	t.test("ride: in the window the body is on the path, for its blade and for the blades of others", function()
		table.clear(here.walls)
		local P = player(0.08, 0.07, {})
		P.run(0.3); dash(P)
		local seen, evading = 0, 0
		for _ = 1, 60 do
			P.step()
			local c = P.fighter.character
			if not c.now.action then
				if seen > 0 then break end
				continue
			end
			local u = (c.now.actionT - c.now.action.startup) / FLASH.active
			if u > 0 and u < 1 then
				seen += 1
				expect.near(P.body().Z, -FLASH.ultimate.distance * u, 0.02)
				expect.near(c.structure.place(1).Z, P.body().Z, 1e-6, "where others hit it")
				expect.near(c.attack.gripAt(1).Position.Z, P.body().Z, 1e-6, "where its blade is")
				evading += if c.structure.evades(1) then 1 else 0
			end
		end
		expect.truthy(seen >= 9, `{seen} steps`); expect.equal(evading, seen)
		P.S.destroy(); table.clear(here.walls)
	end)

	t.test("ride: the server holds a dash at a wall, and walking on out of a ride goes on", function()
		table.clear(here.walls)
		table.insert(here.walls, { CFrame = CFrame.new(0, 4, -4.5), Size = Vector3.new(20, 8, 1) })
		local P = player(0.05, 0.05, {}, { })
		-- the client's capsule is stopped by the same wall
		P.run(0.3); dash(P)
		local travel = Locomotion.new(0)
		P.travel = function(dt, action, at)
			local moved = Locomotion.step(travel, Locomotion.params("Humanoid"), { wish = Vector3.zero, face = 0, mode = "Normal", action = action, actionT = at + dt }, dt)
			return if P.position.Z + moved.Z < -2.9 then Vector3.zero else moved
		end
		watch(P, 2)
		expect.truthy(P.body().Z > -2.95 and P.body().Z < -2, `held at {P.body()}`)
		P.S.destroy(); table.clear(here.walls)
		local notes = {}
		for _, what in { "Roll", "FlashDash" } do
			P = player(0.06, 0.06, {})
			P.run(0.3)
			if what == "Roll" then P.roll(math.pi) else dash(P) end
			P.run(0.2)
			P.wish = Vector3.new(0.6, 0, -0.8)
			local fastest = watch(P, 1.6)
			P.wish = Vector3.zero
			P.run(1.5)
			expect.truthy(fastest < 24, `{what}: {fastest} studs/s`)
			expect.near((P.body() - P.position).Magnitude, 0, 0.05, `{what}: together`)
			table.insert(notes, string.format("%s, walking on: at most %.1f studs/s", what, fastest))
			P.S.destroy(); table.clear(here.walls)
		end
		return table.concat(notes, "; ")
	end)

	t.test("ride: a roll is out of the way when the server says so, not when its capsule arrives", function()
		local notes = {}
		for _, old in { true, false } do
			table.clear(here.walls)
			local P = player(0.05, 0.08, {}, { old = old })
			P.run(0.3); P.roll(0)
			local went
			for _ = 1, 90 do
				P.step()
				local now = P.fighter.character.now
				if now.action and now.action.kind == "Roll" and now.actionT >= Locomotion.ROLL.evadeTo and not went then went = P.body().Magnitude end
			end
			table.insert(notes, string.format("%s %.1f", if old then "by the capsule" else "by the server", went))
			if not old then
				expect.near(went, Locomotion.roll(Locomotion.ROLL.evadeTo), 0.45)
				expect.near((P.body() - P.position).Magnitude, 0, 0.05); expect.equal(P.guard.rejected, 0, P.guard.why)
			end
			P.S.destroy()
		end
		table.clear(here.walls)
		return "studs covered when the evasion window ends: " .. table.concat(notes, ", ")
	end)

	t.test("ride: a dash goes where the player looks, though the server hears of a turn late", function()
		table.clear(here.walls)
		local P = player(0.08, 0.07, {})
		local legs = Locomotion.new(0)
		local face = 0
		P.travel = function(dt, action, at)
			face = math.min(math.rad(80), face + math.rad(240) * dt) -- the camera swings round while the blade is drawn back
			local moved = Locomotion.step(legs, Locomotion.params("Humanoid"), { wish = Vector3.zero, face = face, mode = "Normal", action = action, actionT = at + dt }, dt)
			P.face = legs.yaw
			return moved
		end
		P.run(0.1); dash(P)
		local _, ends = watch(P, 0.75)
		local own, server = P.position.Unit, P.body().Unit
		expect.near(P.position.Magnitude, FLASH.ultimate.distance, 0.1)
		expect.truthy(own:Dot(server) > math.cos(math.rad(2)), `the player went {own}, the server's body {server}`)
		expect.truthy(own.X < -0.3, "it did turn")
		P.S.destroy(); table.clear(here.walls)
	end)

	t.test("ride: a capsule that is thrown round while the blade cuts does not take it along any faster than an honest one", function()
		table.clear(here.walls)
		local P = player(0.05, 0.05, {}, { weapon = "Longsword" })
		local c = P.fighter.character
		local function yaw() return Locomotion.yawOf(c.now.frame.LookVector, 0) end
		P.run(0.3)
		P.face = 1; P.run(0.2)
		expect.near(yaw(), 1, 1e-3, "without a blow the body looks where its capsule does")
		P.press({ kind = "Attack", move = table.find(Protocol.MOVES, "Slash"), pitch = 0 })
		local fastest, before, there, cut = 0, yaw(), nil, 0
		for i = 1, 90 do
			local action, at = c.now.action, c.now.actionT
			local active = action and action.kind == "Attack" and at >= action.startup and at < action.startup + Weapons.all.Longsword.moves.Slash.active
			if active then P.face = -1.5; cut += 1 end -- 143 degrees at once
			P.step()
			local now = yaw()
			if active then fastest = math.max(fastest, math.deg(math.abs(now - before)) * 60) end
			if cut > 0 and not there and math.abs(now + 1.5) < 1e-3 then there = i / 60 end
			before = now
		end
		expect.truthy(cut > 5, "it did cut")
		expect.truthy(fastest <= 1.25 * Locomotion.CUT_TURN, `{fastest} degrees a second`)
		expect.truthy(there, "in the end it looks where its capsule does")
		P.S.destroy(); table.clear(here.walls)
		return string.format("at most %.0f degrees a second in the cut", fastest)
	end)

	-- A client that hangs in a dash, or cheats, sends its capsule farther than the dash goes. Blade and body do not go along.
	t.test("ride: however far the capsule goes, blade and body end where the dash does, and from there the body walks", function()
		local told = {}
		for _, more in { 3.4, 8 } do
			local P = player(0.05, 0.05, { Vector3.new(0, 0, -FLASH.ultimate.distance - 5) }, { drawn = 60 })
			local victim = P.S.fighters[2]
			local whole = voxels(victim)
			P.run(0.3); dash(P)
			local ended, left, ahead, farthest = nil, more, 0, 0
			for _ = 1, 150 do
				local own = P.world.fighters[P.fighter.id].state
				if own.action and own.actionT > FLASH.startup + 0.05 and left > 0 then
					local step = math.min(left, 50 / 60); left -= step
					P.position += Vector3.new(0, 0, -step)
				end
				P.step()
				local now = P.fighter.character.now
				local at = -P.body().Z
				if select(3, Locomotion.carried(now.action, now.actionT)) then
					farthest = math.max(farthest, at); ended = 0
				elseif ended then
					ended += 1 / 60
					ahead = math.max(ahead, at - FLASH.ultimate.distance - 12 * 1.2 * ended)
				end
			end
			expect.truthy(farthest <= FLASH.ultimate.distance + 0.01, `in the dash it got {farthest} studs`)
			expect.truthy(ahead < 0.05, `{ahead} studs farther than somebody who walks on at its end`)
			expect.equal(voxels(victim), whole, "whoever stands beyond the reach of a dash of its length is not touched")
			table.insert(told, string.format("%.1f studs more: the body %.1f in the dash", more, farthest))
			P.S.destroy(); table.clear(here.walls)
		end
		return table.concat(told, "; ")
	end)

	t.test("ride: a capsule that never comes is put where the body is, once", function()
		table.clear(here.walls)
		local P = player(0.05, 0.05, {})
		P.run(0.3); dash(P)
		P.travel = function() return Vector3.zero end
		P.run(0.7)
		expect.near(P.body().Z, -FLASH.ultimate.distance, 0.01)
		local put = nil
		local resets = P.guard.reset
		P.guard.reset = function(self, position, now) put = position; resets(self, position, now) end
		P.run(1.3)
		expect.truthy(put, "the server decides"); expect.near(put.Z, -FLASH.ultimate.distance, 0.01)
		P.S.destroy(); table.clear(here.walls)
	end)
end
