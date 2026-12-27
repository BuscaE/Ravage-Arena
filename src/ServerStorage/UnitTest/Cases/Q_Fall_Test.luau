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

	t.test("fall: whoever goes along an edge and slowly over it falls once, on both sides, and never jumps back onto the deck", function()
		local told = {}
		for _, line in LINES do
			for _, angle in { 4, 12 } do -- degrees to the edge
				nexus(line, function(P, f)
					P.place(Vector3.new(EDGE - 0.4, 0, 16), 0); P.puts = 0
					local turn = math.rad(angle)
					P.wish = Vector3.new(math.sin(turn), 0, math.cos(turn))
					local began, hung, up, last, falls, was, sideways, at = nil, 0, 0, 0, 0, nil, 0, capsule(P)
					expect.truthy(P.run(6, function()
						local y = feet(P.own().state)
						up = math.max(up, y - last); last = y
						local a = P.own().state.action
						local now = a and a.move == "Falling" or false
						falls += if now and not was then 1 else 0; was = now
						if x(P) > EDGE and y > -0.5 then hung += 1 / 60 end
						if y < -0.5 then began = began or P.now() end
						local there = capsule(P)
						sideways = math.max(sideways, ((there - at) * FLAT).Magnitude * 60); at = there
						return P.died[f] ~= nil
					end), "it falls at last")
					P.wish = Vector3.zero
					expect.truthy(up < 0.05, `it comes up by {up}`); expect.equal(P.puts, 0, P.bound().guard.why); expect.equal(P.died[f].what, "Abyss")
					expect.truthy(falls <= 1, `{falls} falls`); expect.truthy(P.died[f].at - began < 1.8); expect.truthy(sideways < 40, `{sideways} studs/s`)
					table.insert(told, string.format("%s, %d degrees: %.1f s half over it, then down in %.2f s, across at most %.0f studs/s", line.name, angle, hung, P.died[f].at - began, sideways))
				end)
			end
		end
		return table.concat(told, "; ")
	end)

	t.test("fall: a floor that does not belong to the arena, 20 studs down, holds nobody up on either side", function()
		return nexus(LINES[1], function(P, f)
			table.insert(here.walls, { CFrame = CFrame.new(Game.CENTRE - Vector3.yAxis * 28), Size = Vector3.new(2048, 16, 2048) })
			P.wish = WAY
			expect.truthy(P.run(4, function() return feet(P.own().state) < -0.5 end), "over it")
			local began = P.now()
			expect.truthy(P.run(3, function() return P.died[f] ~= nil end), `it stands at {feet(f.character.now)}`)
			expect.truthy(P.died[f].at - began < 1.8, P.died[f].at - began); expect.truthy(feet(P.own().state) < -45, `on the screen it is at {feet(P.own().state)}`)
			expect.equal(P.puts, 0, P.bound().guard.why)
			return string.format("%.2f s", P.died[f].at - began)
		end)
	end)

	local Feedback = require(game:GetService("ReplicatedStorage").VoxelNet.Feedback)
	-- What has been heard since the list was last emptied.
	local function heard()
		local list = {}
		for _, p in here.played do
			for name, sound in Feedback.SOUNDS do
				if p.Asset == sound.id then table.insert(list, { name = name, speed = p.PlaybackSpeed }) end
			end
		end
		return list
	end
	t.test("fall: a fall into the abyss is heard as one, lower each time, and ends dull, and nothing cuts down there", function()
		expect.truthy(Feedback.AWAY[1].under > 7, "no pit sounds like it") -- as deep as those of the Execution Grounds
		return nexus(LINES[1], function(P, f)
			P.place(Vector3.new(EDGE - 0.9, 0, 20), YAW)
			P.run(0.5); P.wish = WAY
			expect.truthy(P.run(3, function() return feet(P.own().state) < -0.5 end), "over it")
			table.clear(here.played)
			expect.truthy(P.run(3, function() return P.died[f] ~= nil end)); P.run(0.5); P.wish = Vector3.zero
			local list, told, speeds = heard(), {}, {}
			for _, h in list do
				table.insert(told, string.format("%s %.2f", h.name, h.speed))
				if h.name == "swing" then table.insert(speeds, h.speed) end
				expect.truthy(h.name ~= "cut" and h.name ~= "clash" and h.name ~= "snap" and h.name ~= "step", table.concat(told, ", "))
			end
			expect.equal(#speeds, 3, table.concat(told, ", ")); expect.truthy(speeds[1] > speeds[2] and speeds[2] > speeds[3], "lower each time")
			expect.equal(#list, 5, table.concat(told, ", ")); expect.equal(list[4].name, "quake", "at last")
			return table.concat(told, ", ")
		end)
	end)

	t.test("fall: whoever watches somebody go over an edge stays up there", function()
		return nexus(LINES[1], function(P, f)
			P.game.binding.options.returns = function() return false end -- they stay dead, and watch
			local at = Game.CENTRE + Vector3.new(EDGE - 1, 0, 20)
			local other = P.arena:spawn({ kitName = "Player", weapon = "Longsword", frame = CFrame.lookAt(at, at + WAY) })
			local Legs = require(Lab.Legs)
			Legs.new(other.character, { falls = true, exclude = P.arena.walls, group = P.arena.group, ground = function() return P.arena.ground end })
			P.arena:harm(f, { what = "Spikes", profile = { id = "Spikes", kind = "Cut", damage = 255, minSpeed = 0, mass = 0, impulse = 0, stagger = 0, shove = 0 }, inside = function() return 0 end })
			local eye = workspace.CombatView.Effects.Eye
			local camera = P.client.camera
			expect.truthy(P.run(5, function() return camera.CameraSubject ~= nil and camera.CameraSubject.Name == "Eye" end), (function()
				local list = {}
				for id, x in P.client.world.fighters do table.insert(list, `{id} {x.kit.name} {x.alive} {x.view ~= nil}`) end
				return `they watch: own {P.client.world.yourId}: {table.concat(list, ", ")}; {camera.CameraSubject}`
			end)())
			P.run(0.2)
			local function away() return ((eye.CFrame.Position - other.character.now.frame.Position) * FLAT).Magnitude end
			expect.truthy(away() < 0.1, "the other one"); local high = eye.CFrame.Position.Y
			other.character.push = WAY * 14
			local low, deep, fastest, last = high, 0, 0, eye.CFrame.Position
			local sight, seen, n, rushes, was = RaycastParams.new(), 0, 0, 0, camera.CFrame.Position
			sight.FilterDescendantsInstances = { P.client.character, workspace.CombatView }
			expect.truthy(P.run(4, function()
				if P.died[other] then return true end
				local shown = P.client.world.fighters[other.id]
				if shown then deep = math.min(deep, feet(shown.state)) end
				if shown and shown.alive and shown.state.action and shown.state.action.move == "Falling" then
					local from = camera.CFrame.Position
					local body = shown.state.frame.Position + Vector3.yAxis * (shown.state.air + 2.5)
					local to = camera.CFrame:PointToObjectSpace(body)
					n += 1
					if not workspace:Raycast(from, body - from, sight) and -to.Z > math.abs(to.Y) * 1.43 then seen += 1 end
					rushes = math.max(rushes, (from - was).Magnitude * 60)
				end
				was = camera.CFrame.Position
				if camera.CameraSubject.Name == "Eye" then
					low = math.min(low, eye.CFrame.Position.Y); fastest = math.max(fastest, (eye.CFrame.Position - last).Magnitude * 60); last = eye.CFrame.Position
				end
				return false
			end), "it falls and dies")
			expect.truthy(deep < -40, `seen to fall: {deep}`); expect.truthy(low > high - 0.3, `the eye goes down {high - low}`); expect.truthy(fastest < 40, `{fastest} studs/s`)
			expect.equal(P.died[other].what, "Abyss")
			expect.truthy(seen >= 0.9 * n, `in the picture in {seen} of {n} frames`); expect.truthy(rushes < 60, `the camera goes at {rushes} studs/s`)
			P.run(1); expect.equal(camera.CameraType, Enum.CameraType.Custom)
			return string.format("seen down to %.0f in %d of %d frames, the eye %.1f lower at most and at %.0f studs/s, the camera at %.0f", deep, seen, n, high - low, fastest, rushes)
		end)
	end)

	t.test("fall: from the edge to whoever they watch then, the camera is never down there for a frame", function()
		return nexus(LINES[1], function(P)
			P.game.binding.options.returns = function() return false end
			local at = Game.CENTRE + Vector3.new(0, 0, 10)
			P.arena:spawn({ kitName = "Player", weapon = "Longsword", frame = CFrame.lookAt(at, at + WAY) })
			local camera = P.client.camera
			P.place(Vector3.new(EDGE - 0.9, 0, 20), YAW); P.wish = WAY
			expect.truthy(P.run(3, function() return feet(P.own().state) < -0.5 end), "over it")
			local low, watches = math.huge, 0
			P.run(6, function()
				low = math.min(low, camera.CFrame.Position.Y - Game.CENTRE.Y)
				if camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject and camera.CameraSubject.Name == "Eye" then watches += 1 end
				return watches > 30
			end); P.wish = Vector3.zero
			expect.truthy(watches > 30, "they watch the other one"); expect.truthy(low > 2, `{low} studs over the deck`)
			return string.format("never lower than %.1f studs over the deck", low)
		end)
	end)

	t.test("fall: in a match the kill goes to whoever pushed, no limb is counted, the wave ends with it, and every screen is told so", function()
		local P = Game.new(here, { up = 0.02, down = 0.02, waves = true, arena = true })
		local ok, why = xpcall(function()
			local configuration = table.clone(Configure.of(Nexus, "TheGrid")); configuration.traps = {}
			P.game.scene:build(configuration); P.place(FROM, YAW)
			local host, scene, session = P.game.host, P.game.scene, P.game.host.session
			local news, reports = {}, {}
			local remote, report = host.options.remote, session.io.report
			host.options.remote = { FireClient = function(_, player, payload) if payload.fell then table.insert(news, payload.fell) end; remote:FireClient(player, payload) end }
			session.io.report = function(r) table.insert(reports, r); if report then report(r) end end
			expect.truthy(P.run(40, function()
				local o = scene.director.opponents[1]
				return session.course and session.course.state.phase == "Fight" and o and o.fighter and not o.entrance
			end), "the first wave is in")
			-- Whoever has come in has no ground under them any more; the first of them because of the player.
			local foes, known = {}, {}
			expect.truthy(P.run(40, function()
				for _, o in scene.director.opponents do
					if o.fighter and not o.entrance and not known[o] then
						known[o] = true; table.insert(foes, o)
						if #foes == 1 then o.fighter.wronged = { by = P.fighter(), at = P.arena.clock } end
						o.legs.options.ground = function() return {} end
					elseif known[o] and o.fighter.status.alive then
						expect.equal(scene:stands(o), true, "it is in the game as long as it lives")
					end
				end
				return reports[1] ~= nil
			end), "the wave is over")
			P.run(0.2)
			local entry = session.tally.entries[1]
			expect.equal(entry.limbs, 0, "limbs"); expect.equal(entry.kills, 1)
			-- The kill and the coins of the wave come in the same moment: the kill stands first and for its whole time, the coins below.
			local screen = P.client.gui.CombatHud.News
			local function kill() return screen.Kill1.Visible and screen.Kill1.Line.Text:find("over the edge", 1, true) ~= nil end
			expect.truthy(kill(), `on the screen: {screen.Kill1.Line.Text}`)
			expect.truthy(screen.Coins.Visible and screen.Coins.Line.Text:find("Wave cleared", 1, true), `below it: {screen.Coins.Line.Text}`)
			expect.equal(news[1].edge, true); expect.equal(news[1].by, "me"); expect.equal(news[1].byId, 1); expect.equal(news[1].id, nil); expect.equal(#news, #foes)
			local mine = nil
			for _, share in reports[1].shares do mine = if share.id == 1 then share else mine end
			expect.truthy(mine, "in the report"); expect.equal(mine.felled, 1); expect.equal(mine.limbs, 0)
			-- a limb counts when a blow took it, and only arms and legs do
			local body = { id = 991, status = { limbs = { RightArm = false, LeftArm = true, RightLeg = true, LeftLeg = true, Head = false, Torso = false } }, character = foes[1].fighter.character }
			host:damaged(body, P.fighter().id, "Spikes"); expect.equal(entry.limbs, 0, "a spike took it")
			body.status.limbs.LeftArm = false; host:damaged(body, P.fighter().id); expect.equal(entry.limbs, 1, "a blow")
			host:damaged(body, P.fighter().id); expect.equal(entry.limbs, 1, "once")
			local stood, below = 0, true
			expect.truthy(P.run(5, function()
				stood += 1 / 60
				if screen.Coins.Visible and screen.Coins.Position.Y.Offset <= screen.Kill1.Position.Y.Offset then below = false end
				return not kill()
			end), "the kill goes in the end")
			expect.truthy(stood > 3.3, `it stood for {stood + 0.2} s`); expect.truthy(below, "the coins are never above it")
			return `{news[1].by} over the edge {news[1].name}`
		end, function(e) return if tostring(e):find(": expected ", 1, true) then e else `{e} @@ {debug.traceback(nil, 2):gsub("%s*\n%s*", " < "):sub(1, 900)}` end)
		P.stop()
		if not ok then error(why, 0) end
		return why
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
