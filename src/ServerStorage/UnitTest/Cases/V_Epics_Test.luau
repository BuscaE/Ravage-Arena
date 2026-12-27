--!nocheck
-- What PhantomEdge and Worldbreaker have besides colours: lines in the trail, images with a hood, cracks in the ground, a head
-- that opens. All of it beside the same weapon as it always is, because nothing of it may last longer, reach farther or hide more.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Styles, Weapons = require(ReplicatedStorage.VoxelNet.Styles), require(ReplicatedStorage.VoxelCore.Weapons)
	local Stage = require(game:GetService("ServerStorage").UnitTest.Stage)(expect, here)
	local scene, thrown, studio = Stage.scene, Stage.thrown, Stage.studio
	local Giant = require(ReplicatedStorage.VoxelNet.Giant)
	local Effects = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatEffects)
	local PHANTOM, WORLD = Styles.all.PhantomEdge, Styles.all.Worldbreaker

	-- With the camera near, and everything as it was afterwards.
	local function near(act)
		local camera = workspace.CurrentCamera; local before = camera.CFrame; camera.CFrame = CFrame.new(6, 6, 12)
		local ok, why = pcall(act, camera); camera.CFrame = before; here.quality(nil); table.clear(here.walls)
		if not ok then error(why, 0) end
		return why
	end
	local function floor(size, at) table.insert(here.walls, { CFrame = CFrame.new(at or Vector3.new(0, -0.5, 0)), Size = size or Vector3.new(400, 1, 400) }) end
	local function lit(S, name) local out = {}; for _, p in S.folder:GetDescendants() do if p.Name == name and p:IsA("BasePart") and p.Transparency < 1 and p.CFrame.Y > -1000 then table.insert(out, p) end end; return out end
	local function clearAt(sequence, time)
		local keys = sequence.Keypoints
		for i = 2, #keys do if time <= keys[i].Time then return keys[i - 1].Value + (keys[i].Value - keys[i - 1].Value) * (time - keys[i - 1].Time) / (keys[i].Time - keys[i - 1].Time) end end
		return keys[#keys].Value
	end

	t.test("epics: the lines of a trail lie where the usual trail lies, live as long, and are each of its own width and clearness", function()
		local notes = {}
		for id, style in { PhantomEdge = PHANTOM, Worldbreaker = WORLD } do
			local S = scene(3, id); local mine, usual = S.feel.tracks[1].trail, S.feel.tracks[2].trail; expect.equal(#usual, 1); expect.equal(#mine, #style.trail)
			local b = usual[1]; local from, to = b.Attachment0.Position, b.Attachment1.Position; expect.equal(mine[1].Attachment0.Position, from); expect.equal(mine[#mine].Attachment1.Position, to)
			expect.equal(b.LightEmission, 0.5); expect.near(b.Transparency.Keypoints[1].Value, 0.45, 1e-6)
			for i, a in mine do
				for _, field in { "Lifetime", "MinLength", "LightInfluence", "Enabled" } do expect.equal(a[field], b[field], field) end
				expect.near(a.LightEmission, 0.2, 1e-6); expect.equal(a.Color, style.trail[i]); expect.equal(a.Transparency, style.lines[i].clear)
				expect.near((a.Attachment1.Position - a.Attachment0.Position).Magnitude, (to - from).Magnitude * style.lines[i].width, 1e-4); expect.truthy(i == 1 or a.Attachment0 == mine[i - 1].Attachment1)
			end
			table.insert(notes, string.format("%s: its tip is %.2f studs wide", id, (to - from).Magnitude * style.lines[#mine].width))
		end
		return table.concat(notes, "; ")
	end)

	t.test("epics: the lines of PhantomEdge stay and then go out at once, next to nothing is between them; Worldbreaker draws little, and that at its rim", function()
		for _, i in { 1, 3 } do
			local clear = PHANTOM.lines[i].clear; expect.truthy(1 - clearAt(clear, 0.6) >= 0.85 * (1 - clearAt(clear, 0)), "it stands"); expect.near(clearAt(clear, 0.85), 1, 1e-6, "and is out"); expect.truthy(PHANTOM.lines[i].width <= 0.15, "thin")
		end
		expect.truthy(1 - clearAt(PHANTOM.lines[2].clear, 0) <= 0.2)
		for k = 0, 20 do
			local age = k / 20
			local all = 0; for _, line in WORLD.lines do all += line.width * (1 - clearAt(line.clear, age)) end
			expect.truthy(all <= 0.65 * 0.55 * (1 - age) + 1e-6, `at {age} it covers {all}`)
		end
		expect.truthy(1 - clearAt(WORLD.lines[3].clear, 0) >= 3 * (1 - clearAt(WORLD.lines[1].clear, 0)), "the rim")
	end)

	t.test("epics: where two blades meet PhantomEdge has no fire, a parry looks like every parry, and the next flash is the usual one", function()
		return near(function()
			local S = scene(3, "PhantomEdge"); local lamp = S.all("PointLight")[1]
			local function flash(kind, by, on)
				local before = {}; for _, e in S.all("ParticleEmitter", "flash") do before[e] = true end
				S.blow(kind, by, on); local pool = S.effects.pools.flash; local e = pool.points[pool.next].emitter; local out = thrown(S); expect.equal(out.flash, 1, kind)
				return { color = e.Color.Keypoints[1].Value, size = e.Size.Keypoints[1].Value, life = e.Lifetime.Max, clear = e.Transparency.Keypoints[1].Value, emission = e.LightEmission, lamp = lamp.Color, power = lamp.Brightness, reach = lamp.Range }
			end
			local usual = flash("Clash", 2, 3)
			for _, pair in { { 1, 2 }, { 2, 1 } } do
				local mine = flash("Clash", pair[1], pair[2]); expect.equal(mine.color, PHANTOM.flash); expect.equal(mine.lamp, PHANTOM.flash); expect.truthy(mine.emission < 0.5 and mine.clear > 0.2, "it is laid on"); expect.near(mine.reach, usual.reach / 2, 1e-6, "or the whole ground is violet")
				for _, field in { "size", "life", "power" } do expect.near(mine[field], usual[field], 1e-6, field) end
			end
			for _, kind in { "Clash", "Parried", "Ultimate" } do
				local plain, own = flash(kind, 2, 3), flash(kind, 1, 2); if kind == "Clash" then for k, v in usual do expect.equal(plain[k], v, k) end end
				expect.equal(own.color == plain.color, kind == "Parried", kind); expect.near(own.size, plain.size, 1e-6)
			end
			local Daybreak = scene(3); Daybreak.blow("Clash", 1, 2); Daybreak.step(); expect.equal(Daybreak.all("PointLight")[1].Color, usual.lamp, "Daybreak has the usual one")
		end)
	end)

	-- One dash of fighter `id`, looked at from the third: for every step the images there are.
	local function dash(S, id, change)
		local move = Weapons.all.Katana.moves.FlashDash; local f = S.world.fighters[id]; if change then change(f) end
		local start, out = S.now, {}
		S.world:receive({ type = "action", id = id, time = start, startTime = start, action = { kind = "Attack", move = "FlashDash", weapon = "Katana", limb = "RightArm", startup = move.startup, pitch = 0, id = 77 } })
		for i = 1, 80 do
			local since = i / 60; local u = math.clamp((since - move.startup) / move.active, 0, 1)
			S.world:motion({ seq = math.floor(S.now * 60 + 0.5), time = S.now, records = { { id = id, pos = Vector3.new(6 * id, 0, -move.ultimate.distance * u), yaw = 0, phase = 0, walk = 0, time = S.now, vel = Vector3.zero, turn = 0, air = 0 } } }, S.now)
			S.step(); local images = {}
			for n, ghost in S.waves.ghosts do if S.now - ghost.born < 0.32 then local parts = {}; for k, p in ghost.parts do if p.CFrame.Y > -1000 then table.insert(parts, { k = k, at = p.CFrame, size = p.Size, clear = p.Transparency, color = p.Color, shape = p.Shape }) end end; images[n] = { age = S.now - ghost.born, parts = parts } end end
			out[i] = images
		end
		return out
	end

	t.test("epics: the images of PhantomEdge wear a pointed hood, go out from the feet upwards, and are gone when the usual ones are", function()
		return near(function()
			local S = scene(3, "PhantomEdge"); local mine, usual = dash(S, 1), dash(S, 2); local f = S.world.fighters[1]
			local seen, longest, plainest = 0, 0, 0
			for i, images in usual do for _, image in images do plainest = math.max(plainest, image.age); for _, p in image.parts do expect.equal(p.color, Styles.PLAIN.wave.ends); expect.equal(p.shape, Enum.PartType.Block); expect.near(p.clear, 0.45 + 0.55 * image.age / 0.32, 1e-4) end end end
			for i, images in mine do
				for _, image in images do
					longest = math.max(longest, image.age); seen += 1; local hood, body, high = {}, {}, -math.huge
					for _, p in image.parts do
						expect.truthy(p.clear >= 0.45 + 0.55 * image.age / 0.32 - 1e-4, "never more to be seen than a usual one")
						if p.shape == Enum.PartType.Wedge then table.insert(hood, p) else table.insert(body, p); high = math.max(high, p.at.Y) end
					end
					expect.equal(#hood, 2); expect.equal(#body, 16); table.sort(body, function(a, b) return a.at.Y < b.at.Y end)
					local head = body[#body]; expect.equal(head.color, PHANTOM.ghost.hood); expect.equal(body[1].color, PHANTOM.ghost.body); expect.equal(hood[1].color, PHANTOM.ghost.hood)
					for k = 2, #body do expect.truthy(body[k].clear <= body[k - 1].clear + 1e-6, `from the feet upwards: {body[k - 1].at.Y} {body[k - 1].clear}, {body[k].at.Y} {body[k].clear}`) end; expect.truthy(hood[1].clear <= head.clear + 1e-6, `the hood stays longest: {hood[1].clear}, {head.clear}`)
					if image.age > 0.2 then expect.equal(body[1].clear, 1, "the feet have gone"); expect.truthy(hood[1].clear < 1, "the hood has not") end
					for _, w in hood do
						expect.truthy(w.at.Y > head.at.Y + head.size.Y / 2, "on top of the head"); expect.truthy((w.at.Position - head.at.Position).Magnitude < 1.6, "at it")
						local back, foot = w.at * Vector3.new(0, w.size.Y / 2, w.size.Z / 2), w.at * Vector3.new(0, -w.size.Y / 2, -w.size.Z / 2); expect.truthy(back.Y > foot.Y + 0.5, "it rises to a ridge"); w.ridge, w.foot = back, foot
					end
					expect.truthy((hood[1].ridge - hood[2].ridge).Magnitude < 1e-3, "one ridge"); expect.truthy((hood[1].foot - hood[2].foot).Magnitude > head.size.X, "as wide as the head")
					expect.truthy(hood[1].ridge.Y - f.state.frame.Y < f.grid.sy * f.grid.voxelSize + 1.4, "no giant")
				end
			end
			expect.truthy(seen > 20); expect.near(longest, plainest, 1 / 50, "as long"); return `{seen} images looked at, the oldest {longest} s, usually {plainest}`
		end)
	end)

	t.test("epics: an image without a head has no hood, and whoever dashes next has the usual one", function()
		return near(function()
			local S = scene(3, "PhantomEdge")
			local images = dash(S, 1, function(f) local head = f.rig.index.Head; expect.truthy(head); for _, idx in f.grid:occupied() do if buffer.readu8(f.grid.bone, idx) == head then f.grid:damage(idx, 1e6) end end end)
			local n = 0; for _, list in images do for _, image in list do n += 1; for _, p in image.parts do expect.equal(p.shape, Enum.PartType.Block); expect.equal(p.color, PHANTOM.ghost.body) end end end; expect.truthy(n > 0)
			S = scene(3, "PhantomEdge"); dash(S, 1); for _, list in dash(S, 2) do for _, image in list do expect.equal(#image.parts, 16); for _, p in image.parts do expect.equal(p.color, Styles.PLAIN.wave.ends); expect.equal(p.shape, Enum.PartType.Block) end end end
		end)
	end)

	t.test("epics: where Titan comes down the ground cracks in green, flat, well inside the quake, no longer than the ring, which is the same as ever", function()
		return near(function(camera)
			floor(); local S = scene(3, "Worldbreaker"); local at = Vector3.new(6, 0, -6); local quake = Weapons.all.Hammer.moves.Titan.quake
			local function ring() for _, e in S.all("ParticleEmitter", "ring") do if e.Orientation == Enum.ParticleOrientation.VelocityPerpendicular then return e.Color.Keypoints[1].Value, e.Size.Keypoints[2].Value, e.Lifetime.Max end end; return nil end
			S.blow("Quake", 2, nil, { point = at, direction = Vector3.yAxis, power = 0.8 }); local usual = thrown(S); expect.equal(#lit(S, "Crack"), 0, "a usual hammer"); local color, size, life = ring()
			S.blow("Quake", 1, nil, { point = at, direction = Vector3.yAxis, power = 0.8 }); local mine = thrown(S); for _, name in { "ring", "dust" } do expect.equal(mine[name], usual[name], name) end
			local c, z, l = ring(); expect.equal(c, color); expect.equal(z, size); expect.equal(l, life); expect.near(Effects.CRACKED, life, 1e-3)
			local cracks = lit(S, "Crack"); expect.equal(#cracks, 12); local area, widest = 0, 0
			for _, p in cracks do
				expect.truthy(p.Color == WORLD.ground.middle or p.Color == WORLD.ground.ends); expect.equal(p.Material, Enum.Material.Neon); expect.truthy(not p.CanCollide and not p.CanQuery and not p.CanTouch and p.Anchored and not p.CastShadow)
				expect.truthy(p.CFrame.UpVector.Y > 0.999 and p.CFrame.Y + p.Size.Y / 2 < 0.08, "flat on the ground"); area += p.Size.X * p.Size.Z
				for _, side in { -1, 1 } do widest = math.max(widest, (p.CFrame * Vector3.new(0, 0, side * p.Size.Z / 2) - at).Magnitude) end
			end
			expect.truthy(widest <= 0.65 * quake.radius and widest > 2.5, `{widest} studs`); expect.truthy(area <= 0.1 * math.pi * widest ^ 2, `{area} square studs`)
			local last, steps = 0, 0; while #lit(S, "Crack") > 0 and steps < 60 do for _, p in lit(S, "Crack") do expect.truthy(p.Transparency >= last - 1e-6) end; last = lit(S, "Crack")[1].Transparency; S.step(); steps += 1 end
			expect.truthy(steps / 60 <= life + 1 / 60 and steps / 60 > 0.3, `{steps / 60} s`)
			-- far off, on a slow computer, with low graphics: none
			local function count() S.blow("Quake", 1, nil, { point = at, direction = Vector3.yAxis, power = 0.8 }); S.step(); local n = #lit(S, "Crack"); for _ = 1, 40 do S.step() end; return n end
			expect.equal(count(), 12); here.quality(1); expect.equal(count(), 0); here.quality(nil); camera.CFrame = CFrame.new(6, 6, 70); expect.equal(count(), 0); camera.CFrame = CFrame.new(6, 6, 12); expect.equal(count(), 12)
			for _ = 1, 100 do S.step(1 / 20) end; S.blow("Quake", 1, nil, { point = at, direction = Vector3.yAxis, power = 0.8 }); S.step(1 / 20); expect.equal(#lit(S, "Crack"), 0)
			-- at an edge: none in the air
			S = scene(3, "Worldbreaker"); table.clear(here.walls); floor(Vector3.new(400, 1, 200), Vector3.new(0, -0.5, 94)); S.blow("Quake", 1, nil, { point = at, direction = Vector3.yAxis, power = 0.8 }); S.step()
			local left = lit(S, "Crack"); expect.truthy(#left > 2 and #left < 10, `{#left}`); for _, p in left do expect.truthy(p.CFrame.Z >= -6, "over nothing") end
			table.clear(here.walls); floor(nil, Vector3.new(0, -3.5, 0)); for _ = 1, 40 do S.step() end; expect.equal(#lit(S, "Crack"), 0); S.blow("Quake", 1, nil, { point = at, direction = Vector3.yAxis, power = 0.8 }); S.step(); expect.equal(#lit(S, "Crack"), 0, "the ground is three studs lower")
			floor(nil, Vector3.new(0, 0.2, 0)); S.blow("Quake", 1, nil, { point = at, direction = Vector3.yAxis, power = 0.8 }); S.step(); expect.equal(#lit(S, "Crack"), 0, "on what lies there, over the ground")
			return string.format("%.1f studs, %.1f of %.0f square studs", widest, area, math.pi * widest ^ 2)
		end)
	end)

	-- One blow of fighter `id`: the greatest number of cracks at a time, where they began, and how often that was.
	local function strike(S, id, name, air, pitch)
		local move, start = Weapons.all.Hammer.moves[name], S.now; local most, first, times, had, head = 0, nil, 0, false, nil
		S.world:receive({ type = "action", id = id, time = start, startTime = start, action = { kind = "Attack", move = name, weapon = "Hammer", limb = "RightArm", startup = move.startup, pitch = math.rad(pitch or 0), id = 78 } })
		for i = 1, 100 do
			S.world:motion({ seq = math.floor(S.now * 60 + 0.5), time = S.now, records = { { id = id, pos = Vector3.new(6 * id, 0, 0), yaw = 0, phase = 0, walk = 0, time = S.now, vel = Vector3.zero, turn = 0, air = air or 0 } } }, S.now); S.step()
			local cracks = lit(S, "Crack"); most = math.max(most, #cracks)
			if #cracks > 0 and not had then times += 1; first = i / 60; local f = S.world.fighters[id]; head = (f.weapon.PrimaryPart.CFrame * Giant.boxes(Weapons.all.Hammer.boxes, f.scale, f.shaft)[1].offset).Position; expect.truthy(head.Y < 1.5 * f.scale, `its head is still {head.Y} studs up`); for _, p in cracks do local away = (p.CFrame.Position - head) * Vector3.new(1, 0, 1); expect.truthy(away.Magnitude + p.Size.Z / 2 < if f.scale > 1 then 5 else 1.5, `{away.Magnitude} studs from a head {f.scale} times its size`) end end
			had = #cracks > 0
		end
		return most, first, times
	end

	t.test("epics: an ordinary blow of Worldbreaker cracks the ground once, small, where its head comes down, and only when it does", function()
		return near(function()
			floor(); local S = scene(3, "Worldbreaker"); local notes = {}
			local move = Weapons.all.Hammer.moves.Smash
			for _, pitch in { 0, 35, -45 } do
				local most, first, times = strike(S, 1, "Smash", 0, pitch); expect.equal(most, 12, `{pitch}`); expect.equal(times, 1, "once"); expect.truthy(first > move.startup and first <= move.startup + move.active + 0.15 + 1 / 60, `{pitch}: {first}`); table.insert(notes, string.format("aimed %d: after %.2f s", pitch, first))
			end
			for _, pitch in { 0, -20, -45 } do expect.equal((strike(S, 1, "Swing", 0, pitch)), 0, `a swing does not come down, it goes over the ground: {pitch}`) end
			expect.equal((strike(S, 2, "Smash")), 0, "a usual hammer"); expect.equal((strike(S, 1, "Smash", 1)), 0, "in the air")
			local _, _, again = strike(S, 1, "Smash"); expect.equal(again, 1)
			S.world:receive({ type = "grown", stamp = 0, id = 1, growth = { startTime = S.now - 0.4, weapon = "Hammer", move = "Titan" } }); S.step(); expect.truthy(S.world.fighters[1].scale > 5, `{S.world.fighters[1].scale} times its size`)
			local most, _, times = strike(S, 1, "Smash"); expect.equal(most, 12, "a giant's"); expect.equal(times, 1); return table.concat(notes, ", ")
		end)
	end)

	t.test("epics: the plates of a giant Worldbreaker open inside its own outline, what hits stays as it is, and nothing is reckoned between two sizes", function()
		local Giant, WeaponModel = require(ReplicatedStorage.VoxelNet.Giant), require(ReplicatedStorage.VoxelCore.WeaponModel); local hammer = Weapons.all.Hammer; local what = hammer.moves.Titan.ultimate
		local function welds(model) local out = {}; for _, d in model:GetDescendants() do if d:IsA("Weld") then table.insert(out, d) end end; return out end
		local function extent(list, scale) local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
			for _, w in list do local r, s = w.C0.Rotation, w.Part1.Size / 2; local half = Vector3.new(math.abs(r.RightVector.X) * s.X + math.abs(r.UpVector.X) * s.Y + math.abs(r.LookVector.X) * s.Z, math.abs(r.RightVector.Y) * s.X + math.abs(r.UpVector.Y) * s.Y + math.abs(r.LookVector.Y) * s.Z, math.abs(r.RightVector.Z) * s.X + math.abs(r.UpVector.Z) * s.Y + math.abs(r.LookVector.Z) * s.Z); low, high = low:Min((w.C0.Position - half) / scale), high:Max((w.C0.Position + half) / scale) end
			return low, high
		end
		local specs = WeaponModel.specs("Hammer", "Worldbreaker"); local model = WeaponModel.build("Hammer", nil, "Worldbreaker"); local all = welds(model); expect.equal(#all, #specs)
		local before = {}; for i, w in all do before[i] = { w.C0, w.Part1.Size } end
		local giant = Giant.new(model, "Hammer"); local moved = {}
		for _, grown in { 0.3, 1 } do
			local scale, shaft = Weapons.scale(what, grown), Weapons.shaft(what, grown); giant:set(scale, shaft); moved = {}
			local plates, rest, heads = {}, {}, {}
			for i, w in all do
				local at, was = w.C0.Position / scale, before[i][1].Position; local plate = string.match(specs[i].name, "^Plate") ~= nil
				if plate then
					expect.truthy((at - was).Magnitude <= 0.0601 and (at - was).Magnitude > if grown == 1 then 0.0599 else 0.02, `{specs[i].name}: {(at - was).Magnitude}`); expect.near(at.Y, was.Y, 1e-4, "no higher"); expect.truthy((at - was):Dot(was - WORLD.giant.middle) > 0, "outwards"); table.insert(plates, w); moved[specs[i].name] = true
				elseif -was.Z >= giant.neck then expect.truthy((at - was).Magnitude < 1e-4, specs[i].name); table.insert(rest, w) end
				if -was.Z >= giant.neck then expect.truthy((w.Part1.Size / scale - before[i][2]).Magnitude < 1e-4); table.insert(heads, w) end
			end
			expect.equal(#plates, 5); local pl, ph = extent(plates, scale); local rl, rh = extent(rest, scale); expect.truthy(pl.X >= rl.X and ph.X <= rh.X, `{pl.X}..{ph.X} of {rl.X}..{rh.X}`); expect.truthy(pl.Z >= rl.Z + 0.3, `its far end is {rl.Z}, that of the plates {pl.Z}`); expect.truthy(ph.Z <= rh.Z + 0.06, "towards the haft")
			for i, box in Giant.boxes(hammer.boxes, scale, shaft) do local plain = require(game:GetService("ServerStorage").VoxelLab.Ultimates).scaled(hammer.boxes, scale, shaft)[i]; expect.truthy((box.size - plain.size).Magnitude < 1e-6 and (box.offset.Position - plain.offset.Position).Magnitude < 1e-6) end
		end
		giant:set(1, 1); for i, w in all do expect.truthy((w.C0.Position - before[i][1].Position).Magnitude < 1e-4 and (w.Part1.Size - before[i][2]).Magnitude < 1e-4, "closed again") end
		-- a usual hammer and another look open nothing
		for _, look in { "none", "Stonecrusher" } do
			local other = WeaponModel.build("Hammer", nil, if look == "none" then nil else look); local list = welds(other); local was = {}; for i, w in list do was[i] = w.C0.Position end
			local g = Giant.new(other, "Hammer"); g:set(12, 3); for i, w in list do if -was[i].Z >= g.neck then expect.truthy((w.C0.Position / 12 - was[i]).Magnitude < 1e-4, look) end end
		end
	end)

	t.test("epics: while a hammer grows it draws no trail; the trail of a giant's blow ends where its head does, in every frame, on both screens", function()
		return near(function()
			local titan, notes = Weapons.all.Hammer.moves.Titan, {}
			for _, own in { false, true } do
				local S = scene(if own then 1 else 3, "Worldbreaker"); local world = S.world
				local function act(id, name)
					local move, start = Weapons.all.Hammer.moves[name], S.now; local action = { kind = "Attack", move = name, weapon = "Hammer", limb = "RightArm", startup = move.startup, pitch = 0, id = 78 }
					if own then expect.truthy(world:predict(name, 0, S.now, id)); local f = world.fighters[id]; start, action = f.startTime, table.clone(f.state.action) end
					world:receive({ type = "action", id = id, time = start, startTime = start, action = action })
					if name == "Titan" then world:receive({ type = "grown", stamp = 0, id = id, growth = { startTime = start + move.startup, weapon = "Hammer", move = name } }) end
				end
				-- how often a trail was drawn, and how far its end was from that of the head at most
				local function draws(id, name)
					act(id, name); local f = world.fighters[id]; local lit_, off, large = 0, 0, 0
					for _ = 1, 66 do
						S.step(); local handle, last, on = f.weapon.PrimaryPart, 0, false; for _, trail in S.feel.tracks[id].trail do on = on or trail.Enabled; last = math.min(last, trail.Attachment1.Position.Z) end
						if on then local head = Giant.boxes(Weapons.all.Hammer.boxes, f.scale, f.shaft)[1]; lit_ += 1; off = math.max(off, math.abs(last - (head.offset.Position.Z - head.size.Z / 2))); large = math.max(large, f.scale); expect.equal(handle, S.feel.tracks[id].trail[1].Parent) end
					end
					return lit_, off, large
				end
				for _, id in if own then { 1 } else { 1, 2 } do
					expect.equal((draws(id, "Titan")), 0, `the hammer of {id} is only held up`); expect.truthy(world.fighters[id].scale > 9, `{world.fighters[id].scale}`)
					local seen, off, large = draws(id, "Smash"); expect.truthy(seen >= 12, `{seen} frames`); expect.truthy(off < 1e-3, `{off} studs beside its head`); expect.truthy(large > 9); table.insert(notes, `{seen} frames`)
				end
			end
			return `{titan.id}: none; Smash with the giant hammer: {table.concat(notes, ", ")}`
		end)
	end)

	t.test("still: a giant hammer in the middle of Smash stands before the camera with its plates open", function()
		return near(function()
			local note
			studio(1 / 8, function(P)
				local world = P.S.world; local f = world.fighters[1]; world:receive({ type = "grown", stamp = 0, id = 1, growth = { startTime = P.S.now - 0.4, weapon = "Hammer", move = "Titan" } })
				P.take(0.72, "Smash"); local head = f.state.frame:PointToObjectSpace((f.weapon.PrimaryPart.CFrame * Giant.boxes(Weapons.all.Hammer.boxes, f.scale, f.shaft)[1].offset).Position)
				expect.near(f.scale, 10, 0.01); expect.truthy(head.Y > 15 and head.Z < -15 and math.abs(head.X) < 3, `{head}`); expect.truthy(#P.held() > 5); note = string.format("%.0f studs ahead, %.0f up", -head.Z, head.Y); P.go()
			end, "Worldbreaker")
			return note
		end)
	end)

	t.test("still: an effect stands beside the head and above the shoulder, a quake on the ground beside the feet, with its cracks", function()
		return near(function()
			floor()
			for _, look in { "PhantomEdge", "Worldbreaker" } do
				studio(1 / 8, function(P)
					local S = P.S; local own = S.world.fighters[1]
					local function where(name) local pool = S.effects.pools[name]; local last = pool.points[(pool.next - 2) % #pool.points + 1]; return own.state.frame:PointToObjectSpace(last.at.CFrame.Position) end
					P.take(nil, "Clash"); local at = where("rays"); local shoulder = 0; for _, name in { "RightUpperArm", "LeftUpperArm", "RightArm" } do local bone = own.rig.index[name]; if bone then shoulder = math.max(shoulder, own.rig.bones[bone].pivot.Y) end end
					expect.truthy(at.X >= 1 and at.Z < -2, `{at}`); expect.truthy(shoulder > 2 and at.Y >= shoulder, `{at.Y}, the shoulder is at {shoulder}`); expect.equal(where("sparks"), at); P.go(); P.play(0.4)
					if look == "Worldbreaker" then
						P.take(nil, "Quake"); at = where("ring"); expect.near(at.Y, 0, 1e-3); expect.truthy(at.X >= 3 and at.Z < -3, `{at}`)
						local cracks = lit(S, "Crack"); expect.equal(#cracks, 12); local clear = cracks[1].Transparency; expect.near(clear, (0.05 / Effects.CRACKED) ^ 2, 0.02); P.play(1); expect.equal(#lit(S, "Crack"), 12, "they stand"); expect.equal(cracks[1].Transparency, clear); P.go(); P.play(0.6); expect.equal(#lit(S, "Crack"), 0)
						P.take(nil, "Smash"); expect.equal(#lit(S, "Crack"), 12, "also at the end of a blow"); expect.truthy(#P.held() > 5); P.go()
					else
						P.take(nil, "Kesa"); expect.truthy(#P.held() > 5); P.go()
						P.play(1); local dash_ = Weapons.all.Katana.moves.FlashDash; P.take(dash_.startup + dash_.active, "FlashDash"); local images = lit(S, "Image"); expect.truthy(#images >= 8, `{#images} parts of images`); local wedges, was = 0, {}
						for _, p in images do wedges += if p.Shape == Enum.PartType.Wedge then 1 else 0; was[p] = p.Transparency end; expect.truthy(wedges >= 2, "with a hood"); P.play(1); for p, clear in was do expect.equal(p.Transparency, clear, "it stands") end; P.go()
					end
				end, look)
			end
		end)
	end)
end
