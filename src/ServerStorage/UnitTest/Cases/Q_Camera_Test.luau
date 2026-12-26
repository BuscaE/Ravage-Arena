--!nocheck
-- The lens with a wall at the player's back, and what is seen through beside pillars: does the picture keep the own body, the
-- blade and whoever stands within its reach? Computed, with the arena's walls as boxes; how it feels is for eyes in Studio.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Shoulder = require(ReplicatedStorage.VoxelNet.Shoulder)
	local Veil = require(ReplicatedStorage.VoxelNet.Veil)
	-- A ring like the Colosseum's: so many walls, each 20 wide, and studs from the middle to the face of one.
	local SEGMENTS = 16
	local INSIDE = 10 / math.tan(math.pi / SEGMENTS)
	local FLAT, UP, DT = Vector3.new(1, 0, 1), Vector3.yAxis, 1 / 60
	local STANDS = 3 -- studs from the ground to the middle of a body

	local function cast(from, way)
		local hit = workspace:Raycast(from, way, nil)
		return if hit then Shoulder.share(way, hit.Distance, hit.Normal) else 1
	end
	local function ring()
		table.clear(here.walls)
		for k = 0, SEGMENTS - 1 do
			table.insert(here.walls, { CFrame = CFrame.Angles(0, k * 2 * math.pi / SEGMENTS, 0) * CFrame.new(0, 12, INSIDE + 3.5), Size = Vector3.new(20.5, 24, 7) })
		end
		table.insert(here.walls, { CFrame = CFrame.new(0, -0.5, 0), Size = Vector3.new(160, 1, 160) })
	end
	local function looking(yaw, down) -- degrees
		return CFrame.fromEulerAnglesYXZ(math.rad(-down), math.rad(yaw), 0)
	end
	-- One frame of what the engine and the client do for a body at `at`; a: { shoulder, zoom }.
	local function frame(a, at, look)
		local offset = Shoulder.step(a.shoulder, CFrame.new(at), look.LookVector, cast, DT)
		local focus = at + UP * 1.5 + offset
		local back = look.LookVector * -a.zoom
		local pulled = look.Rotation + (focus + back * cast(focus, back)) -- the camera script comes nearer by itself
		local lens, field = Shoulder.lens(a.shoulder, pulled, focus, cast, cast, DT)
		return lens, pulled, field
	end
	local function settled(at, look, zoom)
		local a = { shoulder = Shoulder.new(), zoom = zoom or 13 }
		frame(a, Vector3.new(0, STANDS, 0), look) -- the distance is known from the open
		local lens, pulled, field
		for _ = 1, 90 do lens, pulled, field = frame(a, at, look) end
		return lens, pulled, field
	end
	-- Where in a picture of 16:9 a point is, -1..1 to the right and down.
	local function seen(lens, field, point)
		local p = lens:PointToObjectSpace(point)
		if p.Z > -0.3 then return math.huge, math.huge end
		local high = math.tan(math.rad(field / 2))
		return p.X / -p.Z / (high * 16 / 9), p.Y / p.Z / high
	end
	local BAR = 1 - 2 * 70 / 720 -- the upper edge of the bar with the weapons

	t.test("camera: in the open the lens is where the camera script has it, however the player looks and zooms", function()
		ring()
		for _, zoom in { 8, 13, 20 } do
			for _, down in { -30, -5, 20, 45, 70 } do
				if down < 0 and zoom > 8 then continue end -- the ground is in the way there
				local lens, pulled, field = settled(Vector3.new(3, STANDS, -4), looking(40, down), zoom)
				expect.equal(field, 70)
				expect.near((lens.Position - pulled.Position).Magnitude, 0, 0.02, `{zoom} studs, {down} down`)
				expect.truthy(lens.LookVector:Dot(pulled.LookVector) > 0.99999, "and looks the same way")
			end
		end
	end)

	t.test("camera: with the back to a wall the own body, the blade and whoever is in reach stay in the picture, and the aim stays level", function()
		ring()
		local lowest, nearest, script = 0, math.huge, math.huge
		for _, room in { 1.1, 1.8, 3, 5, 7, 9 } do -- studs from the middle of the body to the wall
			for turn = 0, 67.5, 22.5 do -- the ring is the same four times
				for _, off in { -50, 0, 50 } do -- does not look straight to the middle
					local out = CFrame.Angles(0, math.rad(turn), 0)
					local at = out * Vector3.new(0, STANDS, INSIDE - room)
					local look = looking(turn + off, Shoulder.TILT)
					local lens, pulled, field = settled(at, look)
					local label = `{room} studs from the wall, {off} degrees off`
					expect.equal(Shoulder.aim(look.LookVector), 0)
					expect.truthy((lens.LookVector * FLAT).Unit:Dot((look.LookVector * FLAT).Unit) > 0.99999, "never turned")
					local ahead, right = (look.LookVector * FLAT).Unit, look.RightVector
					for name, point in {
						head = at + UP * 2, hand = at + ahead * 1.5 + right * 1.2, point = at + ahead * 5 + right,
						["their feet"] = at + ahead * 6 - UP * 2.4, ["their head"] = at + ahead * 6 + UP * 2,
						["left of it"] = at + (ahead - right).Unit * 6, ["right of it"] = at + (ahead + right).Unit * 6,
						["somebody far away"] = at + ahead * 40,
					} do
						local x, y = seen(lens, field, point)
						lowest = math.max(lowest, y)
						expect.truthy(math.abs(x) < 1 and y > -1, `{label}: {name} is out of the picture ({x}, {y})`)
						expect.truthy(y < BAR, `{label}: {name} is behind the bar with the weapons ({y})`)
					end
					nearest = math.min(nearest, (lens.Position - at - UP * 2).Magnitude)
					script = math.min(script, (pulled.Position - at - UP * 2).Magnitude)
					expect.truthy((lens.Position * FLAT).Magnitude < INSIDE / math.cos(math.pi / 16) - 0.3, `{label}: the lens is in the arena`)
				end
			end
		end
		expect.truthy(nearest > Shoulder.NEAR, `the lens comes as near as {nearest}`)
		return string.format("nearest to the head %.1f studs (the camera script: %.1f), lowest in the picture at %.2f, the bar begins at %.2f", nearest, script, lowest, BAR)
	end)

	t.test("camera: it goes up and comes down again without a jerk, and somebody who looks up at a giant still sees the sky", function()
		ring()
		local a = { shoulder = Shoulder.new(), zoom = 13 }
		local last, most, turned = nil, 0, 0
		for i = 1, 600 do -- backs up to the wall at 12 studs/s, stands, walks away
			local z = if i < 300 then math.min(INSIDE - 1.2, 30 + i * 0.2) else math.max(30, INSIDE - 1.2 - (i - 300) * 0.2)
			local at = Vector3.new(0, STANDS, z)
			local lens = frame(a, at, looking(0, Shoulder.TILT))
			if last then
				most = math.max(most, (lens.Position - last.Position).Magnitude)
				turned = math.max(turned, math.deg(math.acos(math.min(1, lens.LookVector:Dot(last.LookVector)))))
			end
			last = lens
		end
		expect.truthy(most < 0.45, `{most} studs in a frame`); expect.truthy(turned < 1.5, `{turned} degrees in a frame`)
		-- a quick turn that puts the wall behind the player
		a = { shoulder = Shoulder.new(), zoom = 13 }
		local at = Vector3.new(0, STANDS, INSIDE - 1.5)
		for i = 1, 90 do
			local lens = frame(a, at, looking(math.clamp((i - 30) * 12, 0, 180) + 180, Shoulder.TILT))
			expect.truthy(lens.Position.Z < INSIDE - 0.2, `frame {i}: {INSIDE - lens.Position.Z} from the wall`)
		end
		local lens = settled(at, looking(0, -15))
		expect.truthy(lens.LookVector.Y > 0.2, "looks up")
		return string.format("at most %.2f studs and %.1f degrees in a frame", most, turned)
	end)

	t.test("camera: a pillar beside the player clears when it covers the fight, and is solid again when it does not", function()
		local pillar = { at = CFrame.new(24, 11, 19), size = Vector3.new(6, 22, 6) }
		local C = Vector3.new(0, 0, 0)
		-- where the lead stood: 13 studs of camera, the pillar covering the left half of the picture
		local body = Vector3.new(27.9, STANDS, 14.5)
		local function lensOf(at, to, zoom)
			local ahead = ((to - at) * FLAT).Unit
			local look = (ahead - UP * math.tan(math.rad(20))).Unit
			return at + UP * 3.5 + ahead:Cross(UP) * -1.75 - look * zoom
		end
		local lens = lensOf(body, Vector3.new(0, 0, -20), 13)
		expect.truthy(Veil.covers(pillar, lens, body, nil), "it is in the way")
		expect.equal(Veil.covers(pillar, lensOf(Vector3.new(0, STANDS, 0), Vector3.new(24, 0, 19), 13), Vector3.new(0, STANDS, 0), nil), false, "not one that stands behind the fight")
		-- an opponent behind it, as seen from the body, stays hidden; one whom only the lens cannot see does not
		local away = Vector3.new(10, STANDS, 19)
		local eye = lensOf(away, Vector3.new(40, 0, 19), 10)
		expect.equal(Veil.covers(pillar, eye, away, Vector3.new(33, STANDS, 19)), false, "who hides behind a pillar is hidden")
		local v, clear, solid = Veil.new(), nil, nil
		for i = 1, 60 do
			local amount = Veil.step(v, i <= 30, DT)
			if amount >= Veil.CLEAR - 1e-6 then clear = clear or i end
			if i > 30 and amount <= 0 then solid = solid or i - 30 end
		end
		expect.truthy(clear <= 10, `see-through after {clear} frames`); expect.truthy(solid and solid <= 29, `solid after {solid} frames`)
		return C and `see-through after {clear} frames, solid again {solid} after it is out of the way`
	end)

	t.test("camera: in the real client the lens rises at the arena's wall and a pillar beside the player clears", function()
		table.clear(here.walls)
		local Game = require(game:GetService("ServerStorage").UnitTest.Game)
		local P = Game.new(here, { arena = true })
		local ok, note = pcall(function()
			local head = Vector3.new(0, 5, 0)
			local pillars = {}
			for _, model in P.game.place.model:GetDescendants() do
				if model.Name == "Pillar" then model:AddTag(Veil.TAG); table.insert(pillars, model) end
			end
			-- the two places where the picture was not good enough: beside a pillar, and with the back to the wall
			P.place(Vector3.new(27.9, 0, 14.5), math.atan2(27.9, 34.5)); P.run(1)
			local camera, clear = P.client.camera, 0
			for _, model in pillars do
				for _, p in model:GetDescendants() do
					local seen, amount = pcall(function() return p.LocalTransparencyModifier end)
					if seen and amount > 0.7 then clear += 1 end
				end
			end
			expect.truthy(clear > 0, "the pillar is see-through")
			P.place(Vector3.new(34.3, 0, 34.2), math.atan2(34.3, 34.2)); P.run(1)
			local own = P.own().state.frame.Position
			local lens = camera.CFrame
			expect.truthy((lens.Position - own - head).Magnitude > 6, `{(lens.Position - own - head).Magnitude} studs from the head`)
			expect.truthy(lens.LookVector.Y < -0.6, "and looks down"); expect.equal(P.fighter().character.now.action, nil)
			P.client.press("Attack1"); P.run(0.2)
			local action = P.fighter().character.now.action
			expect.truthy(action and math.abs(action.pitch or 0) < 1e-6, "yet the blow is level")
			return string.format("lens %.1f studs from the head, looks %.0f degrees down; %d parts of the pillar see-through", (lens.Position - own - head).Magnitude, -math.deg(math.asin(lens.LookVector.Y)), clear)
		end)
		P.stop()
		if not ok then error(note, 0) end
		return note
	end)

	t.test("camera: only the screen changes, a barricade that breaks flies on solid, and the own body clears when the lens is too near", function()
		local CombatVeil = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatVeil)
		local folder = Instance.new("Folder")
		local function piece(at)
			local model = Instance.new("Model")
			for _, size in { Vector3.new(9.6, 5, 1.6), Vector3.new(3, 1, 0.4) } do
				local p = Instance.new("Part"); p.Size, p.CFrame, p.CanCollide, p.LocalTransparencyModifier, p.Parent = size, CFrame.new(at), size.Y == 5, 0, model
			end
			model.Parent = folder
			return model
		end
		local near, far = piece(Vector3.new(0, 2.5, 3)), piece(Vector3.new(0, 2.5, -30))
		local coal, flame = Instance.new("Part"), Instance.new("ParticleEmitter")
		coal.Material, coal.Size, coal.CanCollide, coal.LocalTransparencyModifier = Enum.Material.Neon, Vector3.one, false, 0
		coal.CFrame, coal.Parent, flame.Parent = CFrame.new(0, 5, 3), near, coal
		local there = { near, far }
		local veil = CombatVeil.new(function() return there end)
		local lens, body = Vector3.new(0, 9, 12), Vector3.new(0, 3, 0)
		for _ = 1, 20 do veil:frame(lens, body, nil, DT) end
		for _, p in near:GetChildren() do
			expect.near(p.LocalTransparencyModifier, if p == coal then 0.95 else Veil.CLEAR, 1e-6, "coals still shine at what is enough for stone")
			expect.equal(p.Transparency, 0)
		end
		expect.near(flame.LocalTransparencyModifier, 0.95, 1e-6)
		expect.equal(near:GetChildren()[1].CanCollide, true)
		for _, p in far:GetChildren() do expect.equal(p.LocalTransparencyModifier, 0) end
		expect.equal(#veil.models, 2)
		local plank = near:GetChildren()[2]
		plank.Parent = folder; there = { far }; near.Parent = nil
		for _ = 1, 40 do veil:frame(lens, body, nil, DT) end
		expect.equal(plank.LocalTransparencyModifier, 0, "a plank that flies about is solid")
		expect.equal(coal.LocalTransparencyModifier, 0); expect.equal(flame.LocalTransparencyModifier, 0)
		veil:own(near, 1); expect.near(near:GetChildren()[1].LocalTransparencyModifier, 0.5, 1e-6)
		veil:own(near, -3); expect.equal(near:GetChildren()[1].LocalTransparencyModifier, 0)
	end)

	t.test("camera: an arena that is taken down in front of the lens is forgotten, and one that arrives in parts clears as a whole", function()
		local CombatVeil = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatVeil)
		local folder, there = Instance.new("Folder"), {}
		local function part(model, size, y)
			local p = Instance.new("Part"); p.Size, p.CFrame, p.CanCollide, p.LocalTransparencyModifier = size, CFrame.new(0, y, 3), true, 0
			p.Parent = model
			return p
		end
		local pillar = Instance.new("Model"); pillar.Parent = folder
		part(pillar, Vector3.new(9.6, 5, 1.6), 2.5)
		there[1] = pillar
		local veil = CombatVeil.new(function() return there end)
		local lens, body = Vector3.new(0, 9, 12), Vector3.new(0, 3, 0)
		local function run(n) for _ = 1, n do veil:frame(lens, body, nil, DT) end end
		run(40)
		expect.near(pillar:GetChildren()[1].LocalTransparencyModifier, Veil.CLEAR, 1e-6)
		local late = part(pillar, Vector3.new(3, 1, 0.4), 5.5)
		run(40)
		expect.near(late.LocalTransparencyModifier, Veil.CLEAR, 1e-6, "what came later as well")
		-- between two looks, and while the engine still names it
		for _, named in { true, false } do
			pillar:Destroy()
			if not named then table.clear(there) end
			run(40)
			expect.equal(next(veil.pieces), nil); expect.equal(#veil.models, 0)
			pillar = Instance.new("Model"); pillar.Parent = folder
			part(pillar, Vector3.new(9.6, 5, 1.6), 2.5); there[1] = pillar
			run(40); expect.truthy(veil.pieces[pillar], "and the next one is there")
		end
		folder:Destroy()
	end)

	-- In the first duel of two clients in Studio the two did not face each other: the body was turned to the old camera before the
	-- camera was put behind it, on a slow frame all the way.
	t.test("camera: with a new body it stands behind that from the first frame on, wherever it looked before; a mended body turns nothing", function()
		local Game = require(game:GetService("ServerStorage").UnitTest.Game)
		local P = Game.new(here, { up = 0.05, down = 0.05 })
		local function off(a, b) return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi) end
		local function yawOf(frame) return math.atan2(-frame.LookVector.X, -frame.LookVector.Z) end
		local worst = 0
		for i, case in { { old = 0, new = 180, frame = 1 / 60 }, { old = 90, new = -90, frame = 1 / 4 }, { old = -120, new = 45, frame = 1 / 12 }, { old = 10, new = 170, frame = 0.6 } } do
			P.place(nil, math.rad(case.old))
			local new = math.rad(case.new)
			P.game.binding.options.spawnFrame = function() return CFrame.new(Game.CENTRE + Vector3.new(8, 0, 3 * i)) * CFrame.Angles(0, new, 0) end
			local before = P.client.character
			P.game.binding:respawn(P.player)
			local frames = 0
			for _ = 1, 40 do
				P.step(if P.client.character == before then 1 / 60 else case.frame)
				if P.client.character ~= before then
					frames += 1
					local camera, body = P.client.camera.CFrame, P.client.character.HumanoidRootPart.CFrame
					worst = math.max(worst, off(yawOf(camera), new), off(yawOf(body), new))
					expect.truthy(off(yawOf(camera), new) < 0.02, `{case.old} to {case.new}, frame {frames}: the camera is {math.deg(off(yawOf(camera), new))} off`)
					expect.truthy(off(yawOf(body), new) < 0.02, `{case.old} to {case.new}, frame {frames}: the body is {math.deg(off(yawOf(body), new))} off`)
				end
			end
			expect.truthy(frames > 10, "the new body is there")
			P.run(0.5)
			expect.truthy(off(yawOf(P.fighter().character.now.frame), new) < 0.02, "and on the server")
		end
		-- mended where it stands: the player goes on looking where they looked
		P.yaw = math.rad(77); P.run(0.5)
		local capsule, old = P.client.character, P.fighter()
		old.loadout[1] = nil
		P.game.binding:mend(); P.run(0.5)
		expect.truthy(P.fighter() ~= old and P.client.character == capsule, "a whole body in the same capsule")
		expect.truthy(off(yawOf(P.client.camera.CFrame), math.rad(77)) < 0.02, "the camera stays"); expect.truthy(off(yawOf(P.fighter().character.now.frame), math.rad(77)) < 0.05, "and the body")
		P.stop()
		return string.format("at most %.1f degrees off", math.deg(worst))
	end)
end
