--!nocheck
-- A player at the edge, with the real client over a line: they stand there as long as they like, walk over it by their own will only,
-- fall on both sides alike and to their end in the dark, whatever their capsule claims, and the camera stays up. Outside Studio only.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ServerStorage = game:GetService("ServerStorage")
	local Lab = ServerStorage.VoxelLab
	local Game = require(ServerStorage.UnitTest.Game)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Falling, CombatState = require(Core.Falling), require(Core.CombatState)
	local Configure, Nexus = require(Lab.Arenas.Configure), require(Lab.Arenas.Nexus)
	local FLAT = Vector3.new(1, 0, 1)
	local LINES = { { name = "near", up = 0.02, down = 0.02 }, { name = "slow", up = 0.1, down = 0.1, jitter = 0.03, loss = 0.02 } }
	local FROM, WAY, EDGE = Vector3.new(20, 0, 20), Vector3.xAxis, 31.55 -- TheGrid: a plate ends at x = 31.55, and beyond is the shaft
	local YAW = -math.pi / 2 -- looks along WAY

	local function nexus(line, run)
		local link = table.clone(line); link.arena, link.layout = true, "OldRing"
		local P = Game.new(here, link)
		local configuration = table.clone(Configure.of(Nexus, "TheGrid")); configuration.traps = {}
		P.game.scene:build(configuration)
		P.run(0.2)
		P.died = {}
		local listener = P.arena.listener
		local told = listener.died
		listener.died = function(f, cause, by, what) P.died[f] = { by = by, what = what, at = P.now() }; if told then told(f, cause, by, what) end end
		P.place(FROM, YAW)
		P.puts = 0
		local ok, result = xpcall(run, function(e) return if tostring(e):find(": expected ", 1, true) then e else `{e} @@ {debug.traceback(nil, 2):gsub("%s*\n%s*", " < "):sub(1, 900)}` end, P, P.fighter())
		P.stop()
		if not ok then error(result, 0) end
		return result
	end
	local function capsule(P) return P.client.character.HumanoidRootPart.CFrame.Position end
	local function feet(state) return state.frame.Position.Y + math.max(0, state.air) - Game.CENTRE.Y end
	local function doing(f) local a = f.character.now.action; return a and (a.move or a.kind) end
	local function x(P) return capsule(P).X - Game.CENTRE.X end

	for _, line in LINES do
		t.test(`fall: over a {line.name} line somebody walks to the very edge and stands there, half over it, and then goes over`, function()
			return nexus(line, function(P, f)
				P.wish = WAY
				expect.truthy(P.run(3, function() return x(P) > EDGE + 0.05 end), "it gets there"); P.wish = Vector3.zero
				P.run(2, function() expect.truthy(doing(f) ~= "Falling", "it stands"); expect.near(feet(P.own().state), 0, 0.1) end)
				expect.equal(P.puts, 0, P.bound().guard.why); expect.truthy(x(P) > EDGE and x(P) < EDGE + 0.8, x(P))
				-- over it
				local camera, height = P.client.camera, P.client.camera.CFrame.Position.Y
				local usual = (camera.CFrame.Position - capsule(P)).Magnitude
				P.wish = WAY
				expect.truthy(P.run(1, function() return feet(P.own().state) < -0.5 end), "it falls on the screen")
				local began, apart, last, low, jump = P.now(), 0, 0, 0, 0
				P.run(0.25)
				expect.equal(doing(f), "Falling", "and on the server")
				last = feet(P.own().state)
				expect.truthy(P.run(3, function()
					local here_, there = feet(P.own().state), feet(f.character.now)
					if P.now() - began < 1 then apart = math.max(apart, math.abs(here_ - there)) end
					expect.truthy(here_ <= last + 0.05, "it does not rise"); jump = math.max(jump, last - here_); last = here_
					expect.truthy(jump < 2, `nor jump: {jump}`)
					expect.truthy(camera.CFrame.Position.Y > height - 1.5, `the camera stays up: {camera.CFrame.Position.Y - height}`)
					return P.died[f] ~= nil
				end), "it is over"); P.wish = Vector3.zero
				expect.equal(P.died[f].what, "Abyss"); expect.equal(P.puts, 0, P.bound().guard.why)
				local took = P.died[f].at - began
				expect.truthy(took < 1.8, took)
				local body = P.own().state.frame.Position
				expect.truthy(camera.CFrame.LookVector:Dot((body - camera.CFrame.Position).Unit) > 0.97, "it looks after them")
				P.run(1); expect.truthy(camera.CFrame.Position.Y > height - 1.5, "and stays until they watch somebody or stand again")
				-- a new body, and the camera behind it
				expect.truthy(P.run(9, function() return P.fighter() and P.fighter() ~= f and P.fighter().status.alive end), "again")
				P.run(1)
				expect.equal(camera.CameraType, Enum.CameraType.Custom); expect.near(feet(P.own().state), 0, 0.1); expect.equal(P.puts, 0)
				local away = camera.CFrame.Position - capsule(P)
				expect.near(away.Magnitude, usual, 3, "behind the new one"); expect.truthy(away.Y > 0)
				return string.format("%.2f s, both sides %.1f studs apart at most, %.1f studs in the longest frame", took, apart, jump)
			end)
		end)

		t.test(`fall: over a {line.name} line a roll, a dash and the step of a blow stop at the edge on both sides`, function()
			return nexus(line, function(P, f)
				local told = {}
				for _, key in { "Roll", "Attack1", "Attack2", "Attack3" } do
					for _, before in { 4, 1.2 } do
						P.place(Vector3.new(EDGE - before, 0, 20), YAW); P.puts = 0
						if key == "Roll" then P.wish = WAY; P.step() end
						P.client.press(key); P.step(); P.wish = Vector3.zero
						local far = 0
						P.run(1.6, function() far = math.max(far, x(P)); expect.truthy(doing(f) ~= "Falling" and feet(P.own().state) > -0.2, `{key}: over the edge`) end)
						expect.truthy(far < EDGE + 0.1, `{key}: {far - EDGE} beyond`); expect.equal(P.puts, 0, P.bound().guard.why)
						expect.near(((f.character.now.frame.Position - capsule(P)) * FLAT).Magnitude, 0, 0.3, `{key}: both in one place`)
						table.insert(told, string.format("%s %.1f", key, EDGE - far))
					end
				end
				return table.concat(told, ", ") .. " studs before it"
			end)
		end)

		t.test(`fall: over a {line.name} line a kick takes them over, and it is the kicker's`, function()
			return nexus(line, function(P, f)
				P.place(Vector3.new(EDGE - 0.9, 0, 20), YAW); P.puts = 0
				local at = Game.CENTRE + Vector3.new(EDGE - 3.9, 0, 20)
				local by = P.arena:spawn({ kitName = "Player", weapon = "Longsword", frame = CFrame.lookAt(at, at + WAY) })
				P.run(0.3)
				expect.truthy(P.arena:request(by, { kind = "Attack", move = "Kick", pitch = 0 }))
				expect.truthy(P.run(1.5, function() return doing(f) == "Falling" end), "over")
				expect.truthy(P.run(2.5, function() return P.died[f] ~= nil end)); expect.equal(P.died[f].by, by); expect.equal(P.puts, 0, P.bound().guard.why)
				expect.truthy(feet(P.own().state) < -30, `on the screen as well: {feet(P.own().state)}`)
			end)
		end)

		t.test(`fall: over a {line.name} line somebody thrown over the edge goes on falling, on both sides`, function()
			return nexus(line, function(P, f)
				P.place(Vector3.new(EDGE - 8, 0, 20), YAW); P.puts = 0
				CombatState.interrupt(f.machine, { kind = "Thrown", yaw = math.pi }, P.arena.clock)
				expect.truthy(P.run(1.2, function() return doing(f) == "Falling" end), "it falls")
				expect.truthy(f.character.now.frame.Position.X - Game.CENTRE.X > EDGE + 4, "beyond the edge")
				local apart, last = 0, math.huge
				P.run(3, function()
					local here_ = feet(P.own().state)
					if last < 0 then expect.truthy(here_ <= last + 0.05, "it does not come up again") end
					last = here_
					if P.now() then apart = math.max(apart, ((P.own().state.frame.Position - f.character.now.frame.Position) * FLAT).Magnitude) end
					return P.died[f] ~= nil
				end)
				expect.truthy(P.died[f], "gone"); expect.truthy(last < -30, last); expect.equal(P.puts, 0, P.bound().guard.why)
				return string.format("%.1f studs apart", apart)
			end)
		end)
	end

	t.test("fall: the camera leans out over the edge, so whoever falls sees themselves fall, whichever way they go", function()
		local told = {}
		for _, case in { { "walks", FROM, YAW }, { "backwards", Vector3.new(29, 0, 20), -YAW } } do
			nexus(LINES[1], function(P)
				P.place(case[2], case[3]); P.wish = WAY
				local camera, sight = P.client.camera, RaycastParams.new()
				sight.FilterDescendantsInstances = { P.client.character, workspace.CombatView }
				expect.truthy(P.run(4, function() return feet(P.own().state) < -0.5 end), "over it")
				local began, seen, n, fastest, last = P.now(), 0, 0, 0, camera.CFrame.Position
				P.run(1.2, function()
					local s, eye = P.own().state, camera.CFrame.Position
					local body = s.frame.Position + Vector3.yAxis * (s.air + 2.5)
					n += 1; seen += if workspace:Raycast(eye, body - eye, sight) then 0 else 1
					fastest = math.max(fastest, (eye - last).Magnitude * 60); last = eye
				end)
				expect.truthy(P.now() - began > 1.1)
				expect.truthy(seen >= 0.95 * n, `{case[1]}: in sight in {seen} of {n} frames`)
				expect.truthy(fastest < 60, `{case[1]}: the eye goes at {fastest} studs/s`)
				P.wish = Vector3.zero
				table.insert(told, string.format("%s: in sight in %d of %d frames, the eye at most %.0f studs/s", case[1], seen, n, fastest))
			end)
		end
		return table.concat(told, "; ")
	end)

	t.test("fall: a capsule that stays up in the air holds nobody up", function()
		return nexus(LINES[1], function(P, f)
			P.wish = WAY
			expect.truthy(P.run(3, function() return x(P) > EDGE - 0.5 end))
			local at = Game.CENTRE.X + EDGE
			P.each = function() -- a client that walks on over the shaft at the height of the deck
				at += 12 / 60
				local root = P.client.character:FindFirstChild("HumanoidRootPart")
				if root then root.CFrame = CFrame.new(at, Game.CENTRE.Y + 3, Game.CENTRE.Z + 20) end
			end
			expect.truthy(P.run(0.6, function() return doing(f) == "Falling" end), "it falls all the same")
			expect.truthy(P.run(2, function() return P.died[f] ~= nil end), "and dies"); P.each = nil
			expect.equal(P.died[f].what, "Abyss")
		end)
	end)

	t.test("fall: off a shelf of 4: they land and walk on, at once and together", function()
		local told = {}
		for _, line in LINES do
			local P = Game.new(here, line)
			table.clear(here.walls)
			local C = Game.CENTRE
			table.insert(here.walls, { CFrame = CFrame.new(C + Vector3.new(0, -1, 10)), Size = Vector3.new(60, 2, 40) }) -- ends at z = -10
			table.insert(here.walls, { CFrame = CFrame.new(C + Vector3.new(0, -5, -30)), Size = Vector3.new(60, 2, 60) }) -- 4 lower
			P.place(Vector3.new(0, 0, -6), 0); P.puts = 0
			local f = P.fighter()
			P.wish = Vector3.new(0, 0, -1)
			local fell, apart, slow, last, camera = 0, 0, 0, nil, P.client.camera
			P.run(2.2, function()
				if doing(f) == "Falling" then fell += 1 / 60 end
				local at = capsule(P)
				if last and (at - last).Magnitude < 0.08 and P.now() then slow += 1 / 60 end
				last = at
				expect.equal(camera.CameraType, Enum.CameraType.Custom, "the camera goes along")
				apart = math.max(apart, ((P.own().state.frame.Position - f.character.now.frame.Position) * FLAT).Magnitude)
			end)
			P.wish = Vector3.zero; P.run(1)
			expect.near(fell, 0.37, 0.08); expect.equal(P.puts, 0, P.bound().guard.why); expect.equal(doing(f), nil)
			expect.near(feet(P.own().state), -4, 0.05); expect.near(feet(f.character.now), -4, 0.05)
			expect.near(((f.character.now.frame.Position - capsule(P)) * FLAT).Magnitude, 0, 0.1)
			expect.truthy(capsule(P).Z - C.Z < -22, `it got to {capsule(P).Z - C.Z}`)
			table.insert(told, string.format("%s: %.2f s, %.1f studs apart at most, %.2f s slow", line.name, fell, apart, slow))
			P.stop()
		end
		return table.concat(told, "; ")
	end)
end
