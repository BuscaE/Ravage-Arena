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

	local function at(sequence, time) -- the colour of an age
		local keys = sequence.Keypoints
		for i = 2, #keys do
			if time <= keys[i].Time then return keys[i - 1].Value:Lerp(keys[i].Value, (time - keys[i - 1].Time) / (keys[i].Time - keys[i - 1].Time)) end
		end
		return keys[#keys].Value
	end
	-- As it comes to be seen: made brighter, each part of the colour up to white, and laid on or added to what is behind it.
	local function lit(c, brightness) return Color3.new(math.min(1, c.R * brightness), math.min(1, c.G * brightness), math.min(1, c.B * brightness)) end
	local function over(c, cover, emission, ground)
		local rest = 1 - cover * (1 - emission)
		return lit(Color3.new(c.R * cover + ground.R * rest, c.G * cover + ground.G * rest, c.B * cover + ground.B * rest), 1)
	end
	local GROUNDS = { sand = Color3.fromRGB(214, 186, 146), ["the floor of the Nexus"] = Color3.fromRGB(44, 46, 50), sky = Color3.fromRGB(150, 178, 214), stone = Color3.fromRGB(132, 120, 108) }
	local COVER, EMISSION = 0.55, 0.5 -- of a trail that is new (CombatFeel; the trail's own test holds them to it)
	local SHINE = if here then require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatEffects).SHINE else { usual = { emission = 1, brightness = 6 }, own = { emission = 0.2, brightness = 1.2 } }

	-- What is wrong with the colours of a style, one line each, and what they come to.
	local function judge(style)
		local flesh = Kit.get("Player").build(1, 0.3, 100).look; flesh = flesh.palette[flesh.flesh].color
		local wrong, least, bare = {}, math.huge, math.huge
		local function must(ok, text, ...) if not ok then table.insert(wrong, string.format(text, ...)) end end
		for _, age in { 0, 0.1, 0.2, 0.35, 0.5, 0.75, 1 } do -- the trail, side by side with the usual one
			local usual, sum = at(PLAIN.trail, age), 0
			for i, stripe in style.trail do
				local c = at(stripe, age); local share = bright(c) / bright(usual); sum += share / #style.trail
				must(share > 0.7 and share < 1.35, "stripe %d at %.2f is %.2f as bright as usual", i, age, share); must(far(c, flesh) >= 30, "stripe %d at %.2f is %.0f from a wound", i, age, far(c, flesh))
			end
			must(sum > 0.85 and sum < 1.2, "the trail at %.2f is %.2f as bright as usual", age, sum)
			if age <= 0.5 then
				for name, ground in GROUNDS do
					local plain, most = over(usual, COVER * (1 - age), EMISSION, ground), 0
					for i, stripe in style.trail do
						local mine = over(at(stripe, age), COVER * (1 - age), EMISSION, ground); most = math.max(most, far(mine, plain))
						bare = math.min(bare, far(mine, ground) / far(plain, ground)); must(far(mine, ground) >= 0.8 * far(plain, ground), "stripe %d at %.2f is harder to see on %s: %.0f, usually %.0f", i, age, name, far(mine, ground), far(plain, ground))
					end
					least = math.min(least, most); must(most >= if age <= 0.35 then 25 else 15, "on %s, at %.2f, it could be a usual one: %.0f", name, age, most)
				end
			end
		end
		for _, field in { "sparks", "rays" } do
			for _, age in { 0, 0.5, 1 } do
				local c, usual = lit(at(style[field], age), SHINE.own.brightness), lit(at(PLAIN.sparks, age), SHINE.usual.brightness)
				must(bright(c) > 0.65 and bright(c) <= 1, "%s at %.1f are %.2f bright", field, age, bright(c)); must(far(c, flesh) >= 30, "%s at %.1f are %.0f from a wound", field, age, far(c, flesh))
				for name, ground in GROUNDS do local mine, plain = over(c, 0.9, SHINE.own.emission, ground), over(usual, 0.9, SHINE.usual.emission, ground); must(far(mine, plain) >= 40, "%s at %.1f could be usual ones on %s: %.0f", field, age, name, far(mine, plain)) end
			end
		end
		return wrong, string.format("its trail is at least %.0f from the usual one on every ground, and seen %.2f as well as that", least, bare)
	end

	t.test("styles: an entry has colours and nothing else, belongs to an Epic look, and is told from the usual at a glance and not harder to see", function()
		local flesh = Kit.get("Player").build(1, 0.3, 100).look; flesh = flesh.palette[flesh.flesh].color
		local notes = {}
		for id, style in Styles.all do
			local item = Catalogue.ITEMS[id]
			expect.truthy(item and item.kind == "Look" and item.tier == "Epic", id); expect.truthy(table.isfrozen(style) and table.isfrozen(style.trail), id)
			for field, value in style do
				if field == "wave" then
					for k, c in value do
						expect.equal(typeof(c), "Color3", `{id}.wave.{k}`); expect.truthy(PLAIN.wave[k], k); local share = bright(c) / bright(PLAIN.wave[k])
						expect.truthy(share > 0.85 and share < 1.35, `{id}.wave.{k} is {share} as bright`); expect.truthy(far(c, flesh) >= 30 and far(c, PLAIN.wave[k]) >= 25, `{id}.wave.{k}`)
					end
					local weapon = Weapons.all[item.weapon]; expect.equal(weapon.moves[weapon.ultimate].ultimate.kind, "Wave", `{id} has a wave`)
				elseif field == "trail" then
					expect.truthy(#value >= 1 and #value <= 3, `{id} has {#value} stripes: each is a trail to draw`); for _, stripe in value do expect.equal(typeof(stripe), "ColorSequence", id) end
				else
					expect.truthy(field == "sparks" or field == "rays", `{id} has a field "{field}"`); expect.equal(typeof(value), "ColorSequence", `{id}.{field}`)
				end
			end
			local wrong, sum = judge(style); expect.equal(#wrong, 0, `{id}: {table.concat(wrong, "; ")}`); table.insert(notes, `{id}: {sum}`)
		end
		return table.concat(notes, "; ")
	end)

	t.test("styles: colours that nobody would notice, or that hide something, are found out", function()
		local rgb, two = Color3.fromRGB, ColorSequence.new
		local good = Styles.all.Daybreak; expect.equal(#(judge(good)), 0)
		local function with(field, value, text) local style = table.clone(good); style[field] = value; local all = table.concat((judge(style)), "; "); expect.truthy(string.find(all, text, 1, true), `{field}: {text} is not among: {all}`) end
		with("trail", { two(rgb(255, 250, 236), rgb(222, 188, 112)) }, "it could be a usual one") -- the first Daybreak: pale gold beside bluish white
		with("trail", { PLAIN.trail }, "it could be a usual one"); with("trail", { two(rgb(255, 120, 40)) }, "from a wound"); with("trail", { two(rgb(60, 40, 10)) }, "as bright as usual"); with("trail", { two(rgb(170, 146, 114)) }, "harder to see on")
		with("sparks", two(rgb(255, 250, 232)), "could be usual ones"); with("rays", two(rgb(255, 250, 232)), "could be usual ones"); with("sparks", two(rgb(90, 50, 0)), "bright"); with("sparks", two(rgb(230, 80, 30)), "from a wound")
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
	local function shine(e) for name, s in SHINE do if math.abs(e.LightEmission - s.emission) < 1e-5 and math.abs(e.Brightness - s.brightness) < 1e-5 then return name end end; return nil end
	-- What was thrown since the last look, by name.
	local function thrown(S, dt) table.clear(here.emitted); S.step(dt); return table.clone(here.emitted) end

	t.test("styles: the trail is where, as wide and as long as that of every other Longsword, and only its colours are its own", function()
		local S = scene()
		local mine, usual, stripes = S.feel.tracks[1].trail, S.feel.tracks[2].trail, Styles.all.Daybreak.trail
		expect.equal(#usual, 1); expect.equal(#mine, #stripes); local b = usual[1]; expect.truthy(same(b.Color, PLAIN.trail))
		expect.equal(b.LightEmission, EMISSION); expect.near(b.Transparency.Keypoints[1].Value, 1 - COVER, 1e-6)
		local from, to = b.Attachment0.Position, b.Attachment1.Position; expect.equal(mine[1].Attachment0.Position, from, "it begins where the other does"); expect.equal(mine[#mine].Attachment1.Position, to, "and ends there")
		for i, a in mine do
			for _, field in { "Lifetime", "MinLength", "LightEmission", "LightInfluence", "Enabled" } do expect.equal(a[field], b[field], field) end
			for k, key in b.Transparency.Keypoints do expect.equal(a.Transparency.Keypoints[k].Value, key.Value) end
			expect.equal(a.Color, stripes[i]); expect.truthy(((a.Attachment1.Position - a.Attachment0.Position) - (to - from) / #mine).Magnitude < 1e-4, `as wide as the others: {a.Attachment0.Position} to {a.Attachment1.Position} of {from} to {to}`); expect.truthy(i == 1 or a.Attachment0 == mine[i - 1].Attachment1, "no gap, and none over another")
		end
		local _, reach = Weapons.reach(Weapons.all.Longsword, 0); expect.truthy(math.abs(to.Z + reach) < 1e-5, "it ends where the blade cuts")
	end)

	t.test("styles: sparks have the colours of the weapon that struck, also with a usual blow in the same frame and after it, and are as many", function()
		local S = scene()
		local function colours() local gold, usual = 0, 0; for _, e in S.all("ParticleEmitter", "sparks") do if same(e.Color, Styles.all.Daybreak.sparks) and shine(e) == "own" then gold += 1 elseif same(e.Color, PLAIN.sparks) and shine(e) == "usual" then usual += 1 end end; return gold, usual end
		local gold, usual = colours(); expect.equal(gold, 0); expect.equal(usual, 6)
		S.blow("Flesh", 1, 2); S.blow("Flesh", 2, 1); S.step(); gold, usual = colours(); expect.equal(gold, 1); expect.equal(usual, 5)
		for _ = 1, 6 do S.blow("Blocked", 2, 1) end; S.step(); gold, usual = colours(); expect.equal(gold, 0); expect.equal(usual, 6, "the usual ones are back, and shine as they did")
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

	-- For a photograph (CombatProbe "still").
	local Still, Probe = require(ReplicatedStorage.VoxelNet.Still), require(game:GetService("ServerStorage").VoxelLab.Net.Probe)
	local function value(sequence, time) -- as the engine reads one of numbers
		local keys = sequence.Keypoints
		for i = 2, #keys do
			local a, b = keys[i - 1], keys[i]; if time <= b.Time then return if b.Time <= a.Time then b.Value else a.Value + (b.Value - a.Value) * (time - a.Time) / (b.Time - a.Time) end
		end
		return keys[#keys].Value
	end

	t.test("still: a trail that is held keeps the colours of its age for as long as it lives, and shows neither what is newer nor what had gone", function()
		local color, fading, life = Styles.all.Daybreak.trail[3], NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }), 0.13
		for _, held in { 0, 0.004, 0.02, 1, 7, 15 } do
			local c, f = Still.color(color, life, held), Still.fading(fading, life, held)
			for _, keys in { c.Keypoints, f.Keypoints } do expect.equal(keys[1].Time, 0); expect.equal(keys[#keys].Time, 1); expect.truthy(#keys <= 20); for i = 2, #keys do expect.truthy(keys[i].Time >= keys[i - 1].Time) end end
			for _, age in { 0.03, 0.2, 0.35, 0.6, 0.97 } do
				local there = (held + age * life) / Still.LONG
				expect.truthy(far(at(c, there), at(color, age)) < 2, `held {held}, age {age}`); expect.near(value(f, there), value(fading, age), 0.02, `held {held}, age {age}`)
			end
			expect.near(value(f, (held + life * 1.5) / Still.LONG), 1, 1e-6, "had gone"); if held > 0.01 then expect.near(value(f, held * 0.5 / Still.LONG), 1, 1e-6, "is newer") end
		end
	end)

	t.test("still: a blow or the effect of one stands for a photograph, with every trail and every spark, and then all goes on as before", function()
		local Players, Run = game:GetService("Players"), game:GetService("RunService"); local camera = workspace.CurrentCamera; local before, stood = camera.CFrame, table.clone(here.steps)
		local S = scene(1); local said, frame, order, sent = {}, nil, nil, 0
		local signal = { Connect = function() return { Disconnect = function() end } end }
		Players.LocalPlayer = {}; Run.RenderStepped = { Connect = function(_, fn) frame = fn; return { Disconnect = function() frame = nil end } end }
		local net = Instance.new("Folder")
		local ok, why = pcall(function()
			camera.CFrame = CFrame.new(6, 6, 12)
			local silent = { OnClientEvent = signal, FireServer = function() sent += 1 end }
			require(ReplicatedStorage.VoxelNet.ProbeClient)({ Parent = net, OnClientEvent = { Connect = function(_, fn) order = fn end }, FireServer = function(_, m) table.insert(said, m) end }, {
				world = S.world, worldRemote = silent, motionRemote = silent, intentRemote = silent, helloRemote = silent, sequence = function() return 1 end,
				actions = { attack = function(move) S.world:predict(move, 0, S.now, 1) end }, feel = S.feel, waves = S.waves, roots = { S.folder },
			})
			local function play(seconds, till) -- in the time that it takes: the probe goes by the clock of this computer
				local began, last = os.clock(), os.clock()
				while os.clock() - began < seconds and not (till and till()) do
					local now = os.clock(); if now - last >= 1 / 120 then if frame then frame() end; S.step(math.min(now - last, 1 / 60)); last = now end
				end
			end
			local function taken(at_, what) table.clear(said); frame = nil; order(Probe.photograph(at_, what)); play(9, function() return #said > 0 end); expect.equal(said[1] and said[1].kind, "frozen", what); expect.truthy(said[1].at, said[1].why); return said[1].at end
			local function emitters() local n, all = 0, S.all("ParticleEmitter"); for _, e in all do if e.TimeScale == 0 then n += 1 end end; return n, #all end
			play(0.1); local trails, plain = S.feel.tracks[1].trail, S.feel.tracks[2].trail[1]; local life = trails[1].Lifetime; local n, all = emitters(); expect.equal(n, 0)

			local at_ = taken(nil, "Slash"); local move = Weapons.all.Longsword.moves.Slash; expect.truthy(at_ > move.active and at_ < 1.2, `{at_}`)
			local held = os.clock(); local handle = S.world.fighters[1].weapon.PrimaryPart; local there = handle.CFrame; expect.equal(trails[1].Enabled, true, "in the middle of it")
			n = emitters(); expect.equal(n, all, "every emitter")
			table.clear(here.emitted); S.blow("Sever", 2, 3); play(0.7); S.effects:wound({ Vector3.zero }, Vector3.xAxis, Color3.new(1, 0, 0), 1); S.effects:flash(Vector3.zero, 1); S.effects:ring(Vector3.zero, 3); expect.equal(next(here.emitted), nil, "nothing new comes into the picture"); expect.equal(handle.CFrame, there)
			for i, trail in trails do
				expect.near(trail.Lifetime, Still.LONG, 1e-4); local since = trail.Color.Keypoints[2].Time * Still.LONG; expect.near(since, os.clock() - held, 0.4, "it wanders with the time") -- one frame here takes long
				expect.truthy(far(at(trail.Color, (since + 0.2 * life) / Still.LONG), at(Styles.all.Daybreak.trail[i], 0.2)) < 2, `stripe {i}`); expect.near(value(trail.Transparency, (since + 0.5 * life) / Still.LONG), 0.725, 0.02)
			end
			order(Probe.photograph()); play(0.1)
			for i, trail in trails do expect.equal(trail.Lifetime, life); expect.equal(trail.Color, Styles.all.Daybreak.trail[i]); expect.equal(#trail.Transparency.Keypoints, 2) end
			expect.truthy(same(plain.Color, PLAIN.trail)); n = emitters(); expect.equal(n, 0); play(0.3); expect.truthy(handle.CFrame ~= there, "it goes on"); expect.truthy(next(here.emitted), "with the blow that was due")

			play(1); for _, kind in { "Clash", "Sever", "ArmorBreak", "Blocked", "Clash" } do
				local rays = if kind == "Blocked" then 0 else 8; table.clear(here.emitted); at_ = taken(nil, kind); expect.truthy(at_ >= 0.05 and at_ < 0.5, `{at_}`); expect.equal(here.emitted.rays or 0, rays, kind); local light = S.all("PointLight")[1].Brightness; play(0.15); expect.equal(S.all("PointLight")[1].Brightness, light, "its light stays as well"); expect.truthy(light > 0 or kind == "Blocked", kind); n = emitters(); expect.equal(n, all); order(Probe.photograph())
			end
			expect.truthy(taken(0.3, "Clash") >= 0.3); order(Probe.photograph()); n = emitters(); expect.equal(n, 0); expect.equal(sent, 0, "the server hears nothing of it")
		end)
		camera.CFrame = before; Players.LocalPlayer, Run.RenderStepped = nil, nil; for name in here.steps do if not stood[name] then here.steps[name] = nil end end
		if not ok then error(why, 0) end
		local studio = Run.IsStudio; Run.IsStudio = function() return false end; local went = pcall(Probe.still, nil, "Slash"); Run.IsStudio = studio; expect.equal(went, false, "only in Studio")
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
