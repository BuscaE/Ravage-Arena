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

	-- For a photograph (CombatProbe "still"). frame: seconds that this computer takes for a picture; sleepy: how much of a frame
	-- passes for the engine's effects, which go by a clock of their own.
	local Still, Probe = require(ReplicatedStorage.VoxelNet.Still), require(game:GetService("ServerStorage").VoxelLab.Net.Probe)
	local function studio(frame, act)
		local Players, Run = game:GetService("Players"), game:GetService("RunService"); local camera = workspace.CurrentCamera; local before, stood = camera.CFrame, table.clone(here.steps)
		local S = scene(1); local said, render, order, sent = {}, nil, nil, 0
		local signal = { Connect = function() return { Disconnect = function() end } end }
		Players.LocalPlayer = {}; Run.RenderStepped = { Connect = function(_, fn) render = fn; return { Disconnect = function() if render == fn then render = nil end end } end }
		local P = { S = S }
		local ok, why = pcall(function()
			camera.CFrame = CFrame.new(6, 6, 12)
			local silent = { OnClientEvent = signal, FireServer = function() sent += 1 end }
			require(ReplicatedStorage.VoxelNet.ProbeClient)({ Parent = Instance.new("Folder"), OnClientEvent = { Connect = function(_, fn) order = fn end }, FireServer = function(_, m) table.insert(said, m) end }, {
				world = S.world, worldRemote = silent, motionRemote = silent, intentRemote = silent, helloRemote = silent, sequence = function() return 1 end,
				actions = { attack = function(move) -- and the server agrees
					if S.world:predict(move, 0, S.now, 1) then local f = S.world.fighters[1]; S.world:receive({ type = "action", id = 1, time = f.startTime, startTime = f.startTime, action = table.clone(f.state.action) }) end
				end }, feel = S.feel, waves = S.waves, roots = { S.folder },
			})
			P.aged = {} -- by emitter: how old what it has thrown is by the engine's clock
			function P.play(seconds, till)
				for _ = 1, math.ceil(seconds / frame) do
					if till and till() then return end
					local paces = {}; for _, e in S.all("ParticleEmitter") do paces[e] = e.TimeScale end
					if render then render(frame) end
					S.step(frame)
					for e, pace in paces do P.aged[e] = (P.aged[e] or 0) + e.TimeScale * frame end
				end
			end
			function P.take(at_, what) table.clear(said); order(Probe.photograph(at_, what)); P.play(0.31); table.clear(P.aged); P.play(9, function() return #said > 0 end); expect.equal(said[1] and said[1].kind, "frozen", what); expect.truthy(said[1].at, said[1].why); return said[1].at end
			function P.said() return said end
			function P.go() order(Probe.photograph()) end
			function P.held() local out = {}; for _, d in S.folder:GetDescendants() do if d:IsA("Trail") and d.Name == "Held" then table.insert(out, d) end end; return out end
			P.play(0.2); act(P); expect.equal(sent, 0, "the server hears nothing of it")
		end)
		camera.CFrame = before; Players.LocalPlayer, Run.RenderStepped = nil, nil; for name in here.steps do if not stood[name] then here.steps[name] = nil end end
		if not ok then error(`{frame} s a frame: {why}`, 0) end
	end
	local FRAMES = { 1 / 30, 1 / 8 } -- a good computer, and that on which these pictures are taken
	local function places(trail) return trail.Attachment0.Position, trail.Attachment1.Position end

	t.test("still: a blow stands at its very end, the trail with the colours of its age laid down for good, on a slow computer as on a fast one", function()
		local notes, first = {}, nil
		for _, frame in FRAMES do
			studio(frame, function(P)
				local S = P.S; local stripes, life = Styles.all.Daybreak.trail, S.feel.tracks[1].trail[1].Lifetime; local move = Weapons.all.Longsword.moves.Slash
				local at_ = P.take(nil, "Slash"); local a = S.world.fighters[1].state.action; expect.truthy(at_ >= a.startup + move.active and at_ < a.startup + move.active + 2 * Still.STEP, `{at_}`); expect.equal(S.world.fighters[1].state.actionT, at_)
				local handle = S.world.fighters[1].weapon.PrimaryPart; local there = handle.CFrame
				local held, by, count = P.held(), {}, 0
				for _, trail in held do
					local color, clear = trail.Color.Keypoints, trail.Transparency.Keypoints; expect.equal(#color, 2); expect.equal(color[1].Value, color[2].Value, "whatever clock the engine goes by"); expect.near(clear[1].Value, clear[2].Value, 1e-6)
					expect.near(trail.Lifetime, 20, 1e-4); expect.equal(trail.Enabled, true)
					local age, best, which = (clear[1].Value - 0.45) / 0.55, math.huge, 0; for i, stripe in stripes do local d = far(color[1].Value, at(stripe, age)); if d < best then best, which = d, i end end
					expect.truthy(best < 1, `it has the colour of its age: {best}`); expect.truthy(age >= 0 and age <= 1); by[which] = by[which] or {}; table.insert(by[which], { age = age, trail = trail }); count += 1
				end
				expect.equal(#by, 3)
				for i, list in by do
					table.sort(list, function(x, y) return x.age < y.age end); expect.truthy(#list >= 10, `{#list} pieces`); expect.truthy(list[1].age < 0.1 and list[#list].age > 0.8, `from {list[1].age} to {list[#list].age}`)
					-- the newest ends at the blade
					local real = S.feel.tracks[1].trail[i]; local inner, outer = places(list[1].trail); expect.truthy((inner - there * real.Attachment0.Position).Magnitude < 1e-3 and (outer - there * real.Attachment1.Position).Magnitude < 1e-3, "at the blade"); expect.equal(real.Enabled, false)
				end
				local list = {}; for _, x in by[3] do table.insert(list, (select(2, places(x.trail)))) end
				if first then expect.truthy(math.abs(#list - #first) <= 1); for i = 1, math.min(#list, #first) do expect.truthy((list[i] - first[i]).Magnitude < 0.75, `piece {i}: {(list[i] - first[i]).Magnitude} studs from where a fast computer has it`) end end
				first = first or list
				-- nothing moves and nothing comes in
				table.clear(here.emitted); S.blow("Sever", 2, 3); P.play(0.5); S.effects:wound({ Vector3.zero }, Vector3.xAxis, Color3.new(1, 0, 0), 1); S.effects:flash(Vector3.zero, 1)
				expect.equal(next(here.emitted), nil, "nothing new comes into the picture"); expect.equal(handle.CFrame, there); expect.equal(#P.held(), count); for _, e in S.all("ParticleEmitter") do expect.equal(e.TimeScale, 0) end
				P.go(); expect.equal(#P.held(), 0); for _, e in S.all("ParticleEmitter") do expect.equal(e.TimeScale, 1) end
				for i, trail in S.feel.tracks[1].trail do expect.equal(trail.Lifetime, life); expect.equal(trail.Color, stripes[i]) end
				P.play(0.5); expect.truthy(handle.CFrame ~= there, "it goes on"); expect.truthy(next(here.emitted), "with the blow that was due")
				expect.near(P.take(0.35, "Slash"), 0.35, 2 * Still.STEP, "a time that is asked for"); P.go(); P.play(0.6)
				local after = P.take(0.52, "Slash") - (a.startup + move.active + 0.05); expect.truthy(after > 0.03 and after < life, `{after}`); expect.truthy(#P.held() > 5) -- it draws 0.05 s longer than it cuts (LIVE_TAIL)
				for _, trail in P.held() do local age = (trail.Transparency.Keypoints[1].Value - 0.45) / 0.55; expect.truthy(age * life > after - 2 * Still.STEP, `{age * life} s old: the blade is on its way back and draws nothing`) end; P.go()
				table.insert(notes, string.format("%.3f s a frame: %.3f s, %d pieces", frame, at_, count))
			end)
		end
		return table.concat(notes, "; ")
	end)

	t.test("still: the effect of a blow is as old as was asked, whatever a frame takes, with its rays and its light, as often as one likes", function()
		local lights = {}
		for _, frame in FRAMES do
			studio(frame, function(P)
				for _, kind in if frame < 0.1 then { "Clash" } else { "Clash", "Sever", "ArmorBreak", "Blocked", "Clash" } do
					table.clear(here.emitted); expect.equal(P.take(nil, kind), 0.05); expect.equal(here.emitted.rays or 0, if kind == "Blocked" then 0 else 8, kind)
					local rays, sparks = 0, 0
					for _, e in P.S.all("ParticleEmitter") do
						expect.equal(e.TimeScale, 0); if (P.aged[e] or 0) > 0 then expect.truthy(P.aged[e] > 0.03 and P.aged[e] < 0.0525, `{kind}: {e.Parent.Name} is {P.aged[e]} old`); rays += if e.Parent.Name == "rays" then 1 else 0; sparks += 1 end
					end
					expect.equal(rays, if kind == "Blocked" then 0 else 1); expect.truthy(sparks > 0)
					local lamp = P.S.all("PointLight")[1]; local light = if lamp.Enabled then lamp.Brightness else 0; P.play(0.5); expect.equal(if lamp.Enabled then lamp.Brightness else 0, light, "its light stays as well"); expect.equal(light > 0, kind == "Clash", kind)
					if lights[kind] then expect.near(light, lights[kind], 1e-3, "as bright on a slow computer") end; lights[kind] = light; P.go(); P.play(0.4)
				end
				P.S.world:predict("Slash", 0, P.S.now, 9); P.play(1.5); -- the last blow of one's own, of which the server has said nothing
				for _ = 1, 2 do table.clear(here.emitted); expect.equal(P.take(0.02, "Clash"), 0.02); expect.equal(here.emitted.rays, 8, "one straight after the other"); P.go() end; P.play(0.3); table.clear(here.emitted); P.S.blow("Clash", 2, 3); P.play(0.3); expect.truthy(here.emitted.sparks, "and afterwards blows shine as ever")
			end)
		end
	end)

	t.test("still: the wave of the ultimate stands in the air, with what it draws behind it", function()
		for _, frame in FRAMES do
			studio(frame, function(P)
				P.take(0.75, "AirSlash"); local flying = {}; for _, p in P.S.all("Part", "Wave") do if p.CFrame.Position.Y > -1000 then flying[p] = p.CFrame end end
				expect.truthy(next(flying), "a wave"); expect.truthy(#P.held() > 5, `{#P.held()} pieces`); P.play(1); for p, there in flying do expect.equal(p.CFrame, there) end; P.go(); P.play(0.3); for p, there in flying do expect.truthy(p.CFrame ~= there) end
			end)
		end
	end)

	t.test("still: only in Studio, and who waits for what does not come is told so", function()
		studio(2, function(P) local ok, why = pcall(P.take, nil, "Nonsense"); P.play(8); expect.equal(ok, false); expect.equal(P.said()[1].why, "it did not come to it"); expect.equal(rawget(P.S.world, "render"), nil, "and the game goes on") end)
		local Run = game:GetService("RunService"); local inside = Run.IsStudio; Run.IsStudio = function() return false end; local went = pcall(Probe.still, nil, "Slash"); Run.IsStudio = inside; expect.equal(went, false)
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
