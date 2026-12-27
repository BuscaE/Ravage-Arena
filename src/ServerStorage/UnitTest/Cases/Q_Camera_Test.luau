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
		local lens, body = Vector3.new(0, 13, 18), Vector3.new(0, 3, 0) -- 17 studs from the coal: nearer than 13 it goes for that alone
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

	t.test("camera: what shines goes when it is close to the lens, even where it hides nothing, but not a danger", function()
		local CombatVeil = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatVeil)
		local HazardMotion = require(ReplicatedStorage.VoxelNet.HazardMotion)
		local ArenaPiece = require(game:GetService("ServerStorage").VoxelLab.ArenaPiece)
		local folder = Instance.new("Folder")
		local function lights(model) local out = {}; for _, d in model:GetDescendants() do if d:IsA("BasePart") and d.Material == Enum.Material.Neon then table.insert(out, d) end end; return out end
		local function strongest(model) local most = 0; for _, d in lights(model) do most = math.max(most, 1 - d.LocalTransparencyModifier) end; return most end
		local function dullest(model) local most = 0; for _, d in model:GetDescendants() do if d:IsA("BasePart") and d.Material ~= Enum.Material.Neon then most = math.max(most, d.LocalTransparencyModifier) end end; return most end
		-- a console at the right of the lens; what is looked at is ahead, so nothing of it is in the way
		local console, danger = ArenaPiece.build("Console", CFrame.new(5, 0, 12)), ArenaPiece.build("Console", CFrame.new(-5, 0, 12))
		for _, model in { console, danger } do
			for _, d in model:GetDescendants() do if d:IsA("BasePart") then d.LocalTransparencyModifier = 0 end end
			model.Parent = folder
		end
		danger:AddTag(HazardMotion.TAG)
		expect.equal(#lights(console), 4)
		local veil = CombatVeil.new(function() return { console, danger } end)
		local body = Vector3.new(0, 3, 0)
		local function at(lens, n) for _ = 1, n or 40 do veil:frame(lens, body, nil, DT) end end
		at(Vector3.new(0, 8, 13))
		expect.equal(strongest(console), 0, "gone, not a twentieth of it"); expect.equal(dullest(console), 0, "the desk stays"); expect.equal(strongest(danger), 1, "a danger warns")
		-- away from it and back: it comes and goes with the distance, never in one leap
		local last, leap = 0, 0
		for i = 0, 240 do
			at(Vector3.new(0, 8, 13 + i * 0.1), 1)
			local now = strongest(console); leap = math.max(leap, math.abs(now - last)); expect.truthy(now >= last - 1e-6, "only stronger on the way"); last = now
		end
		expect.equal(last, 1, "from afar it shines"); expect.truthy(leap < 0.05, `{leap} in a step of a tenth of a stud`)
		at(Vector3.new(0, 8, 13), 1); expect.equal(strongest(console), 0)
		-- let go of while it is dark
		veil.find = function() return { danger } end; at(Vector3.new(0, 8, 13)); expect.equal(strongest(console), 1, "whatever is not looked after is as it was")
		return string.format("at most %.3f in a tenth of a stud", leap)
	end)

	t.test("camera: at no start of The Grid does anything that shines stand before the lens", function()
		local ServerStorage = game:GetService("ServerStorage")
		local Game, Configure = require(ServerStorage.UnitTest.Game), require(ServerStorage.VoxelLab.Arenas.Configure)
		local nexus = require(ServerStorage.VoxelLab.Arenas.Nexus)
		table.clear(here.walls)
		local P = Game.new(here, { arena = true })
		local ok, note = pcall(function()
			local layout; for _, l in nexus.layouts do layout = if l.name == "TheGrid" then l else layout end
			P.game.scene:build(Configure.of(nexus, "TheGrid"))
			local nearest, dark = 1e9, 0
			for i, start in layout.starts do
				P.place(start.Position, math.atan2(-start.LookVector.X, -start.LookVector.Z)); P.run(0.5)
				local lens = P.client.camera.CFrame.Position
				for _, model in P.game.place.model:GetDescendants() do
					if model:IsA("Model") and model.Name == "Console" and model:HasTag(Veil.TAG) then
						for _, d in model:GetDescendants() do
							if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
								local gap = (d.CFrame:PointToObjectSpace(lens):Abs() - d.Size / 2):Max(Vector3.zero).Magnitude
								if gap < 10 then nearest = math.min(nearest, gap); dark += 1; expect.equal(d.LocalTransparencyModifier, Veil.GONE, `start {i}: {d.Name}, {gap} studs from the lens`) end
							end
						end
					end
				end
			end
			expect.truthy(dark > 0, "a console is close to the lens somewhere, or this shows nothing")
			return string.format("%d lights within 10 studs, the nearest %.1f, all of them gone", dark, nearest)
		end)
		P.stop()
		if not ok then error(note, 0) end
		return note
	end)

	-- Fighters as ClientWorld draws them. The picture is not: how much of the player comes through is reckoned along sight lines.
	local function drawn(id, name, at, yaw)
		local Core = ReplicatedStorage.VoxelCore
		local Pose, VoxelView = require(Core.Pose), require(Core.VoxelView)
		local kit = require(Core.Kit).get(name)
		local grid, rig = kit.build(1, 0.3, 100)
		local state = Pose.rest(CFrame.new(at) * CFrame.Angles(0, yaw, 0), rig.supports)
		local corner, poses = Pose.solve(kit, rig, Pose.center(grid.sx, grid.sz, grid.voxelSize), state)
		local view = VoxelView.new(name, corner, "Drawn", true, Instance.new("Folder"), poses)
		view:cover(grid, grid:occupied())
		return { id = id, kit = kit, grid = grid, state = state, corner = corner, poses = poses, view = view, alive = true, rev = 1 }
	end
	local function boxes(f)
		local list, seen, s = {}, {}, f.grid.voxelSize
		for _, b in f.view.owner do
			if not seen[b] then
				seen[b] = true
				local size = Vector3.new(b.sx, b.sy, b.sz) * s
				table.insert(list, { part = b.part, bone = b.bone, size = size, cells = b.sx * b.sy * b.sz, at = f.corner * (f.poses[b.bone] or CFrame.identity) * CFrame.new(Vector3.new(b.x, b.y, b.z) * s + size / 2) })
			end
		end
		return list
	end
	-- What shines and is less see-through than something dull right beside it, and how many shining boxes there are.
	local function lamps(f)
		local hang, n, s, all = 0, 0, f.grid.voxelSize, {}
		for _, b in f.view.owner do all[b] = true end
		for b in all do
			if b.part.Material ~= Enum.Material.Neon then continue end
			n += 1
			for c in all do
				local gap = math.max(math.abs(2 * b.x + b.sx - 2 * c.x - c.sx) - b.sx - c.sx, math.abs(2 * b.y + b.sy - 2 * c.y - c.sy) - b.sy - c.sy, math.abs(2 * b.z + b.sz - 2 * c.z - c.sz) - b.sz - c.sz) / 2 * s
				if c.bone == b.bone and c.part.Material ~= Enum.Material.Neon and gap <= 0 and c.part.LocalTransparencyModifier > 0 and b.part.LocalTransparencyModifier < Veil.BODY - 1e-6 then hang += 1 break end
			end
		end
		return hang, n
	end
	-- The mean, and the least, of the light from the player's silhouette; ahead: from the arena that many studs in front of them.
	local function comesThrough(eye, stands, list, ahead)
		local sum, least, n = 0, 1, 0
		for y = 0.5, 5, 0.5 do for x = -0.8, 0.8, 0.4 do
			local light, to = 1, stands + (if ahead then Vector3.new(x * 12, y, -ahead) else Vector3.new(x, y, 0.5))
			for _, b in list do
				local a, c, half = b.at:PointToObjectSpace(eye), b.at:PointToObjectSpace(to), b.size / 2
				local enter, leave = 0, 1
				for _, k in { "X", "Y", "Z" } do
					local d = c[k] - a[k]
					if math.abs(d) < 1e-6 then if math.abs(a[k]) > half[k] then enter = 2 end continue end
					local p, q = (-half[k] - a[k]) / d, (half[k] - a[k]) / d
					enter, leave = math.max(enter, math.min(p, q)), math.min(leave, math.max(p, q))
				end
				if enter <= leave then light *= b.part.LocalTransparencyModifier or 0 end
			end
			sum += light; least = math.min(least, light); n += 1
		end end
		return sum / n, least
	end

	t.test("camera: a great body behind the player does not hide them, and what it is about to do can still be seen", function()
		local CombatVeil = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatVeil)
		local eye, told, went = Vector3.new(-1.75, 10.8, 11.75), {}, 0
		local me = drawn(1, "Player", Vector3.zero, 0)
		for _, case in { { "Ravager", 4, 0 }, { "Ravager", 6, 2.5 }, { "Colossus", 5, 0 }, { "Colossus", 7, 0 }, { "Colossus", 10, 0 }, { "Brute", 5, 0 } } do
			local name, away, side = case[1], case[2], case[3]
			local great = drawn(2, name, Vector3.new(side, 0, away), math.atan2(side, away))
			local fighters, veil, strikes = { me, great }, CombatVeil.new(function() return {} end), nil
			local function run(n) for _ = 1, n do veil:others(eye, me, fighters, function() return strikes end, DT) end end
			local list = boxes(great)
			for _, b in list do b.part.LocalTransparencyModifier = 0 end
			local before, dark = comesThrough(eye, Vector3.zero, list), comesThrough(eye, Vector3.zero, list, 12)
			run(12)
			local mean, least = comesThrough(eye, Vector3.zero, list)
			local arena = comesThrough(eye, Vector3.zero, list, 12)
			local hang, shine = lamps(great)
			expect.equal(hang, 0, `{name} {away}: of {shine} that shine so many hang in the air`)
			if name == "Colossus" then expect.truthy(shine > 0, "it has a heart") end
			local solid, all = 0, 0
			for _, b in list do all += b.cells; solid += if b.part.LocalTransparencyModifier == 0 then b.cells else 0 end
			table.insert(told, string.format("%s %g/%g: %d%% -> %d%%, least %d%%, the arena ahead %d%% -> %d%%, %d%% solid", name, away, side, before * 100, mean * 100, least * 100, dark * 100, arena * 100, solid / all * 100))
			expect.truthy(mean > 0.7, `{told[#told]}: too little of the player`)
			expect.truthy(least > 0.35, `{told[#told]}: part of the player is hidden`)
			expect.truthy(solid / all > (if name == "Colossus" then 0.1 else 0.35), `{told[#told]}: too little of the monster`)
			if name == "Colossus" then expect.truthy(arena > 0.6, `{told[#told]}: nothing of the arena`) end
			for _, b in list do
				local nearest = b.at:PointToObjectSpace(eye):Abs() - b.size / 2
				if nearest:Max(Vector3.zero).Magnitude < 4.9 then expect.equal(b.part.LocalTransparencyModifier, Veil.GONE, "right before the lens") end
			end
			-- the arm it strikes with fades half at most, wherever it is
			strikes = {}
			for _, b in list do if b.part.LocalTransparencyModifier > Veil.RIM then strikes[b.bone] = true end end
			expect.truthy(next(strikes) ~= nil); run(12)
			for _, b in list do expect.truthy(b.part.LocalTransparencyModifier <= Veil.RIM + 1e-6, "what strikes") end
			strikes = nil; run(12)
			-- a wound makes new parts: they are clear at once where the old ones were
			local grid, gone = great.grid, {}
			for _, b in list do if b.part.LocalTransparencyModifier >= Veil.BODY and b.cells >= 8 then
				for idx, box in great.view.owner do if box.part == b.part then gone[1] = idx break end end
				break
			end end
			if gone[1] then
				local whole = {}
				for _, b in list do whole[b.part] = true end
				grid:damage(gone[1], 1e9); great.view:refresh(grid, gone); veil:others(eye, me, fighters, function() return nil end, DT)
				local most = 0
				for _, b in boxes(great) do if not whole[b.part] then most = math.max(most, b.part.LocalTransparencyModifier) end end
				expect.truthy(most >= Veil.BODY, "the parts beside the wound")
			end
			-- it goes away: solid again; it falls while it is in the way: what is left of it stays clear, until the player goes
			local there = great.state.frame
			great.state.frame = CFrame.new(0, 0, -40); great.corner = CFrame.new(0, 0, -40) * great.corner.Rotation; run(12)
			for _, b in boxes(great) do expect.equal(b.part.LocalTransparencyModifier, 0, "gone away") end
			great.state.frame = there; great.corner = CFrame.new(there.Position) * great.corner.Rotation; run(12)
			local remains, model = boxes(great), great.view.model
			great.view = nil; run(1); run(12)
			mean = comesThrough(eye, Vector3.zero, remains)
			expect.truthy(mean > 0.7, `{name}: only {mean} of the player behind its corpse`)
			expect.equal(next(veil.bodies), nil); expect.truthy(veil.lying[model])
			-- what shone on it goes out while it is looked after: from then on it clears like the rest, as if it had never shone
			local lit, was = {}, {}
			for _, b in remains do if b.part.Material == Enum.Material.Neon then table.insert(lit, b.part); was[b.part] = b.part.LocalTransparencyModifier end end
			for _, part in lit do part.Material = Enum.Material.Slate end
			run(12)
			local now, changed = {}, 0
			for _, b in remains do now[b.part] = b.part.LocalTransparencyModifier end
			for _, part in lit do changed += if now[part] < was[part] - 0.01 then 1 else 0 end
			local fresh = CombatVeil.new(function() return {} end); fresh:lies(model)
			for _ = 1, 12 do fresh:others(eye, me, { me }, function() return nil end, DT) end
			for _, b in remains do expect.near(b.part.LocalTransparencyModifier, now[b.part], 1e-6, "gone out") end
			went = math.max(went, changed)
			local stood = me.state.frame
			me.state.frame = CFrame.new(0, 0, 200); eye += Vector3.zAxis * 200; run(12)
			for _, b in remains do expect.equal(b.part.LocalTransparencyModifier, 0, "what is left of it") end
			me.state.frame = stood; eye -= Vector3.zAxis * 200
			model.Parent = nil; run(1); expect.equal(next(veil.lying), nil, "forgotten")
		end
		expect.truthy(went > 0, "one that has gone out is seen again beside what is clear")
		-- whoever is in front of the player hides nothing and stays as they are, and shines
		for _, name in { "Gladiator", "Colossus" } do
			local ahead, veil = drawn(3, name, Vector3.new(0, 0, -5), math.pi), CombatVeil.new(function() return {} end)
			for _ = 1, 12 do veil:others(eye, me, { [1] = me, [3] = ahead }, function() return nil end, DT) end
			for _, b in boxes(ahead) do expect.equal(b.part.LocalTransparencyModifier or 0, 0, "ahead") end
		end
		return table.concat(told, "; ")
	end)

	t.test("camera: a weapon in somebody's hand clears before the lens like the hand, but not one that strikes, and not only half when it lies there", function()
		local CombatVeil = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatVeil)
		local WeaponModel = require(ReplicatedStorage.VoxelCore.WeaponModel)
		local eye = Vector3.new(-1.75, 10.8, 11.75)
		local me, other = drawn(1, "Player", Vector3.zero, 0), drawn(2, "Raider", Vector3.new(-1.4, 4, 9.5), 0)
		local folder, strikes = Instance.new("Folder"), nil
		local function give(at)
			local model = WeaponModel.build("Hammer")
			model.PrimaryPart.CFrame = at
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 0
					if d ~= model.PrimaryPart then d.CFrame = at * (d:GetAttribute("At") or CFrame.identity) end
				end
			end
			model.Parent = folder
			return model
		end
		local function most(model)
			local least, top, n = 1, 0, 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 1 and d.Size.Magnitude > 0.2 then n += 1; least, top = math.min(least, d.LocalTransparencyModifier), math.max(top, d.LocalTransparencyModifier) end
			end
			expect.truthy(n > 5, n)
			return least, top
		end
		local hammer = give(CFrame.new(-1.6, 9.5, 9.5)); other.weapon = hammer
		local veil, fighters = CombatVeil.new(function() return {} end), { me, other }
		local function run(n) for _ = 1, n do veil:others(eye, me, fighters, function() return strikes end, DT) end end
		run(12); expect.equal((most(hammer)), Veil.GONE, "before the lens")
		strikes = {}; run(12); expect.near(select(2, most(hammer)), Veil.RIM, 1e-6, "it strikes")
		strikes = nil; run(12)
		-- it changes hands for another one, and the old one lies there
		local second = give(CFrame.new(-1.6, 9.5, 9.5)); other.weapon = second
		run(1); expect.truthy(veil.lying[hammer], "it lies about now"); run(12)
		expect.equal((most(hammer)), Veil.GONE); expect.equal((most(second)), Veil.GONE)
		-- the player goes away
		me.state.frame = CFrame.new(0, 0, 200); eye += Vector3.zAxis * 200; run(12)
		expect.equal(select(2, most(hammer)), 0); expect.equal(select(2, most(second)), 0)
		me.state.frame = CFrame.new(); eye -= Vector3.zAxis * 200; run(12)
		fighters[2] = nil; run(12)
		expect.equal(next(veil.bodies), nil); expect.equal(select(2, most(second)), 0, "nobody left it see-through")
	end)

	t.test("camera: corpses and what was struck off clear like bodies, and the camera does not stop at them", function()
		table.clear(here.walls)
		local Game = require(game:GetService("ServerStorage").UnitTest.Game)
		local P = Game.new(here, {})
		local ok, note = pcall(function()
			P.place(Vector3.zero, 0); P.run(1)
			local camera = P.client.camera
			local eye, looks = camera.CFrame.Position, camera.CFrame.LookVector
			-- as the engine brings them: one stiff piece with all its bones, solid, in the folder of the pieces
			local folder = workspace.Combat.Structures
			local corpse = drawn(77, "Colossus", P.own().state.frame.Position + Vector3.new(0, 0, 5), 0)
			local model = corpse.view.model
			for _, b in boxes(corpse) do b.part.CanCollide = true end
			model.Parent = folder
			here.look(workspace.Combat)
			local world, back = P.client.world, Vector3.new(0, 0, 14)
			expect.truthy(workspace:Raycast(eye - back, back, { FilterDescendantsInstances = {} }), "it is in the way of a ray")
			world.remains:keep(77, 0, "Piece", 99, { model }, world.now + 100)
			P.run(1)
			local feet = P.own().state.frame.Position
			expect.truthy((camera.CFrame.Position - eye).Magnitude < 0.3, `the lens moved {(camera.CFrame.Position - eye).Magnitude} studs`)
			expect.truthy(camera.CFrame.LookVector:Dot(looks) > 0.999, "and looks where it did")
			local seen = comesThrough(camera.CFrame.Position, feet, boxes(corpse))
			expect.truthy(seen > 0.7, `{seen} of the player`)
			return string.format("%d%% of the player behind the corpse of a Colossus, the lens stays", seen * 100)
		end)
		P.stop()
		if not ok then error(note, 0) end
		return note
	end)

	t.test("camera: what a skin hangs on a body clears with it, and with what is left of it", function()
		local Core = ReplicatedStorage.VoxelCore
		local CombatVeil = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatVeil)
		local Adorn, Kit = require(ReplicatedStorage.VoxelNet.Adorn), require(Core.Kit)
		local eye = Vector3.new(-1.75, 10.8, 11.75)
		local me, other = drawn(1, "Player", Vector3.zero, 0), drawn(2, "Player", Vector3.new(-1.4, 4, 9.5), 0)
		other.kit = Kit.get("Player", "Sample")
		other.adorn = Adorn.body(other.kit.dress, other.grid, other.view)
		local fighters, veil = { me, other }, CombatVeil.new(function() return {} end)
		local function run(n) for _ = 1, n do veil:others(eye, me, fighters, function() return nil end, DT) end end
		local function worn(hung, amount, note)
			local n = 0
			for _, part in hung do n += 1; expect.near(part.LocalTransparencyModifier, amount, 1e-6, `{note}: {part.Name}`) end
			expect.truthy(n >= 3, `{note}: {n} ornaments`)
			return n
		end
		for _, part in other.adorn.hung do part.LocalTransparencyModifier = 0 end
		run(12)
		local n = worn(other.adorn.hung, Veil.GONE, "right before the lens")
		other.state = setmetatable({ frame = CFrame.new(0, 0, -20) }, { __index = other.state }); other.corner = CFrame.new(0, 0, -20)
		run(20)
		worn(other.adorn.hung, 0, "far away")
		-- a corpse, whose ornaments are kept beside it
		fighters[2] = nil
		local corpse, beside = drawn(3, "Player", Vector3.new(-1.4, 4, 9.5), 0), Instance.new("Folder")
		local model = corpse.view.model
		local hung = { }
		for i, part in other.adorn.hung do
			local p = part:Clone(); p.LocalTransparencyModifier = 0; p.CFrame = corpse.corner * (corpse.poses[other.kit.dress.ornaments[i].bone] or CFrame.identity) * other.kit.dress.ornaments[i].offset; p.Parent = beside
			hung[i] = p
		end
		local _ = corpse.view.owner
		veil:lies(model); run(2); veil:wears(model, hung); run(40)
		worn(hung, Veil.GONE, "on a corpse")
		return `{n} ornaments`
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
