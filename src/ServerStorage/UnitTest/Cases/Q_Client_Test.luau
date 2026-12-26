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
		expect.truthy(emitters <= 24, `{emitters} emitters`)
		return `{emitters} emitters, {#here.played} sounds in the last frames`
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
				world:receive({ type = "impact", kind = "Flesh", stamp = Protocol.stamp(10 + i / 60), point = Vector3.zero, direction = Vector3.xAxis, power = 1, by = 1, on = 2, swing = 9, weapon = "Longsword" })
				world:render(10 + i / 60 + 0.001); feel:frame(0.001)
				expect.equal(#here.played, 0, "not heard twice")
				world:receive({ type = "impact", kind = "Sever", stamp = Protocol.stamp(10 + i / 60), point = Vector3.zero, direction = Vector3.xAxis, power = 1, by = 1, on = 2, swing = 9, weapon = "Longsword" })
				world:render(10 + i / 60 + 0.002); feel:frame(0.001)
				expect.truthy(#here.played > 0, "but the limb is news")
			end
		end
		expect.truthy(first, "the blade touched")
	end)

	-- Where a frame lies on a screen: enough of the engine's layout for the HUD's own anchored frames.
	local function rect(frame, screen, scale)
		local size = Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset) * scale
		local at = Vector2.new(frame.Position.X.Scale * screen.X + frame.Position.X.Offset, frame.Position.Y.Scale * screen.Y + frame.Position.Y.Offset)
		local low = at - Vector2.new(size.X * frame.AnchorPoint.X, size.Y * frame.AnchorPoint.Y)
		return { x0 = low.X, y0 = low.Y, x1 = low.X + size.X, y1 = low.Y + size.Y, name = frame.Name }
	end
	local function apart(a, b) return a.x1 <= b.x0 or b.x1 <= a.x0 or a.y1 <= b.y0 or b.y1 <= a.y0 end

	t.test("client: the HUD draws stamina, slots, wounds and a great opponent, and fits every screen", function()
		local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
		local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
		local Vitals = require(ReplicatedStorage.VoxelCore.Vitals)
		local world = scene()
		local glowing = {}
		local hud = require(Client.CombatHud).new(Instance.new("Folder"), { key = function(name) return if name == "Ultimate" then "T" else "1" end, glow = function(name, amount) glowing[name] = amount end })
		local vitals = OwnVitals.new(Vitals)
		vitals:receive({ stamina = 20, rest = 5, meters = { Longsword = 1 } }, 10)
		local own, other = world.fighters[1], world.fighters[2]
		other.kit = setmetatable({ name = "Champion" }, { __index = other.kit })
		own.state.missing = { LeftArm = true }
		local input = { own = own, fighters = world.fighters, vitals = vitals, cost = 30, loadout = { "Longsword", "Katana" }, weapons = Weapons.all, now = 10 }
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
		own.alive = false; hud:frame(input, 1 / 60); expect.equal(hud.lower.Visible, false)
		input.own = nil; hud:frame(input, 1 / 60); expect.equal(hud.gui.Enabled, false)

		for _, case in {
			{ 667, 375, true }, { 844, 390, true }, { 1024, 768, true }, { 1180, 820, true }, { 1280, 720 }, { 1920, 1080 }, { 3840, 2160 },
		} do
			local screen, touch = Vector2.new(case[1], case[2]), case[3]
			hud:layout(screen, touch == true)
			local s = HudModel.scale(screen)
			local rects = { rect(hud.lower, screen, s), rect(hud.figure, screen, s), rect(hud.foe, screen, s) }
			if touch then
				local k = HudModel.touchScale(screen)
				for name, b in HudModel.TOUCH do
					table.insert(rects, { name = name, x0 = screen.X - (b.x + b.size / 2) * k, x1 = screen.X - (b.x - b.size / 2) * k, y0 = screen.Y - (b.y + b.size / 2) * k, y1 = screen.Y - (b.y - b.size / 2) * k })
				end
			end
			for i, a in rects do
				expect.truthy(a.x0 >= 0 and a.y0 >= 0 and a.x1 <= screen.X and a.y1 <= screen.Y, `{screen}: {a.name} is on the screen`)
				for j = i + 1, #rects do
					-- the buttons are round and checked against each other in Q_Hud
					if i <= 3 then expect.truthy(apart(a, rects[j]), `{screen}: {a.name} and {rects[j].name} overlap`) end
				end
			end
		end
	end)
end
