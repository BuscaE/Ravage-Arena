--!nocheck
-- What an Epic character has besides its shape: what shines on it breathes, a thin smoke rises, and all of that ends with whatever
-- leaves the living body.
return function(t)
	local expect, here = t.expect, t.here
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Catalogue, Styles, Adorn = require(ReplicatedStorage.VoxelNet.Catalogue), require(ReplicatedStorage.VoxelNet.Styles), require(ReplicatedStorage.VoxelNet.Adorn)
	local Protocol, Kit = require(ReplicatedStorage.VoxelNet.Protocol), require(ReplicatedStorage.VoxelCore.Kit)
	local Wire = require(game:GetService("ServerStorage").UnitTest.Wire)
	local Glow = require(game:GetService("StarterPlayer").StarterPlayerScripts.CombatGlow)
	local TYRANT, NEON = "BrimstoneTyrant", Enum.Material.Neon
	local dress = Kit.get("Player", TYRANT).dress
	local function bright(c) return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B end
	local function lab(c)
		local function lin(v) return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4 end
		local function f(v) return if v > 0.008856 then v ^ (1 / 3) else 7.787 * v + 16 / 116 end
		local r, g, b = lin(c.R), lin(c.G), lin(c.B)
		local x, y, z = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505), f(0.2126 * r + 0.7152 * g + 0.0722 * b), f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089)
		return Vector3.new(116 * y - 16, 500 * (x - y), 200 * (y - z))
	end
	local function far(a, b) return (lab(a) - lab(b)).Magnitude end
	-- What Neon is on the screen, channel by channel, and the yellow of the trap signs there: as measured in Studio, see Assets/Blender/Arena/
	-- measure_wounds.py, which checks the colour of the glow itself by the same numbers.
	local function screen(c) local function on(v) return math.clamp((v * 255 * 104 - 5008) / 38 / 255, 0, 1) end; return Color3.new(on(c.R), on(c.G), on(c.B)) end
	local SIGN, FAR_NEON, FAR_SIGN = Color3.fromRGB(248, 248, 0), 40, 10
	local function alike(a, b) return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 1e-3 end
	local function shining(parent) local out = {}; for _, d in parent:GetDescendants() do if d.Name == "Ornament" and d.Material == NEON then table.insert(out, d) end end; return out end
	local function smoking(parent) local out = {}; for _, d in parent:GetDescendants() do if d:IsA("ParticleEmitter") and d.Parent.Name == "Ornament" then table.insert(out, d) end end; return out end

	t.test("glow: an entry of a character has colours and names and nothing else, and they fit the skin", function()
		local flesh = Kit.get("Player").build(1, 0.3, 100).look; flesh = flesh.palette[flesh.flesh].color; local notes = {}
		for id, entry in Styles.bodies do
			local item = Catalogue.ITEMS[id]; expect.truthy(item and item.kind == "Body" and item.tier == "Epic", id); expect.truthy(table.isfrozen(entry), id); local c = entry.cold; expect.truthy(far(c, flesh) >= 30 and bright(c) < 0.3 and math.max(c.R, c.G, c.B) - math.min(c.R, c.G, c.B) < 0.1, `{id}: what is cold is dark and grey`)
			for field, value in entry do
				if field == "cold" or field == "low" then expect.equal(typeof(value), "Color3", id)
				else
					expect.equal(field, "smoke", id); expect.truthy(table.isfrozen(value)); for k, v in value do expect.equal(typeof(v), if k == "on" then "string" elseif k == "color" then "Color3" else "nothing", `{id}.smoke.{k}`) end
					expect.truthy(far(value.color, flesh) >= 30, `{id}: smoke is no wound`); local on = 0; for _, o in Kit.get("Player", id).dress.ornaments do if o.spec.name == value.on then on += 1; expect.truthy(o.offset.UpVector.Y > 0.9, "it rises") end end; expect.equal(on, 1, `{id} has one {value.on}`)
				end
			end
			for _, o in Kit.get("Player", id).dress.ornaments do
				if o.spec.material ~= "Neon" or not entry.low then continue end
				-- on the whole way down: no wound, no sign of a trap, and at most a fifth less light
				local full = Color3.fromRGB(table.unpack(o.spec.color)); local top = screen(full); local near, sign, said = 1e9, 1e9, {}
				for k = 0, 20 do
					local c = screen(full:Lerp(entry.low, k / 20)); near = math.min(near, far(c, screen(flesh)))
					sign = math.min(sign, far(c, SIGN)); if k % 10 == 0 then table.insert(said, string.format("%.0f", far(c, SIGN))) end
					expect.truthy((c.R + c.G + c.B) / (top.R + top.G + top.B) >= 0.8 and c.R <= top.R + 1e-6 and c.G <= top.G + 1e-6 and c.B <= top.B + 1e-6, `{id}: {o.spec.name} sinks too far`)
				end
				expect.truthy(sign >= FAR_SIGN, `{id}: breathing brings {o.spec.name} within {sign} of a trap sign`)
				expect.truthy(near >= FAR_NEON, `{id}: breathing brings {o.spec.name} within {near} of a wound`); notes[id] = string.format("%s: at least %.0f from a wound; from a trap sign at its full light, in the middle and at its lowest %s", id, near, table.concat(said, ", "))
			end
		end
		local out = {}; for _, note in notes do table.insert(out, note) end; return table.concat(out, ", ")
	end)

	-- A server and one client, and bodies in this skin.
	local function session(count, latency)
		local S = Wire.session(count, {
			kit = Kit.get, pieces = true, place = function(i) return CFrame.new(0, 0, (i - 1) * 40) end,
			spawn = function(_, frame) return { kitName = "Player", skin = TYRANT, frame = frame, weapon = "Longsword" } end,
		})
		S.join("me", latency); local c = S.clients.me; for _ = 1, 8 do S.step() end; c.world.yourId = 1; return S, c
	end
	local function strike(S, f, cells, power)
		local hits = { map = {}, at = {}, order = {}, duplicates = 0 }; for _, idx in cells do hits.map[idx] = Vector3.xAxis * 20; table.insert(hits.order, idx) end
		local report = S.arena.world:cut(f.character.structure, hits, power); S.arena.listener.damaged(f, report.cells, report.velocity, 1); f.status = f.character.structure.status or f.status -- as the arena does
	end
	local function layer(f, bone, share) -- of a bone, at a share of its height
		local grid, list, low, high = f.character.structure.grid, {}, math.huge, 0
		local function each(visit) for _, idx in grid:occupied() do if buffer.readu8(grid.bone, idx) == f.character.rig.index[bone] then visit(idx, select(2, grid:coords(idx))) end end end
		each(function(_, y) low, high = math.min(low, y), math.max(high, y) end); local at = math.round(low + (high - low) * share); each(function(idx, y) if y == at then table.insert(list, idx) end end); return list
	end
	-- Goes dark: never brighter again, and dark within 0.6 s of real time, which is what a client's effects go by.
	local most = 0; for _, o in dress.ornaments do if o.spec.material == "Neon" then most = math.max(most, bright(Color3.fromRGB(table.unpack(o.spec.color)))) end end
	local function darkens(parts, step)
		local began, last = os.clock(), {}; for _, p in parts do last[p] = math.min(bright(p.Color), most) end; local waits = 0
		while os.clock() - began < 2 do
			local before = os.clock(); task.wait(0.02); if step then step() end; waits = math.max(waits, os.clock() - before); local left = 0
			for _, p in parts do if p.Material == NEON then left += 1 end; expect.truthy(bright(p.Color) <= last[p] + 1e-4, "it never lights up again"); last[p] = bright(p.Color) end
			if left == 0 then local took = os.clock() - began; expect.truthy(took <= 0.5 + 2 * waits + 0.02, `{took} s, with waits of {waits}`); for _, p in parts do expect.equal(p.Material, Enum.Material.Slate); expect.truthy(alike(p.Color, Styles.bodies[TYRANT].cold)) end; return took end
		end
		error("it still shines after two seconds", 0)
	end

	-- The limb that carries light, and where to cut so that it comes off with it.
	local ABOVE = { LeftForearm = "LeftUpperArm", RightForearm = "RightUpperArm", LeftShin = "LeftThigh", RightShin = "RightThigh" }
	local function limb() for _, o in dress.ornaments do if o.spec.material == "Neon" and ABOVE[o.spec.bone] then return ABOVE[o.spec.bone] end end; error("no limb shines", 0) end
	local LIGHTS = 0; for _, o in dress.ornaments do LIGHTS += if o.spec.material == "Neon" then 1 else 0 end

	t.test("glow: a severed arm goes dark on the drawing and is dark on the engine's piece, and the body goes on shining", function()
		local S, c = session(1, 0.02); local victim = S.fighters[1]; local f = c.world.fighters[victim.id]; local whole = #shining(f.view.model); expect.equal(whole, LIGHTS)
		strike(S, victim, layer(victim, limb(), 0.4), 255); S.step(); S.step(); S.step()
		local drawn = {}; for _, left in c.world.remains.left do for _, m in left.models do table.move(shining(m), 1, 99, #drawn + 1, drawn) end end; expect.truthy(#drawn >= 1, "its crack is on the drawing")
		local kept = shining(f.view.model); expect.truthy(#kept >= whole - 3 and #kept < whole, `{#kept} of {whole}`)
		local hung, pieces = 0, 0
		for _, piece in S.folder:GetChildren() do
			if piece:GetAttribute(Protocol.PIECE.parts) then
				pieces += 1; local _ = piece; for _, s in S.arena.world.structures do if s.view.model == piece then _ = s.view.owner end end
				local holder = Instance.new("Folder"); Adorn.piece(piece, dress, holder); hung += #holder:GetChildren(); expect.equal(#shining(holder), 0, "dark from its first frame"); expect.equal(#smoking(holder), 0)
				local cold = 0; for _, p in holder:GetChildren() do if alike(p.Color, Styles.bodies[TYRANT].cold) then cold += 1 end end; expect.truthy(cold >= 1, "what shone is cold")
			end
		end
		expect.equal(pieces, 1); expect.truthy(hung >= 1); local took = darkens(drawn); expect.equal(#shining(f.view.model), #kept, "the body lives"); S.destroy(); return string.format("%d of %d on the arm, dark after %.2f s", #drawn, whole, took)
	end)

	t.test("glow: what is struck off flies away and goes dark, and takes no smoke along", function()
		local S, c = session(1, 0); local victim = S.fighters[1]; local f = c.world.fighters[victim.id]; local whole = shining(f.view.model); expect.equal(#whole, LIGHTS); expect.equal(#smoking(f.view.model), 1); expect.equal(smoking(f.view.model)[1].Enabled, false, "not before somebody has looked whether there is room for it")
		local cells = {}; for _, o in dress.ornaments do if o.spec.material == "Neon" then table.insert(cells, o.on[1]) end end; strike(S, victim, cells, 20); S.step()
		expect.equal(#shining(f.view.model), 0, "none is left on the body"); expect.equal(#smoking(c.view), 0, "the vent is open, and nothing rises"); local loose = shining(c.view); expect.truthy(#loose >= 3, `{#loose} fly`); darkens(loose); S.destroy(); return `{#loose} of {#whole}`
	end)

	t.test("glow: with the head goes the smoke, and with life all the light", function()
		for _, case in { { "Neck", 0.5 }, { "Torso", 0.1 } } do
			local glow = Glow.new(); local S, c = session(1, 0.02); local victim = S.fighters[1]; local f = c.world.fighters[victim.id]; local model, all = f.view.model, shining(f.view.model); expect.equal(#smoking(model), 1)
			strike(S, victim, layer(victim, case[1], case[2]), 255); local effects, folds = { spare = function() return true end }, false
			for _ = 1, 30 do S.step(); glow:frame(c.world, effects, 0.1); folds = f.state.action ~= nil and f.state.action.kind == "Death"; if folds or not f.alive then break end end
			expect.equal(folds, case[1] == "Neck", "without its head it folds up first"); expect.equal(f.alive, folds)
			expect.equal(#smoking(c.view), 0, case[1]); local there = {}; for _, p in all do if p.Parent then table.insert(there, p) end end; expect.truthy(#there >= 5, `{#there} are still drawn`); darkens(there, if folds then function() glow:frame(c.world, effects, 0.1) end else nil)
			for _ = 1, 200 do S.step(); glow:frame(c.world, effects, 0.1) end; expect.equal(f.alive, false); expect.equal(#shining(c.view), 0, "for good"); S.destroy()
		end
	end)

	if not here then
		return
	end
	local scene = require(game:GetService("ServerStorage").UnitTest.Stage)(expect, here).scene
	local function near(act)
		local camera = workspace.CurrentCamera; local before = camera.CFrame; camera.CFrame = CFrame.new(6, 6, 12); local ok, why = pcall(act, camera); camera.CFrame = before; here.quality(nil); if not ok then error(why, 0) end; return why
	end

	t.test("glow: it breathes slowly and only a little, the same on everybody, whatever happens to them", function()
		return near(function()
			local S = scene(3, nil, TYRANT); local list = {}; for id = 1, 3 do list[id] = shining(S.world.fighters[id].view.model); expect.equal(#list[id], LIGHTS) end
			local full = {}; for i, o in dress.ornaments do if o.spec.material == "Neon" then full[i] = Color3.fromRGB(table.unpack(o.spec.color)) end end
			local function share(id) local least, most = 9, 0; for i, c in full do local p = S.world.fighters[id].adorn.hung[i]; if p then local s = bright(screen(p.Color)) / bright(screen(c)); least, most = math.min(least, s), math.max(most, s) end end; expect.near(least, most, 0.01, "all of it at once"); return most end
			local low, high, turns, last, falls, steepest = 9, 0, {}, share(1), nil, 0
			for i = 1, 60 * 13 do
				if i == 200 then S.blow("Flesh", 2, 1) elseif i == 300 then S.world.fighters[1].state.action = nil; S.world:predict("Slash", 0, S.now, 3) end
				S.step(); local now = share(1); expect.near(share(2), now, 1e-4, "together"); expect.near(share(3), now, 1e-4); low, high = math.min(low, now), math.max(high, now); steepest = math.max(steepest, math.abs(now - last))
				if now ~= last then local down = now < last; if falls == false and down then table.insert(turns, i / 60) end; falls = down end; last = now
			end
			expect.truthy(low >= 0.8 and low < 0.95, `down to {low}`); expect.near(high, 1, 0.01); expect.truthy(#turns >= 2, `{#turns} turns, down to {low}`); for k = 2, #turns do expect.truthy(turns[k] - turns[k - 1] >= 3, `a breath of {turns[k] - turns[k - 1]} s`); expect.near(turns[k] - turns[k - 1], 4, 0.15, "one like the other, also in a fight") end; expect.truthy(#turns >= 3, `only {#turns} breaths`); expect.truthy(steepest <= 0.02, `{steepest} at once`)
			return string.format("a breath takes %.1f s, down to %.2f, at most %.3f at once", turns[2] - turns[1], low, steepest)
		end)
	end)

	t.test("glow: the smoke is one, thin and low, and there is none far off, with low graphics, on a slow computer or from a head that this lens does not see", function()
		return near(function(camera)
			local S = scene(3, nil, TYRANT); for _ = 1, 10 do S.step() end; local f = S.world.fighters[1]; local all = smoking(S.folder); expect.equal(#all, 3, "one each"); local e = smoking(f.view.model)[1]
			expect.equal(e.Enabled, true); local size, clear = 0, 1; for _, k in e.Size.Keypoints do size = math.max(size, k.Value) end; for _, k in e.Transparency.Keypoints do clear = math.min(clear, k.Value) end
			local high = e.Speed.Max * e.Lifetime.Max + size / 2; expect.truthy(high <= 1.5, `{high} studs`); expect.truthy(clear >= 0.75, `{clear}`); expect.truthy(e.Rate * e.Lifetime.Max <= 8); expect.truthy(e.LightEmission == 0); expect.equal(e.EmissionDirection, Enum.NormalId.Top); expect.equal(e.Acceleration or Vector3.zero, Vector3.zero)
			local glow; for i, o in dress.ornaments do if o.spec.material == "Neon" then glow = glow or i end end; local full = dress.ornaments[glow].spec.color[1] / 255
			local function is(want, why) local least = 1; for _ = 1, 60 * 5 do S.step(); least = math.min(least, f.adorn.hung[glow].Color.R / full) end; expect.equal(e.Enabled, want, why); if want then expect.truthy(least < 0.95, why) else expect.near(least, 1, 0.01, why) end end
			camera.CFrame = CFrame.new(6, 6, 75); S.step(0.2); is(false, "far off"); camera.CFrame = CFrame.new(6, 6, 12); is(true, "near"); here.quality(2); S.step(0.2); is(false, "low graphics"); here.quality(nil); is(true, "as before")
			for _ = 1, 100 do S.step(1 / 20) end; expect.equal(e.Enabled, false, "a slow computer"); for _ = 1, 300 do S.step() end; expect.equal(e.Enabled, true)
			e.Parent.LocalTransparencyModifier = 1; for _ = 1, 10 do S.step() end; expect.equal(e.Enabled, false, "the lens is in the head"); e.Parent.LocalTransparencyModifier = 0; for _ = 1, 10 do S.step() end; expect.equal(e.Enabled, true)
			local plain = scene(3, nil, "IronVanguard"); for _ = 1, 10 do plain.step() end; expect.equal(#smoking(plain.folder), 0); expect.equal(next(plain.world.fighters[1].adorn.glow), nil)
			return string.format("%.2f studs high, at least %.2f clear", high, clear)
		end)
	end)

	t.test("glow: what six such bodies cost", function()
		return near(function()
			local S = scene(3, nil, TYRANT)
			for id = 4, 6 do
				local grid = Kit.get("Player").build(1, 0.3, 100)
				S.world:receive({ type = "spawn", id = id, rev = 0, kit = "Player", skin = TYRANT, resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid), supports = {}, missing = {}, alive = true, weapon = "Longsword", hand = "RightArm", time = 10, startTime = 10,
					motion = { id = id, pos = Vector3.new(6 * id, 0, 0), yaw = 0, phase = 0, walk = 0, time = 10, vel = Vector3.zero, turn = 0, air = 0 } })
			end
			S.step(); local parts, neon, smokes = 0, 0, #smoking(S.folder); for id = 1, 6 do local f = S.world.fighters[id]; for _, d in f.view.model:GetDescendants() do if d:IsA("BasePart") and d.Transparency < 1 then parts += 1; neon += if d.Material == NEON then 1 else 0 end end end
			local writes, changed = 0, {}; for id = 1, 6 do for _, p in shining(S.world.fighters[id].view.model) do changed[p] = p.Color end end
			for _ = 1, 600 do S.feel.glow:frame(S.world, S.effects, 1 / 60); for p, c in changed do if p.Color ~= c then writes += 1; changed[p] = p.Color end end end
			local began, frames = os.clock(), 60 * 60; for _ = 1, frames do S.feel.glow:frame(S.world, S.effects, 1 / 60) end; local each = (os.clock() - began) / frames
			expect.equal(smokes, 6); expect.equal(neon, 6 * LIGHTS); expect.truthy(writes / 10 <= neon * 10.5, `{writes / 10} a second`); expect.truthy(each < 0.0005, `{each * 1e6} microseconds a frame`)
			return string.format("%d parts, %d of them shine; %d emitters with at most %d particles; %.0f colours set a second; %.1f microseconds of script a frame here", parts, neon, smokes, smokes * 8, writes / 10, each * 1e6)
		end)
	end)
end
