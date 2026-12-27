--!nocheck
-- Runs the client's drawing modules once through, outside Studio only (t.here is what the local runner recorded): do they
-- run at all, does every kind of blow show something, does the HUD fit every screen. How it looks is for eyes in Studio.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Client = game:GetService("StarterPlayer").StarterPlayerScripts
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)

	local function scene()
		local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
		local Kit = require(ReplicatedStorage.VoxelCore.Kit)
		local folder = Instance.new("Folder")
		local feel
		local world = ClientWorld.new({
			parent = folder, pose = require(ReplicatedStorage.VoxelCore.Pose), kit = Kit.get, weapons = Weapons, baseVoxelSize = 0.3, durability = 100,
			impact = function(e) feel:blow(e) end,
		})
		world:receive({ type = "welcome", version = Protocol.VERSION, yourId = 1 })
		for id, name in { "Player", "Brute" } do
			local grid = Kit.get(name).build(1, 0.3, 100)
			world:receive({ type = "spawn", id = id, rev = 0, kit = name, resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
				supports = {}, missing = {}, alive = true, weapon = "Longsword", hand = "RightArm", time = 10, startTime = 10,
				motion = { id = id, pos = Vector3.new(0, 0, -4 * (id - 1)), yaw = if id == 1 then 0 else math.pi, phase = 0, walk = 0, time = 10, vel = Vector3.zero, turn = 0, air = 0 } })
		end
		local effects = require(Client.CombatEffects).new(folder)
		feel = require(Client.CombatFeel).new(world, effects, require(Client.CombatSound).new(folder))
		return world, feel, folder
	end

	t.test("client: every kind of blow shows and sounds, and a flash goes out again", function()
		local world, feel, folder = scene()
		world:render(10); feel:frame(1 / 60)
		for i, kind in Protocol.IMPACTS do
			table.clear(here.emitted); table.clear(here.played)
			world:receive({ type = "impact", kind = kind, stamp = Protocol.stamp(9.9), point = Vector3.new(0, 3, -2), direction = Vector3.new(1, 0, -1).Unit, power = 1,
				by = if i % 2 == 0 then 2 else 1, on = if i % 2 == 0 then 1 else 2, swing = i, weapon = "Longsword" })
			world:render(10 + i / 60); feel:frame(1 / 60)
			expect.truthy(#here.played > 0, `{kind} is heard`)
			expect.truthy(next(here.emitted), `{kind} is seen`)
		end
		local lit
		for _, d in folder:GetDescendants() do if d.ClassName == "PointLight" then lit = d end end
		expect.truthy(feel.shaking > 0, "the ground shakes")
		for i = 1, 90 do world:render(11 + i / 60); feel:frame(1 / 60) end
		expect.equal(lit.Enabled, false); expect.equal(feel.shaking, 0)
		expect.truthy(feel.tilt.Magnitude < 1e-3, "the camera is level again")
		local emitters = 0
		for _, d in folder:GetDescendants() do if d.ClassName == "ParticleEmitter" then emitters += 1 end end
		expect.truthy(emitters <= 25, `{emitters} emitters`)
		return `{emitters} emitters, {#here.played} sounds in the last frames`
	end)

	t.test("client: a step is heard once each time a limb comes down, and a giant's shakes the ground", function()
		local Feedback = require(ReplicatedStorage.VoxelNet.Feedback)
		local Pose = require(ReplicatedStorage.VoxelCore.Pose)
		local world, feel, folder = scene()
		local grid = require(ReplicatedStorage.VoxelCore.Kit).get("Ravager").build(1, 0.3, 100)
		world:receive({ type = "spawn", id = 3, rev = 0, kit = "Ravager", resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
			supports = {}, missing = {}, alive = true, hand = nil, weapon = nil, time = 10, startTime = 10,
			motion = { id = 3, pos = Vector3.new(6, 0, -6), yaw = 0, phase = 0, walk = 0, time = 10, vel = Vector3.zero, turn = 0, air = 0 } })
		workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 7, 4), Vector3.new(6, 3, -6))
		world:render(10); feel:frame(1 / 60)
		local counts, shaking = {}, 0
		for _, id in { 1, 3 } do
			local f = world.fighters[id]
			local cycles = 0
			table.clear(here.played); feel.shaking = 0
			for i = 1, 240 do
				local s = table.clone(f.state)
				s.walk, s.vel, s.air = 1, Vector3.new(0, 0, -9), 0
				local turn = f.kit.gait(s, Vector3.zero, 0, 1 / 60)
				s.phase = (s.phase + turn) % (2 * math.pi); cycles += turn / (2 * math.pi)
				f.state = s
				f.corner, f.poses, f.grips = Pose.solve(f.kit, f.rig, f.center, s)
				-- only this one: what the world would do with it is another matter
				local all = world.fighters
				world.fighters = { [id] = f }
				feel:frame(1 / 60)
				world.fighters = all
				if id == 3 then shaking = math.max(shaking, feel.shaking) end
			end
			counts[id] = { heard = #here.played, cycles = cycles }
		end
		for id, limbs in { [1] = 2, [3] = 4 } do -- give or take what is under way at the start and at the end
			local c = counts[id]
			expect.truthy(math.abs(c.heard - limbs * c.cycles) <= limbs, `{c.heard} steps in {c.cycles} cycles of {limbs} limbs`)
		end
		expect.truthy(shaking > 0.15 and shaking <= Feedback.step(1, 1).shake, `shaken by {shaking}`)
		-- a beat that wavers is one beat, one that comes round again is the next
		local heard, was = 0, nil
		for _, at in { 0.9, 0.97, 0.02, 0.98, 0.01, 0.3, 0.6, 0.95, 0.05 } do
			local landed
			landed, was = Feedback.landed(was, at)
			if landed then heard += 1 end
		end
		expect.equal(heard, 2)
		folder:Destroy()
		return string.format("%d steps in %.1f cycles, %d in %.1f, shaken by %.2f", counts[1].heard, counts[1].cycles, counts[3].heard, counts[3].cycles, shaking)
	end)

	t.test("client: your swing's contact is shown at once, and the server's word on it changes nothing", function()
		local world, feel = scene()
		world:motion({ seq = 1, time = 10, records = {} }, 10)
		world:render(10); feel:frame(1 / 60)
		expect.truthy(world:predict("Slash", 0, 10))
		-- the opponent stands where the blade passes
		local other = world.fighters[2]
		for _, s in other.samples do s.pos = Vector3.new(0, 0, -2.6) end
		local first
		for i = 1, 60 do
			table.clear(here.played)
			world:render(10 + i / 60); feel:frame(1 / 60)
			local touched = feel.tracks[1].touched[2]
			if touched and not first then
				first = i
				expect.truthy(#here.played > 0, "heard in the same frame")
				table.clear(here.played)
				local seen = feel.seen.swings[1].shown[2][1] -- the server says the same
				world:receive({ type = "impact", kind = seen, stamp = Protocol.stamp(10 + i / 60), point = Vector3.zero, direction = Vector3.xAxis, power = 1, by = 1, on = 2, swing = 9, weapon = "Longsword" })
				world:render(10 + i / 60 + 0.001); feel:frame(0.001)
				expect.equal(#here.played, 0, "not heard twice")
				world:receive({ type = "impact", kind = "Sever", stamp = Protocol.stamp(10 + i / 60), point = Vector3.zero, direction = Vector3.xAxis, power = 1, by = 1, on = 2, swing = 9, weapon = "Longsword" })
				world:render(10 + i / 60 + 0.002); feel:frame(0.001)
				expect.truthy(#here.played > 0, "but the limb is news")
			end
		end
		expect.truthy(first, "the blade touched")
	end)

	local SWING = 44 -- frames: just before a Slash (0.75 s) is over and the body's clock begins anew
	-- The server lets the swing on screen begin. One it never answers is drawn back after ClientWorld.PREDICTION_TIMEOUT.
	local function confirmed(world, own)
		local a = table.clone(own.state.action)
		a.id = 5
		world:receive({ type = "action", id = 1, time = own.startTime, startTime = own.startTime, action = a })
	end

	t.test("client: your blade goes through a friend and whoever is safe without a sound", function()
		for _, case in { { "Players", nil, false }, { nil, true, false }, { nil, nil, true } } do
			local world, feel = scene()
			world:motion({ seq = 1, time = 10, records = {} }, 10)
			world:render(10); feel:frame(1 / 60)
			local own, other = world.fighters[1], world.fighters[2]
			own.side, other.side, other.safe = "Players", case[1], case[2]
			for _, s in other.samples do s.pos = Vector3.new(0, 0, -2.6) end
			expect.truthy(world:predict("Slash", 0, 10)); confirmed(world, own)
			for i = 1, SWING do world:render(10 + i / 60); feel:frame(1 / 60) end
			expect.equal(feel.tracks[1].touched[2] ~= nil, case[3], `{case[1]}, safe {case[2]}`)
		end
	end)

	-- Your slash at a Brute who is iron all over, frame by frame. word: called once, as soon as the blade is seen to touch.
	local function atIron(word, frames)
		local world, feel = scene()
		world:motion({ seq = 1, time = 10, records = {} }, 10)
		world:render(10); feel:frame(1 / 60)
		local own, other = world.fighters[1], world.fighters[2]
		for _, s in other.samples do s.pos = Vector3.new(0, 0, -3.4) end
		for _, idx in other.grid:occupied() do buffer.writeu8(other.grid.tough, idx, 200); buffer.writeu8(other.grid.durability, idx, 200) end
		expect.truthy(world:predict("Slash", 0, 10))
		local tips, touched, box = {}, nil, Weapons.all.Longsword.boxes[1]
		for i = 1, frames do
			local now = 10 + i / 60
			world:render(now); feel:frame(1 / 60)
			table.insert(tips, world:gripOf(own, "RightArm") * (box.offset * Vector3.new(0, 0, -box.size.Z / 2)))
			if not touched and feel.tracks[1].touched[2] then
				touched = i
				if word then word(world, own, own.state.actionT, now) end
			end
		end
		expect.truthy(touched, "the blade met him")
		return world, feel, tips, touched, own, other
	end
	local function stopped(world, own, at, id)
		local a = table.clone(own.state.action)
		a.id, a.stopAt = id, at
		world:receive({ type = "action", id = 1, time = own.startTime + at, startTime = own.startTime, action = a })
	end

	t.test("client: your blade hangs at iron until the server speaks, but not for long, and then goes on where it would have been", function()
		local _, feel, tips, touched, own, other = atIron(confirmed, SWING)
		expect.equal(feel.seen.swings[1].shown[2][1], "Armor", "seen as what it is")
		local hung = 0
		for i = touched + 1, #tips do
			if (tips[i] - tips[i - 1]).Magnitude > 0.05 then break end
			hung += 1
		end
		expect.truthy(hung >= 6 and hung <= 8, `{hung} frames at the plate`)
		expect.equal(own.state.action.kind, "Attack")
		expect.near(own.state.actionT, SWING / 60, 1e-3, "the time that was held is made good")
		local flinch = other.state.flinch
		expect.truthy(flinch and flinch.power > 0 and flinch.power < 0.3, "the Brute feels it, a little")
		return `{hung} frames`
	end)

	t.test("client: a blade that was stopped is thrown back from where it was drawn, it does not jump there", function()
		local at
		-- the word comes 50 ms after the touch: it ended 30 ms before what is drawn
		local due
		local world, _, tips, touched, own = atIron(function(_, _, t, now) at, due = t - 0.03, now + 0.05 end, 30)
		expect.truthy(at and due)
		local plain = 0
		for i = 2, touched do plain = math.max(plain, (tips[i] - tips[i - 1]).Magnitude) end
		-- once more, now with the answer
		local answered = false
		local scene2, feel, _, _, mine = atIron(nil, 1 + touched)
		local box = Weapons.all.Longsword.boxes[1]
		local last, most = nil, 0
		for i = touched + 2, touched + 22 do
			local now = 10 + i / 60
			if not answered and now >= due then answered = true; stopped(scene2, mine, at, 7) end
			scene2:render(now); feel:frame(1 / 60)
			local tip = scene2:gripOf(mine, "RightArm") * (box.offset * Vector3.new(0, 0, -box.size.Z / 2))
			if last then most = math.max(most, (tip - last).Magnitude) end
			last = tip
		end
		expect.truthy(answered); expect.equal(mine.beyond, nil, "over")
		-- a recoil whose stop was known at once: 2.0; set back in one frame it was 4.6
		expect.near(mine.state.action.stopAt, at, 1e-6, "what counts is what the server said")
		expect.truthy(most <= 1.8 * plain, `{most} studs in a frame, {plain} in the swing itself`)
		return string.format("at most %.1f studs in a frame, the swing itself %.1f", most, plain)
	end)

	t.test("client: a limb on the ground is heard, but neither holds the blade nor jolts, and a blocked body gives way for a moment", function()
		local world, feel = scene()
		world:motion({ seq = 1, time = 10, records = {} }, 10)
		world:render(10); feel:frame(1 / 60)
		expect.truthy(world:predict("Slash", 0, 10)); world:render(10.1); feel:frame(1 / 60)
		local own, other = world.fighters[1], world.fighters[2]
		local function blow(kind, on, power)
			table.clear(here.played); feel.rate = Vector3.zero
			feel:blow({ type = "impact", kind = kind, stamp = 0, point = Vector3.new(0, 3, -2), direction = Vector3.xAxis, power = power or 1, by = 1, on = on, swing = 9, weapon = "Longsword" })
			local loud = 0
			for _, sound in here.played do loud = math.max(loud, sound.Volume) end
			return loud, feel.rate.Magnitude
		end
		own.held = nil
		local quiet, still = blow("Heavy", nil)
		expect.truthy(quiet > 0); expect.equal(still, 0); expect.equal(own.held, nil, "through it")
		local loud, jolted = blow("Heavy", 2)
		expect.near(quiet, loud / 2, 1e-3); expect.truthy(jolted > 0 and own.held)
		other.state.flinch = nil
		blow("Blocked", 2)
		local flinch = other.state.flinch
		expect.truthy(flinch and flinch.power > 0.2 and flinch.power < 0.5)
		-- what the server says about a wound is stronger, and stays
		other.state.flinch = { at = other.state.time, yaw = 0, power = 1 }
		blow("Blocked", 2); expect.equal(other.state.flinch.power, 1)
	end)

	t.test("client: a guard goes up and comes down with the key, and the server's word on it moves the blade over", function()
		local world = scene()
		world:motion({ seq = 1, time = 10, records = {} }, 10); world:render(10)
		local own = world.fighters[1]
		local guard = Weapons.all.Longsword.guard
		local function server(id, line, at, released)
			world:receive({ type = "action", id = 1, time = at, startTime = at, action = { id = id, kind = "Guard", weapon = "Longsword", move = line, limb = "RightArm", pitch = 0,
				startup = guard.raise, duration = if released then released + guard.lower else math.huge, releasedAt = released } })
		end
		expect.truthy(world:raise(0.1, 10, 1)); world:render(10)
		expect.equal(own.state.action.kind, "Guard"); expect.equal(own.state.action.move, guard.default); expect.near(own.state.action.pitch, 0.1, 1e-6)
		expect.truthy(not world:raise(0, 10.02, 2), "one at a time")
		-- confirmed: it goes on as it was
		world:render(10.08); server(5, guard.default, 10.05); world:render(10.1)
		expect.near(own.state.actionT, 0.1, 1e-6); expect.equal(own.state.action.id, 5)
		world:lower(10.5); world:render(10.5)
		expect.near(own.state.action.releasedAt, 0.5, 1e-6)
		world:render(10.5 + guard.lower + 0.01); expect.equal(own.state.action, nil, "down")
		-- pressed and let go before the server has answered: its first word does not raise it again
		expect.truthy(world:raise(0, 20, 3)); world:render(20.05); world:lower(20.05)
		server(6, guard.default, 20.04); world:render(20.07)
		expect.near(own.state.action.releasedAt, 0.05, 1e-6)
		server(6, guard.default, 20.04, 0.05); world:render(20.08); world:render(20.05 + guard.lower + 0.02)
		expect.equal(own.state.action, nil)
		-- the server saw another blow coming
		expect.truthy(world:raise(0, 30, 4)); world:render(30.08)
		local other = if guard.default == "High" then "Left" else "High"
		server(7, other, 30.05); world:render(30.08)
		expect.equal(own.state.action.move, other); expect.near(own.state.actionT, 0, 1e-6)
		expect.equal(own.state.action.from.move, guard.default); expect.near(own.state.action.fromT, 0.08, 1e-6)
		world:render(30.4)
		-- refused
		world:receive({ type = "action", id = 1, time = 31, startTime = 31 }); world:render(31.1); expect.equal(own.state.action, nil)
		expect.truthy(world:raise(0, 32, 5)); world:render(32.05)
		world:receive({ type = "refused", seq = 5, reason = "busy" }); world:render(32.06)
		expect.equal(own.state.action.move, "Feint", "drawn back"); world:render(32.21); world:render(32.22)
		expect.equal(own.state.action, nil)
		-- the blow that is seen coming decides the line, and a live blow of your own comes before any guard
		local foe = world.fighters[2]
		for _, sample in foe.samples do sample.pos, sample.yaw = Vector3.new(0, 0, -4), math.pi end
		world:receive({ type = "action", id = 2, time = 33, startTime = 33, action = { id = 1, kind = "Attack", weapon = "Longsword", move = "Chop", limb = "RightArm", pitch = 0.2, startup = 0.32, duration = 0.9 } })
		world:render(33.15)
		expect.truthy(world:raise(0, 33.15, 6)); expect.equal(own.state.action.move, Weapons.guardAgainst(Weapons.all.Longsword, "Chop", 1, 1)); expect.near(own.state.action.pitch, 0.2, 1e-6)
		world:receive({ type = "refused", seq = 6, reason = "busy" }); world:render(34)
		expect.truthy(world:predict("Slash", 0, 34, 7)); world:render(34.3)
		expect.truthy(not world:raise(0, 34.3, 8))
		own.state.missing = { LeftArm = true, RightArm = true }
		world:render(36); expect.truthy(not world:raise(0, 36, 9), "no arm, no guard")
	end)

	t.test("client: a wave flies where the server has it, a dash leaves images, and both are gone afterwards", function()
		local world, _, folder = scene()
		local waves = require(Client.CombatWaves).new(world, folder)
		local AIR = Weapons.all.Longsword.moves.AirSlash
		local function lit(name)
			local list = {}
			for _, d in folder:GetDescendants() do if d.Name == name and d.ClassName == "Part" and d.Transparency < 1 and d.CFrame.Position.Y > -1000 then table.insert(list, d) end end
			return list
		end
		world:motion({ seq = 1, time = 10, records = {} }, 10)
		world:render(10); waves:frame(10)
		expect.equal(#lit("Wave"), 0); expect.equal(#lit("Image"), 0)
		-- your own: with your swing, before any word from the server
		expect.truthy(world:predict("AirSlash", 0, 10))
		local start = 10 + AIR.startup
		world:render(start - 0.01); waves:frame(start - 0.01); expect.equal(#lit("Wave"), 0, "not in the windup")
		world:render(start + 0.1); waves:frame(start + 0.1)
		local parts = lit("Wave")
		expect.truthy(#parts > 3)
		local middle = Vector3.zero
		for _, p in parts do middle += p.CFrame.Position / #parts end
		local own = world.fighters[1]
		local from = Weapons.muzzle(own.state.frame, own.grid.sy * own.grid.voxelSize, 0)
		expect.near((middle - from.Position):Dot(from.LookVector), 0.1 * AIR.ultimate.speed, 1.2, "a tenth of a second on its way")
		-- the server's word about it does not make a second one, and its victims end it
		local told = { type = "impact", kind = "Ultimate", stamp = 0, point = from.Position, direction = from.LookVector, power = 1, by = 1, swing = 5, weapon = "Longsword" }
		waves:told(told, start + 0.12); waves:frame(start + 0.13); expect.equal(#waves.waves.list, 1); expect.equal(#lit("Wave"), #parts)
		waves:frame(start + AIR.ultimate.range / AIR.ultimate.speed + 0.01); expect.equal(#lit("Wave"), 0, "its way is over")
		-- somebody else's, stopped by a wall
		told.by, told.swing = 2, 6
		waves:told(told, 20); waves:frame(20.05); expect.equal(#lit("Wave"), #parts)
		waves:told({ kind = "Wall", by = 2, swing = 6, weapon = "Longsword", point = from * Vector3.new(0, 0, -5), direction = from.LookVector }, 20.06)
		waves:frame(20.09); expect.equal(#lit("Wave"), #parts, "not there yet"); waves:frame(20.11); expect.equal(#lit("Wave"), 0, "the wall")

		-- a dash
		world:receive({ type = "equipped", id = 1, stamp = 0, weapon = "Katana", hand = "RightArm", by = nil })
		world:render(30); own.state.action = nil
		expect.truthy(world:predict("FlashDash", 0, 30))
		local dash, seen = Weapons.all.Katana.moves.FlashDash, 0
		for i = 1, 60 do
			local since = i / 60
			local u = math.clamp((since - dash.startup) / dash.active, 0, 1)
			world:moveOwn(CFrame.new(0, 0, -dash.ultimate.distance * u), 1 / 60, 0)
			world:render(30 + since); waves:frame(30 + since)
			local images = #lit("Image")
			if since < dash.startup then expect.equal(images, 0) end
			seen = math.max(seen, images)
		end
		expect.truthy(seen >= 20, `{seen} parts of images at once`)
		waves:frame(32); expect.equal(#lit("Image"), 0)
		return `{#parts} parts a wave, at most {seen} of images`
	end)

	t.test("client: a giant hammer is large at its head only, leaves its wielder in sight and strikes where it is drawn", function()
		local Giant = require(ReplicatedStorage.VoxelNet.Giant)
		local WeaponModel = require(ReplicatedStorage.VoxelCore.WeaponModel)
		local Ultimates = require(game:GetService("ServerStorage").VoxelLab.Ultimates)
		local hammer = Weapons.all.Hammer
		local what = hammer.moves.Titan.ultimate
		local model = WeaponModel.build("Hammer")
		-- length along the weapon, and thickness across it, of every part, in grip space
		local function measure()
			local out = {}
			for _, d in model:GetDescendants() do
				if d:IsA("Weld") then
					local size, at = d.Part1.Size, d.C0
					local function across(axis) local v = at.Rotation:Inverse() * axis; return (math.abs(v.X) * size.X + math.abs(v.Y) * size.Y + math.abs(v.Z) * size.Z) / 2 end
					local z, half = -at.Position.Z, across(Vector3.zAxis)
					local side = math.max(math.abs(at.Position.X) + across(Vector3.xAxis), math.abs(at.Position.Y) + across(Vector3.yAxis))
					table.insert(out, { from = z - half, to = z + half, side = side })
				end
			end
			return out
		end
		local before = measure()
		local giant = Giant.new(model, "Hammer")
		local haft = 0.15
		for _, grown in { 0.3, 1 } do
			local scale, shaft = Weapons.scale(what, grown), Weapons.shaft(what, grown)
			giant:set(scale, shaft)
			local boxes, theirs = Giant.boxes(hammer.boxes, scale, shaft), Ultimates.scaled(hammer.boxes, scale, shaft)
			for i, box in theirs do
				expect.truthy((boxes[i].size - box.size).Magnitude < 1e-6 and (boxes[i].offset.Position - box.offset.Position).Magnitude < 1e-6, "the server strikes with the same boxes")
			end
			local neck = -boxes[1].offset.Position.Z - boxes[1].size.Z / 2
			local covered, last, behind, tip = 0, 0, 0, 0
			local parts = measure()
			table.sort(parts, function(a, b) return a.from < b.from end)
			for _, p in parts do
				behind, tip = math.min(behind, p.from), math.max(tip, p.to)
				if p.from < 3 and p.to < neck then expect.truthy(p.side <= 0.6, `{p.side} studs thick beside the wielder`) end
				if p.to < neck - 0.1 then expect.truthy(p.side <= haft * shaft * 1.6, `the haft is {p.side} thick`) end
				if p.from <= last + 0.02 then last = math.max(last, p.to) end
			end
			expect.truthy(last >= tip - 0.1, `in one piece as far as {last} of {tip}`)
			expect.near(behind, -2.11, 0.05, "behind the hands it is as long as ever")
			if grown == 1 then expect.near(tip, 41.6, 1) end
		end
		giant:set(1, 1)
		local after = measure()
		expect.equal(#after, #before)
		for i, p in before do expect.near(after[i].from, p.from, 1e-4); expect.near(after[i].to, p.to, 1e-4); expect.near(after[i].side, p.side, 1e-4) end
		model:Destroy()
	end)

	t.test("client: the camera stands back from your giant hammer, never into a wall", function()
		local world, feel = scene()
		world:render(10)
		local own = world.fighters[1]
		local at = CFrame.lookAt(Vector3.new(3, 8, 12), Vector3.new(3, 5, 0))
		local function view(free) return at * feel:view(at, function() return free end) end
		feel:frame(0.1); expect.truthy((view(1).Position - at.Position).Magnitude < 1e-6)
		own.state.grown = 1
		local last = 0
		for _ = 1, 90 do
			feel:frame(1 / 60)
			local away = (view(1).Position - at.Position).Magnitude
			expect.truthy(away >= last and away - last < 1.5, "smoothly"); last = away
		end
		expect.truthy(last > 13 and view(1).Position.Y > at.Position.Y + 6, `{last} studs back`)
		expect.truthy(view(1).LookVector:Dot(at.LookVector) > 0.999, "it looks where it did, so the aim is the same")
		expect.near((view(0.25).Position - at.Position).Magnitude, last / 4, 1e-3)
		own.state.grown = nil
		for _ = 1, 120 do feel:frame(1 / 60) end
		expect.truthy((view(1).Position - at.Position).Magnitude < 0.02)
		return string.format("%.1f studs back", last)
	end)

	t.test("client: your hammer grows with your blow, shrinks when the server says so, and its blows are aimed as the server aims them", function()
		local world = scene()
		local TITAN = Weapons.all.Hammer.moves.Titan
		world:motion({ seq = 1, time = 10, records = {} }, 10)
		world:receive({ type = "equipped", id = 1, stamp = 0, weapon = "Hammer", hand = "RightArm", by = nil })
		world:render(10)
		local own = world.fighters[1]
		-- the server agrees with a blow before a prediction runs out
		local function strike(w, move, at)
			local f = w.fighters[1]
			expect.truthy(w:predict(move, 0, at)); w:render(at + 0.02)
			local a = table.clone(f.state.action); a.id = 3
			w:receive({ type = "action", id = 1, time = at, startTime = at, action = a })
			w:render(at + 0.2)
			expect.equal(f.predicted, nil)
		end
		strike(world, "Titan", 10)
		local ground = 10 + TITAN.startup
		world:render(ground - 0.01); expect.equal(own.state.grown, nil)
		world:render(ground + 0.2); local size = own.state.grown
		expect.near(size, 0.2 / TITAN.ultimate.rise, 0.01, "no wait for the server")
		-- its word changes nothing
		world:receive({ type = "grown", stamp = Protocol.stamp(ground + 0.05), id = 1, growth = { startTime = ground, weapon = "Hammer", move = "Titan" } })
		world:render(ground + 0.2); expect.near(own.state.grown, size, 1e-3)
		world:render(ground + 0.8); expect.equal(own.state.grown, 1); expect.near(own.scale, 10, 0.01)
		own.state.action = nil
		expect.truthy(world:predict("Swing", 0.1, ground + 0.8)); expect.near(own.state.action.pitch, 0.1 + TITAN.ultimate.aim, 1e-6)
		-- a giant blow meets a body that is far from its middle line
		world:render(ground + 0.8 + own.state.action.startup + 0.1)
		-- struck: the size it has now, shrinking, and it does not grow again
		local struck = ground + 1.2
		local whole = TITAN.ultimate.rise + TITAN.ultimate.time
		world:receive({ type = "grown", stamp = Protocol.stamp(struck), id = 1, growth = { startTime = struck - whole, weapon = "Hammer", move = "Titan" } })
		world:render(struck); expect.near(own.state.grown, 1, 0.01)
		world:render(struck + TITAN.ultimate.sink / 2); expect.near(own.state.grown, 0.5, 0.02)
		world:render(struck + TITAN.ultimate.sink + 0.05); expect.equal(own.state.grown, 0); expect.near(own.scale, 1, 0.01)
		world:receive({ type = "grown", stamp = Protocol.stamp(struck + 0.5), id = 1, growth = nil })
		world:render(struck + 0.6); expect.equal(own.state.grown, nil)
		-- what the server never confirms is given up
		world, own = scene(), nil
		world:receive({ type = "equipped", id = 1, stamp = 0, weapon = "Hammer", hand = "RightArm", by = nil })
		world:render(10); own = world.fighters[1]
		world:motion({ seq = 1, time = 10, records = {} }, 10); strike(world, "Titan", 10); world:render(ground + 0.1); expect.truthy(own.state.grown > 0)
		world:motion({ seq = 2, time = ground + 0.78, records = {} }, ground + 0.78) -- heard, and not a word about the blow
		world:render(ground + 0.8); expect.equal(own.state.grown, nil); world:render(ground + 0.85); expect.equal(own.state.grown, nil, "and not begun again")
		-- somebody else's changes size when it is seen to, not when it is heard of
		local other = world.fighters[2]
		local function heard(seq, now) -- of a server that does not hang
			world:motion({ seq = seq, time = now, records = { { id = 2, pos = Vector3.new(0, 0, -4), yaw = math.pi, phase = 0, walk = 0, time = now, vel = Vector3.zero, turn = 0, air = 0 } } }, now)
		end
		heard(3, 40)
		world:receive({ type = "equipped", id = 2, stamp = Protocol.stamp(39), weapon = "Hammer", hand = "RightArm", by = nil })
		world:receive({ type = "grown", stamp = Protocol.stamp(40), id = 2, growth = { startTime = 40, weapon = "Hammer", move = "Titan" } })
		world:render(40.03); expect.equal(other.state.grown, nil)
		heard(4, 40.2); world:render(40 + 0.07 + 0.175); expect.near(other.state.grown, 0.5, 0.02)
	end)

	t.test("client: the HUD draws stamina, slots, wounds, a great opponent and how the run stands", function()
		local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
		local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
		local Vitals = require(ReplicatedStorage.VoxelCore.Vitals)
		local world = scene()
		local glowing = {}
		local hud = require(Client.CombatHud).new(Instance.new("Folder"), { key = function(name) return if name == "Ultimate" then "T" else "1" end, glow = function(name, amount) glowing[name] = amount end, menu = function() end, watch = function() end, ready = function() end })
		local vitals = OwnVitals.new(Vitals)
		vitals:receive({ stamina = 20, rest = 5, meters = { Longsword = 1 } }, 10)
		local own, other = world.fighters[1], world.fighters[2]
		other.kit = setmetatable({ name = "Champion" }, { __index = other.kit })
		own.state.missing = { LeftArm = true }
		local input = { own = own, fighters = world.fighters, vitals = vitals, cost = 30, loadout = { "Longsword", "Katana" }, weapons = Weapons.all, now = 10, me = 1, state = nil, several = false, covered = false, gates = {}, eye = CFrame.new(), fov = 70 }
		for _ = 1, 120 do hud:frame(input, 1 / 60) end
		expect.equal(hud.gui.Enabled, true)
		expect.near(hud.stamina.Size.X.Scale, 0.2, 0.005); expect.equal(hud.stamina.BackgroundColor3, Color3.fromRGB(255, 122, 42), "too little for a roll")
		expect.equal(hud.slots[1].name.Text, "Longsword"); expect.equal(hud.slots[3].name.Text, "")
		if Weapons.all.Longsword.ultimate then
			expect.equal(hud.slots[1].key.Text, "T"); expect.truthy(glowing.Ultimate > 0)
		end
		expect.equal(hud.limbs.LeftArm.frame.BackgroundTransparency, 1, "gone"); expect.equal(hud.limbs.RightArm.frame.BackgroundTransparency, 0)
		expect.equal(hud.foe.Visible, true); expect.equal(hud.title.Text, "THE CHAMPION")
		local shown = 0
		for _, p in hud.parts do if p.frame.Visible then shown += 1 end end
		expect.equal(shown, #other.kit.body.parts)
		hud:refuse("stamina"); hud:frame(input, 1 / 60)
		expect.truthy(hud.lower.Position.X.Offset ~= hud.middle, "shakes")
		for _ = 1, 60 do hud:frame(input, 1 / 60) end
		expect.equal(hud.lower.Position.X.Offset, hud.middle)
		expect.equal(hud.word.Visible, false, "no session, no words"); expect.equal(hud.header.Visible, false); expect.equal(hud.menu.frame.Visible, false)
		local Sessions = require(game:GetService("ServerStorage").UnitTest.Sessions)
		input.state = Sessions.endless(2)
		hud:frame(input, 1 / 60); input.now += 0.5; hud:frame(input, 1 / 60)
		expect.equal(hud.word.Visible, true); expect.equal(hud.loud.Text, "FIGHT"); expect.equal(hud.line.Text, "WAVE 7   5 LEFT   2 OF 2 STAND")
		expect.truthy(hud.header.Position.Y.Offset > hud.foe.Position.Y.Offset, "below the great opponent's line")
		expect.equal(hud.rows[1].frame.Visible, true); expect.equal(hud.rows[2].frame.Visible, false); expect.equal(hud.menu.frame.Visible, true)
		expect.equal(hud.marks[1].frame.Visible, false)
		input.gates = { Vector3.new(0, 0, -40), Vector3.new(40, 0, 3) }; hud:frame(input, 1 / 60)
		expect.equal(hud.marks[1].frame.Visible, true); expect.equal(hud.marks[1].frame.Rotation, 90, "over the one in view")
		expect.equal(hud.marks[2].frame.Rotation, 0, "to the right"); expect.equal(hud.marks[3].frame.Visible, false)
		own.alive = false; hud:frame(input, 1 / 60); expect.equal(hud.lower.Visible, false)
		input.own = nil; hud:frame(input, 1 / 60); expect.equal(hud.gui.Enabled, true, "words are there without a body")
		input.covered = true; hud:frame(input, 1 / 60); expect.equal(hud.gui.Enabled, false, "something else fills the screen")
		input.covered, input.state = false, nil; hud:frame(input, 1 / 60); expect.equal(hud.gui.Enabled, false)
	end)

	t.test("client: the probe shows the pages of results with made-up numbers, the player's own afterwards, and news in a match", function()
		local ServerStorage = game:GetService("ServerStorage")
		local Sessions, Game = require(ServerStorage.UnitTest.Sessions), require(ServerStorage.UnitTest.Game)
		local find = ReplicatedStorage.FindFirstChild
		-- what: "waves" for a match. run gets the game and what can be read on the screen.
		local function with(what, run)
			local link = { up = 0.03, down = 0.03, jitter = 0, loss = 0, probe = true }
			if what then link[what] = true else link.auto = "Menu" end -- in the hall, with the menu open
			local P = Game.new(here, link)
			rawset(ReplicatedStorage, "FindFirstChild", function(self, name, ...)
				return if name == Protocol.FOLDER then P.game.net else find(self, name, ...)
			end)
			local function texts()
				local out = {}
				for _, d in P.client.gui:GetDescendants() do
					if d.ClassName == "TextLabel" and d.Text ~= "" then
						local up, seen = d, true
						while up and up ~= P.client.gui do
							if up:IsA("GuiObject") and not up.Visible or up:IsA("ScreenGui") and not up.Enabled then seen = false end
							up = up.Parent
						end
						if seen then table.insert(out, d.Text) end
					end
				end
				return table.concat(out, " | ")
			end
			local ok, err = pcall(run, P, texts)
			rawset(ReplicatedStorage, "FindFirstChild", nil)
			P.stop()
			if not ok then error(err, 0) end
		end
		with(nil, function(P, texts)
			expect.equal(texts():find("Arena Coins"), nil, "nothing of it before")
			local menu = P.client.gui:FindFirstChild("CombatMenu")
			for name, page in Sessions.PAGES do
				if not menu.Enabled then P.client.press("Menu"); P.run(0.5) end
				expect.equal(menu.Enabled, true, "somebody looks into the menu when it comes")
				local said = P.game.probe("page", 2, name)
				expect.truthy(said:find(name, 1, true), said)
				P.run(1.5)
				local coins = 0
				for _, reward in page.rewards do coins += reward.coins end
				local shown = texts()
				expect.equal(menu.Enabled, false, `{name}: the menu does not lie over it`)
				P.client.press("Menu"); P.run(0.1); expect.equal(menu.Enabled, false, `{name}: nor can it be laid there`)
				if coins > 0 then
					local number = tostring(coins):gsub("^(%d)(%d%d%d)$", "%1,%2")
					expect.truthy(shown:find(`+{number} Arena Coins`, 1, true), `{name}: {number} in {shown}`)
				else
					expect.equal(shown:find("Arena Coins"), nil, `{name}: {shown}`)
				end
				P.run(1)
				expect.equal(texts():find("Arena Coins"), nil, `{name} is gone again`)
			end
			expect.truthy(P.game.probe("page", 2, "nonsense"):find("run-lost", 1, true), "an unknown name tells the names")
			expect.truthy(P.game.probe("page", nil, "news"):find("only in a match", 1, true), "and where nothing can be seen it says so")
		end)
		with("waves", function(P, texts)
			expect.truthy(P.run(20, function() return P.game.net:GetAttribute("Stage") == "Match" end), `the match begins: {P.game.net:GetAttribute("Stage")}`)
			P.run(0.5)
			local said = P.game.probe("page", 9, "news"); expect.truthy(said:find("for 9 s", 1, true), said)
			local function there(how)
				local shown = texts()
				expect.equal(shown:find("+276  Wave cleared and 3 more", 1, true) ~= nil, how, `{said}: {shown}`)
				expect.equal(shown:find("Elite Raider", 1, true) ~= nil, how, shown)
			end
			P.run(0.5); there(true); P.run(7.7); there(true); P.run(1.5); there(false)
		end)
	end)
end
