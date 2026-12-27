--!nocheck
-- What an Epic weapon look shows of its own, and above all what it does not change.
return function(t)
	local expect, here = t.expect, t.here
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Catalogue, Styles = require(ReplicatedStorage.VoxelNet.Catalogue), require(ReplicatedStorage.VoxelNet.Styles)
	local Kit, Weapons = require(ReplicatedStorage.VoxelCore.Kit), require(ReplicatedStorage.VoxelCore.Weapons)
	local PLAIN = Styles.PLAIN

	local function bright(c) return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B end
	-- How far two colours are from each other to an eye (CIE 1976; 2 is hardly seen).
	local function lab(c)
		local function lin(v) return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4 end
		local function f(v) return if v > 0.008856 then v ^ (1 / 3) else 7.787 * v + 16 / 116 end
		local r, g, b = lin(c.R), lin(c.G), lin(c.B)
		local x, y, z = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505), f(0.2126 * r + 0.7152 * g + 0.0722 * b), f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089)
		return Vector3.new(116 * y - 16, 500 * (x - y), 200 * (y - z))
	end
	local function far(a, b) return (lab(a) - lab(b)).Magnitude end
	local function first(s) return s.Keypoints[1].Value end
	local function last(s) return s.Keypoints[#s.Keypoints].Value end

	t.test("styles: an entry has colours and nothing else, belongs to an Epic look, and is as bright as what is usual", function()
		local flesh = Kit.get("Player").build(1, 0.3, 100).look; flesh = flesh.palette[flesh.flesh].color
		local notes = {}
		for id, style in Styles.all do
			local item = Catalogue.ITEMS[id]
			expect.truthy(item and item.kind == "Look" and item.tier == "Epic", id)
			expect.truthy(table.isfrozen(style), id)
			local pairs_ = {}
			for field, value in style do
				if field == "wave" then
					for k, c in value do expect.equal(typeof(c), "Color3", `{id}.wave.{k}`); expect.truthy(PLAIN.wave[k], k); table.insert(pairs_, { `wave.{k}`, c, PLAIN.wave[k] }) end
					local weapon = Weapons.all[item.weapon]; expect.equal(weapon.moves[weapon.ultimate].ultimate.kind, "Wave", `{id} has a wave`)
				else
					expect.truthy(field == "trail" or field == "sparks" or field == "rays", `{id} has a field "{field}"`); expect.equal(typeof(value), "ColorSequence", `{id}.{field}`)
					local usual = PLAIN[field] or PLAIN.sparks
					table.insert(pairs_, { `{field} 1`, first(value), first(usual) }); table.insert(pairs_, { `{field} 2`, last(value), last(usual) })
				end
			end
			for _, p in pairs_ do
				local share = bright(p[2]) / bright(p[3])
				expect.truthy(share > 0.85 and share < 1.35, string.format("%s %s: %.2f as bright as usual", id, p[1], share))
				expect.truthy(far(p[2], flesh) >= 30, string.format("%s %s: %.0f from a wound", id, p[1], far(p[2], flesh)))
				table.insert(notes, string.format("%s %.2f/%.0f", p[1], share, far(p[2], flesh)))
			end
			expect.truthy(far(last(style.trail), last(PLAIN.trail)) >= 30 and far(last(style.sparks), last(PLAIN.sparks)) >= 30, `{id} can be told from a usual one`)
		end
		return `brightness/distance from a wound: {table.concat(notes, ", ")}`
	end)

	t.test("styles: a style goes with the weapon that struck, not with the hand", function()
		expect.equal(Styles.of("Daybreak", "Longsword", "Longsword"), Styles.all.Daybreak); expect.equal(Styles.of("Daybreak", "Katana", "Longsword"), nil)
		expect.equal(Styles.of(nil, "Longsword", "Longsword"), nil); expect.equal(Styles.of("SampleSword", "Longsword", "Longsword"), nil); expect.equal(Styles.of("Daybreak", "Longsword", "Spikes"), nil)
	end)

	if not here then
		return
	end
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local Client = game:GetService("StarterPlayer").StarterPlayerScripts

	-- Fighter 1 has Daybreak, 2 and 3 a usual Longsword; 1 is not the one who looks, or their blows would be guessed.
	local function scene(you)
		local folder, feel, waves = Instance.new("Folder"), nil, nil
		local S = { folder = folder, now = 10 }
		local world = require(ReplicatedStorage.VoxelNet.ClientWorld).new({
			parent = folder, pose = require(ReplicatedStorage.VoxelCore.Pose), kit = Kit.get, weapons = Weapons, baseVoxelSize = 0.3, durability = 100,
			impact = function(e) feel:blow(e); waves:told(e, S.now) end,
		})
		world:receive({ type = "welcome", version = Protocol.VERSION, yourId = you or 3 })
		for id = 1, 3 do
			local grid = Kit.get("Player").build(1, 0.3, 100)
			world:receive({ type = "spawn", id = id, rev = 0, kit = "Player", look = if id == 1 then "Daybreak" else nil, resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
				supports = {}, missing = {}, alive = true, weapon = "Longsword", hand = "RightArm", time = 10, startTime = 10,
				motion = { id = id, pos = Vector3.new(6 * id, 0, 0), yaw = 0, phase = 0, walk = 0, time = 10, vel = Vector3.zero, turn = 0, air = 0 } })
		end
		S.world, S.effects = world, require(Client.CombatEffects).new(folder)
		feel = require(Client.CombatFeel).new(world, S.effects, require(Client.CombatSound).new(folder))
		waves = require(Client.CombatWaves).new(world, folder)
		S.feel, S.waves = feel, waves
		local swing = 0
		function S.blow(kind, by, on, more)
			swing += 1
			local e = { type = "impact", kind = kind, stamp = Protocol.stamp(S.now - 0.1), point = Vector3.new(6, 3, -2), direction = Vector3.new(1, 0, -1).Unit, power = 1, by = by, on = on, swing = swing, weapon = "Longsword" }
			for k, v in more or {} do e[k] = v end
			world:receive(e)
		end
		function S.step(dt) S.now += dt or 1 / 60; world:render(S.now); feel:frame(dt or 1 / 60); waves:frame(S.now) end
		function S.all(class, name) local out = {}; for _, d in folder:GetDescendants() do if d.ClassName == class and (not name or d.Name == name or d.Parent.Name == name) then table.insert(out, d) end end; return out end
		S.step()
		return S
	end
	local function same(a, b) return first(a) == first(b) and last(a) == last(b) end
	-- What was thrown since the last look, by name.
	local function thrown(S, dt) table.clear(here.emitted); S.step(dt); return table.clone(here.emitted) end

	t.test("styles: the trail is where, as wide and as long as that of every other Longsword, and only its colours are its own", function()
		local S = scene()
		local a, b = S.feel.tracks[1].trail, S.feel.tracks[2].trail
		for _, field in { "Lifetime", "MinLength", "LightEmission", "LightInfluence", "Enabled" } do expect.equal(a[field], b[field], field) end
		for _, field in { "Attachment0", "Attachment1" } do expect.equal(a[field].Position, b[field].Position, field) end
		for i, k in b.Transparency.Keypoints do expect.equal(a.Transparency.Keypoints[i].Value, k.Value) end
		expect.truthy(same(a.Color, Styles.all.Daybreak.trail)); expect.truthy(same(b.Color, PLAIN.trail))
		local _, reach = Weapons.reach(Weapons.all.Longsword, 0); expect.truthy(math.abs(a.Attachment1.Position.Z + reach) < 1e-5, "it ends where the blade cuts")
	end)

	t.test("styles: sparks have the colours of the weapon that struck, also with a usual blow in the same frame and after it, and are as many", function()
		local S = scene()
		local function colours() local gold, usual = 0, 0; for _, e in S.all("ParticleEmitter", "sparks") do if same(e.Color, Styles.all.Daybreak.sparks) then gold += 1 elseif same(e.Color, PLAIN.sparks) then usual += 1 end end; return gold, usual end
		local gold, usual = colours(); expect.equal(gold, 0); expect.equal(usual, 6)
		S.blow("Flesh", 1, 2); S.blow("Flesh", 2, 1); S.step(); gold, usual = colours(); expect.equal(gold, 1); expect.equal(usual, 5)
		for _ = 1, 6 do S.blow("Blocked", 2, 1) end; S.step(); gold = colours(); expect.equal(gold, 0, "the usual ones are back")
		for _ = 1, 6 do S.blow("Blocked", 1, 2) end; S.step(); gold = colours(); expect.equal(gold, 6)
		S.blow("Flesh", nil, 1, { weapon = "Spikes" }); S.step(); gold = colours(); expect.equal(gold, 5, "a danger of the arena has none")
		for _, kind in Protocol.IMPACTS do
			S.blow(kind, 1, 2); local mine = thrown(S); S.blow(kind, 2, 3); local theirs = thrown(S)
			for _, name in { "sparks", "chips", "dust", "ring", "flash" } do expect.equal(mine[name], theirs[name], `{kind}: {name}`) end
			expect.equal(theirs.rays, nil, kind)
		end
	end)

	t.test("styles: rays where it clashes, breaks iron or takes something off, eight of them, short, near and only where there is time", function()
		local S = scene(); local camera = workspace.CurrentCamera; local before = camera.CFrame
		local ok, why = pcall(function()
			camera.CFrame = CFrame.new(6, 6, 12)
			for _, kind in Protocol.IMPACTS do S.blow(kind, 1, 2); expect.equal(thrown(S).rays, if kind == "Clash" or kind == "Sever" or kind == "ArmorBreak" then 8 else nil, kind) end
			S.blow("Clash", 2, 1); expect.equal(thrown(S).rays, 8, "it was met by another blade"); S.blow("Sever", 2, 1); expect.equal(thrown(S).rays, nil, "it lost an arm")
			S.blow("Sever", 1, nil); expect.equal(thrown(S).rays, nil, "only something that lay about")
			for _, e in S.all("ParticleEmitter", "rays") do
				expect.truthy(e.Speed.Max * e.Lifetime.Max + e.Size.Keypoints[1].Value <= 1.5, "studs"); expect.truthy(e.Lifetime.Max <= 0.15, "seconds"); expect.truthy(e.LightEmission < 1 and e.Brightness <= 3)
			end
			expect.equal(#S.all("PointLight"), 1); expect.equal(#S.all("ParticleEmitter", "rays"), 2, "however many fight")
			camera.CFrame = CFrame.new(6, 6, 70); S.blow("Clash", 1, 2); local far_ = thrown(S); expect.equal(far_.rays, nil, "too far"); expect.truthy(far_.sparks > 0)
			camera.CFrame = CFrame.new(6, 6, 12); for _ = 1, 100 do S.step(1 / 20) end; S.blow("Clash", 1, 2); expect.equal(thrown(S, 1 / 20).rays, nil, "a slow computer")
			for _ = 1, 300 do S.step(1 / 60) end; S.blow("Clash", 1, 2); expect.equal(thrown(S).rays, 8, "it is quick again")
		end)
		camera.CFrame = before
		if not ok then error(why, 0) end
	end)

	t.test("styles: no rays where the player has asked for low graphics", function()
		local S = scene(); local camera = workspace.CurrentCamera; local before = camera.CFrame
		camera.CFrame = CFrame.new(6, 6, 12); local got = {}
		local ok, why = pcall(function()
			for _, level in { 0, 1, 3, 4, 10 } do here.quality(level); S.blow("Clash", 1, 2); got[level] = thrown(S).rays end
		end)
		here.quality(nil); camera.CFrame = before
		if not ok then error(why, 0) end
		expect.equal(got[0], 8, "Automatic"); expect.equal(got[1], nil); expect.equal(got[3], nil); expect.equal(got[4], 8); expect.equal(got[10], 8)
	end)

	t.test("styles: what your own screen has shown at the touch is not thrown again when the server says so", function()
		local S = scene(1); local camera = workspace.CurrentCamera; local before = camera.CFrame
		camera.CFrame = CFrame.new(6, 6, 12)
		local ok, why = pcall(function()
			local seen = S.feel.seen
			seen:swing(1, 41); seen:guess(2, "Clash"); S.blow("Clash", 1, 2, { swing = 41 }); expect.equal(thrown(S).rays, nil, "known")
			seen:swing(2, 42); seen:guess(2, "Heavy"); S.blow("Sever", 1, 2, { swing = 42 }); expect.equal(thrown(S).rays, 8, "more than was thought")
			seen:swing(3, 43); seen:guess(2, "Clash"); S.blow("Sever", 1, 2, { swing = 43 }); expect.equal(thrown(S).rays, nil, "one blow, one time")
		end)
		camera.CFrame = before
		if not ok then error(why, 0) end
	end)

	t.test("styles: its wave has the size, the way and the time of every other, and keeps its colours when its sender has gone", function()
		local shots = {}
		for _, by in { 1, 2 } do
			local S = scene(); local shot = { frames = {} }; shots[by] = shot
			local lying = {}; for _, p in S.all("Part", "Wave") do lying[p] = p.CFrame end
			S.blow("Ultimate", by, nil, { point = Vector3.new(0, 3, 0), direction = Vector3.new(0, 0, -1) }); S.step()
			for n = 1, 90 do
				local flying = {}
				for _, p in S.all("Part", "Wave") do if p.CFrame ~= lying[p] then table.insert(flying, p) end end
				if #flying == 0 then break end
				shot.frames[n] = {}
				for i, p in flying do shot.frames[n][i] = { p.CFrame, p.Size, p.Transparency, p.Color } end
				if n == 3 then S.world:receive({ type = "removed", id = by }) end
				S.step()
			end
		end
		expect.truthy(#shots[1].frames > 5, `{#shots[1].frames} frames`); expect.equal(#shots[1].frames, #shots[2].frames)
		for n, frame in shots[1].frames do
			for i, p in frame do
				local q = shots[2].frames[n][i]
				expect.truthy((p[1].Position - q[1].Position).Magnitude < 1e-4 and (p[2] - q[2]).Magnitude < 1e-4 and math.abs(p[3] - q[3]) < 1e-5, `frame {n}, part {i}`)
				expect.equal(p[4], shots[1].frames[1][i][4], "it keeps its colours"); expect.truthy(i ~= 1 or far(p[4], q[4]) > 15, "and they are its own")
			end
		end
		return `{#shots[1].frames} frames`
	end)
end
