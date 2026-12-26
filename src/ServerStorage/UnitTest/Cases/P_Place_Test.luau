-- The arena as a place: what it is made of, that there is room for everybody it is made for, its gates, its barricades, and
-- that the light is given back.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local GateMotion = require(game:GetService("ReplicatedStorage").VoxelNet.GateMotion)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Feedback = require(game:GetService("ReplicatedStorage").VoxelNet.Feedback)
	local ArenaLight = require(Lab.ArenaLight)
	local ArenaPlace = require(Lab.ArenaPlace)
	local ArenaPlan = require(Lab.ArenaPlan)
	local Places = require(Lab.Encounters.Places)
	local Kit = require(Core.Kit)
	local expect = t.expect
	local CENTER = CFrame.new(300, 40, -200) * CFrame.Angles(0, 0.3, 0) -- anywhere, and turned
	local DT = 1 / 60
	local giant = require(Core.Kits.Colossus)
	local WIDE, HIGH = giant.size[1] * giant.voxel, giant.size[2] * giant.voxel -- of the Colossus

	local function with(run, center)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local place = ArenaPlace.build(center or CENTER, folder, { light = false })
		local ok, result = pcall(run, place, folder)
		place:clear()
		local left = #folder:GetDescendants()
		folder:Destroy()
		if not ok then error(result, 0) end
		expect.equal(left, 0, "clear leaves something behind")
		return result
	end
	local function parts(root)
		local list = {}
		for _, d in root:GetDescendants() do if d:IsA("BasePart") then table.insert(list, d) end end
		return list
	end
	-- Lowest and highest corner of a part, seen from a frame.
	local function span(part, from)
		local cf, s = from:ToObjectSpace(part.CFrame), part.Size / 2
		local r, u, l = cf.RightVector * s.X, cf.UpVector * s.Y, cf.LookVector * s.Z
		local half = Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
		return cf.Position - half, cf.Position + half
	end
	local function body(at, kit, action)
		return { status = { alive = true }, character = { now = { frame = CFrame.new(at), action = action }, kit = kit or { radius = 1.1, weight = 1 } } }
	end
	local function barricade(place) -- the first one, and a point in front of it
		for _, s in place.solids do if s.breaks then return s end end
		error("no barricade stands")
	end
	local function standing(place) local n = 0; for _, s in place.solids do if s.breaks then n += 1 end end; return n end

	t.test("place: few parts, all anchored; what does not collide does not stop a ray either", function()
		return with(function(place, folder)
			local list, solid = parts(folder), 0
			for _, p in list do
				if not p.Anchored then error(`{p.Name} is loose`) end
				if p.CanQuery ~= p.CanCollide or p.CanTouch then error(`{p.Name}: rays and feet disagree`) end
				if p.CanCollide then
					solid += 1
					if p.ClassName ~= "Part" then error(`{p.Name} collides and is no plain part`) end
				end
			end
			expect.truthy(#list <= 1200, `{#list} parts`)
			expect.truthy(folder:FindFirstChild("Floor"), "the ground is directly in the folder")
			local _, top = span(folder.Floor, CENTER)
			expect.near(top.Y, 0, 1e-3)
			return `{#list} parts, {solid} of them solid`
		end)
	end)

	t.test("place: from every gate to the middle the way is clear for the Colossus, and level", function()
		with(function(place, folder)
			local wide, high = WIDE / 2, HIGH
			expect.truthy(ArenaPlan.PATH * 2 >= 2 * Kit.get("Colossus").radius + 1.5, "room for its legs")
			expect.equal(#place.gates, 4)
			for i, g in place.gates do
				for _, p in parts(folder) do
					local low, up = span(p, g.frame)
					if p.CanCollide and p.Name ~= "Bar" and up.Y > 0.1 and low.Y < high and low.X < wide and up.X > -wide and low.Z < ArenaPlan.DEEP + ArenaPlan.CHAMBER.Z - 1 and up.Z > -ArenaPlan.INSIDE then
						error(`{p.Name} stands in the way from gate {i}`)
					end
					if p.Transparency < 1 and up.Y > 0.15 and up.Y < 0.5 and math.abs((low.X + up.X) / 2) < wide and up.Z > -ArenaPlan.INSIDE and low.Z < 0 then error(`{p.Name} is a step`) end
				end
			end
		end)
	end)

	t.test("place: a giant gets round behind every pillar, a man between any two things", function()
		return with(function(place)
			local narrowest, behind = math.huge, math.huge
			for i, a in place.solids do
				local out = ((a.position - CENTER.Position) * Vector3.new(1, 0, 1)).Magnitude
				expect.truthy(out > 12, "the middle is empty")
				if a.top then
					behind = math.min(behind, ArenaPlan.INSIDE - out - a.radius)
					expect.near((a.top.Position - a.position).Y, a.height, 1e-3)
				end
				for j = i + 1, #place.solids do
					narrowest = math.min(narrowest, (a.position - place.solids[j].position).Magnitude - a.radius - place.solids[j].radius)
				end
			end
			expect.truthy(behind >= WIDE, `{behind} studs behind a pillar`)
			expect.truthy(narrowest >= 3, `{narrowest} studs between two things`)
			return string.format("%.1f studs behind a pillar, %.1f at the narrowest", behind, narrowest)
		end)
	end)

	t.test("place: players begin far from every gate, apart from each other and from what stands about", function()
		return with(function(place, folder)
			local least = math.huge
			expect.equal(#place.starts, 8)
			for i, s in place.starts do
				for _, g in place.gates do least = math.min(least, (g.frame.Position - s.Position).Magnitude) end
				for j = i + 1, #place.starts do expect.truthy((s.Position - place.starts[j].Position).Magnitude >= 6, "two starts too close") end
				for _, o in place.solids do expect.truthy((s.Position - o.position).Magnitude > o.radius + 2, "a start in something") end
			end
			expect.truthy(least >= 25, `{least} studs`)
			local starts, places = 0, {}
			for _, p in parts(folder) do
				if p:HasTag(Places.PLAYER) then starts += 1 end
				if p:HasTag(Places.OPPONENT) then
					local i = p:GetAttribute("Gate")
					local g = place.gates[i]
					places[i] = places[i] or { men = {}, large = 0 }
					local at = g.frame:PointToObjectSpace(p.CFrame.Position)
					local room = if p:GetAttribute(Places.LARGE) then 3 else 1.1
					expect.truthy(at.Z - room > 3 and at.Z + room < ArenaPlan.DEEP + ArenaPlan.CHAMBER.Z and math.abs(at.X) + room < ArenaPlan.CHAMBER.X / 2, "not in the chamber")
					expect.near(p.CFrame.LookVector:Dot(g.frame.LookVector), 1, 1e-3)
					if p:GetAttribute(Places.LARGE) then places[i].large += 1 else
						for _, other in places[i].men do expect.truthy((other - p.CFrame.Position).Magnitude >= 6, "two men in one place") end
						table.insert(places[i].men, p.CFrame.Position)
					end
				end
			end
			expect.equal(starts, 8)
			for i = 1, 4 do expect.equal(#places[i].men, 4); expect.equal(places[i].large, 1) end
			return string.format("%.1f studs from the nearest gate", least)
		end)
	end)

	-- Which share of a gate's opening is seen from a point, past everything that stands about.
	local function seen(place, g, eye)
		local boxes = {}
		for _, p in parts(place.model) do
			if p.CanCollide and p.CFrame.Position.Y < CENTER.Y + 9 and (p.CFrame.Position - CENTER.Position).Magnitude < ArenaPlan.INSIDE - 3 then table.insert(boxes, p) end
		end
		expect.equal(#boxes, 20)
		local free, all = 0, 0
		for x = -6, 6, 6 do
			for y = 2, 17, 5 do
				local to = (g.frame * CFrame.new(x, y, 0)).Position
				local clear = true
				for _, p in boxes do
					local from, way, half = p.CFrame:PointToObjectSpace(eye), p.CFrame:VectorToObjectSpace(to - eye), p.Size / 2
					local enter, leave = 0, 1
					for _, axis in { "X", "Y", "Z" } do
						if math.abs(way[axis]) < 1e-9 then
							if math.abs(from[axis]) > half[axis] then enter = 2 end
						else
							local a, b = (-half[axis] - from[axis]) / way[axis], (half[axis] - from[axis]) / way[axis]
							enter, leave = math.max(enter, math.min(a, b)), math.min(leave, math.max(a, b))
						end
					end
					if enter <= leave then clear = false; break end
				end
				all += 1
				if clear then free += 1 end
			end
		end
		return free / all
	end
	t.test("place: all four gates are in sight from the middle, and at least three from every start", function()
		return with(function(place)
			local eye = Vector3.new(0, 6.5, 0)
			local least = 1
			for i, g in place.gates do
				local share = seen(place, g, CENTER.Position + eye)
				least = math.min(least, share)
				expect.truthy(share > 0.95, `gate {i} from the middle: {share}`)
			end
			local worst = 4
			for _, s in place.starts do
				local n = 0
				for _, g in place.gates do if seen(place, g, s.Position + eye) > 0.9 then n += 1 end end
				worst = math.min(worst, n)
			end
			expect.truthy(worst >= 3, `only {worst} gates from a start`)
			return `{worst} gates from every start`
		end)
	end)

	t.test("gate: bodies pass once the bars are high; it falls only when nobody is under or behind it", function()
		with(function(place)
			local g = place.gates[2]
			expect.equal(place:shut(2), true); expect.equal(g.bar.CanCollide, true)
			place:open(2)
			expect.equal(place:shut(2), false); expect.equal(g.model:GetAttribute("Up"), true); expect.equal(place:shut(1), true)
			place:step(DT, {}); expect.equal(g.bar.CanCollide, true, "the bars have hardly moved")
			task.wait(GateMotion.PASS + 0.05)
			place:step(DT, {}); expect.equal(g.bar.CanCollide, false); expect.equal(g.bar.CanQuery, false)
			local since = g.model:GetAttribute("Since")
			place:open(2); expect.equal(g.model:GetAttribute("Since"), since, "open twice does nothing")
			for _, z in { 16, 4, -1.5 } do -- in the chamber, in the gateway, right before it
				place:close(2); place:step(DT, { body((g.frame * CFrame.new(1, 0, z)).Position) })
				expect.equal(place:shut(2), false, `somebody stands at {z}`)
			end
			local dead = body((g.frame * CFrame.new(1, 0, 4)).Position); dead.status.alive = false
			place:step(DT, { dead, body((g.frame * CFrame.new(1, 0, -9)).Position) })
			expect.equal(place:shut(2), true); expect.equal(g.bar.CanCollide, true); expect.equal(g.model:GetAttribute("Up"), false)
			place:open(2); place:close(2); place:open(2); place:step(DT, {}); expect.equal(place:shut(2), false, "open takes a close back")
		end)
	end)

	t.test("gate: the bars rise in pulls, never back, and fall fast", function()
		local before = -1
		for i = 0, 40 do local h = GateMotion.height(true, i / 40 * GateMotion.RISE); expect.truthy(h >= before - 1e-9); before = h end
		expect.equal(GateMotion.height(true, 0), 0); expect.near(before, GateMotion.LIFT, 1e-6)
		expect.equal(GateMotion.height(false, 0), GateMotion.LIFT); expect.equal(GateMotion.height(false, 99), 0)
		expect.truthy(GateMotion.height(true, GateMotion.PASS) >= 10, "a man in a helmet passes when bodies do")
	end)

	t.test("barricade: light blows wear it down, a heavy one breaks it; its splinters go and mend raises it again", function()
		with(function(place)
			local all, solids = standing(place), place.solids
			local s = barricade(place)
			local hit = { kind = "Wall", point = s.position + Vector3.new(0, 2.5, 0), direction = Vector3.new(0, 0, -1), power = 0.65 }
			place:struck(hit); expect.equal(standing(place), all, "one blow of a sword")
			place:struck({ kind = "Flesh", point = hit.point, direction = hit.direction, power = 1 }); expect.equal(standing(place), all, "a blow on a body")
			place:struck({ kind = "Wall", point = hit.point + Vector3.new(0, 0, 9), direction = hit.direction, power = 1 }); expect.equal(standing(place), all, "a blow elsewhere")
			local blows = 1
			while standing(place) == all and blows < 30 do place:struck(hit); blows += 1 end
			expect.truthy(blows >= 5 and blows <= 10, `{blows} blows of a sword`)
			expect.equal(place.solids, solids, "the same table"); expect.equal(table.find(solids, s), nil)
			local loose = parts(place.loose)
			expect.equal(#loose, 25)
			for _, p in loose do expect.truthy(not p.Anchored and p.CanCollide and p.AssemblyLinearVelocity.Magnitude > 2 and p.AssemblyLinearVelocity.Magnitude < 40, p.Name) end
			for _ = 1, 8 * 10 do place:step(0.1, {}) end
			expect.equal(#parts(place.loose), 0, "splinters lie about for ever"); expect.equal(standing(place), all - 1, "it stands again by itself")
			place:mend(); place:step(DT, { body(s.position) }); expect.equal(standing(place), all - 1, "somebody stands there")
			place:step(DT, {}); expect.equal(standing(place), all)
			place:struck({ kind = "Wall", point = hit.point, direction = hit.direction, power = 1 }); expect.equal(standing(place), all - 1, "a hammer")
			place:mend(); place:step(DT, {})
			place:struck({ kind = "Quake", point = s.position + Vector3.new(0, 0, 4), direction = Vector3.yAxis, power = 1 }); expect.equal(standing(place), all - 1, "the ground")
			return `{blows} blows of a sword`
		end)
	end)

	t.test("barricade: a giant walks through, a man is held up unless he comes flying; a roll breaks nothing", function()
		with(function(place)
			local all = standing(place)
			local function run(kit, speed, action)
				place:mend(); place:step(DT, {}); expect.equal(standing(place), all)
				local s = barricade(place)
				local f = body(s.position + Vector3.new(0, 0, 12), kit, action)
				for _ = 1, math.ceil(12 / speed / DT) do -- it runs up to it and stands there, as legs would hold it
					local at = f.character.now.frame.Position
					if (at - s.position).Magnitude > (f.character.kit.radius + 1) then f.character.now.frame += Vector3.new(0, 0, -speed * DT) end
					place:step(DT, { f })
				end
				return standing(place) < all
			end
			expect.equal(run(nil, 12), false, "a man who runs"); expect.equal(run(nil, 40), true, "a man who dashes or is thrown")
			expect.equal(run(nil, 25, { kind = "Roll" }), false, "a roll")
			expect.equal(run({ radius = 3, weight = 10 }, 6), true, "the Colossus"); expect.equal(run({ radius = 2.4, weight = 3 }, 20), true, "the Ravager")
			expect.equal(run({ radius = 1.8, weight = 1.5 }, 11), false, "the Stalker, on its paws")
		end)
	end)

	t.test("light: set, and put back as it was", function()
		-- Lighting cannot be made in the engine, so there it is the place's own, which gets everything back in the same step.
		local lighting = if t.here then Instance.new("Lighting") else game:GetService("Lighting")
		if t.here then
			lighting.ClockTime, lighting.Brightness = 9, 1.25
			Instance.new("Sky").Parent = lighting; Instance.new("DepthOfFieldEffect").Parent = lighting
		end
		local before, children = {}, lighting:GetChildren()
		for property in ArenaLight.LIGHTS.Afternoon.air do before[property] = lighting[property] end
		local restore = ArenaLight.set("Afternoon", lighting)
		local ok, why = pcall(function()
			expect.near(lighting.ClockTime, 14.4, 1e-3); expect.equal(lighting:FindFirstChildOfClass("DepthOfFieldEffect"), nil, "nothing is blurred")
			local air = lighting:FindFirstChildOfClass("Atmosphere")
			expect.truthy(air and air.StartDistance >= 45, "an opponent across the ring stands in the haze")
			local atmospheres = 0
			for _, c in lighting:GetChildren() do if c:IsA("Atmosphere") then atmospheres += 1 end end
			expect.equal(atmospheres, 1)
		end)
		restore()
		if not ok then error(why, 0) end
		for property, value in before do if lighting[property] ~= value then error(`{property} was {value}, now {lighting[property]}`) end end
		expect.equal(#lighting:GetChildren(), #children)
		for _, c in children do expect.equal(c.Parent, lighting) end
		expect.equal(pcall(ArenaLight.set, "Midnight", lighting), false, "a light that does not exist")
	end)

	t.test("view: the client slides the bars by what the server wrote, also when it joins late; fires flicker a little", function()
		local ArenaView = require(game:GetService("StarterPlayer").StarterPlayerScripts.ArenaView)
		with(function(place, folder)
			local function find(tag)
				local out = {}
				for _, d in folder:GetDescendants() do if d:HasTag(tag) then table.insert(out, d) end end
				return out
			end
			expect.equal(#find(GateMotion.TAG), 4); expect.equal(#find(GateMotion.GLOW), 8)
			local heard, dust = {}, 0
			local function played(name) local n = 0; for _, h in heard do if h == name then n += 1 end end; return n end
			local bars = place.gates[1].model.Grille
			local view = ArenaView.new({ burst = function(_, name, at, _, count)
				expect.equal(name, "dust"); expect.truthy(at.Y > CENTER.Y); dust += count
			end }, { play = function(_, name, at, volume, speed)
				expect.truthy(Feedback.SOUNDS[name], name); expect.truthy(volume > 0 and volume <= 1 and speed > 0.3 and speed < 2.5); table.insert(heard, name)
			end }, find)
			local bar = bars.Bar1
			local low = bar.CFrame.Position.Y
			local now = workspace:GetServerTimeNow()
			view:frame(now); expect.near(bar.CFrame.Position.Y, low, 1e-3); expect.equal(#heard, 0, "an arena that has just been built is quiet")
			place:open(1)
			now = place.gates[1].model:GetAttribute("Since")
			view:frame(now + 1); expect.truthy(bar.CFrame.Position.Y > low + 3 and bar.CFrame.Position.Y < low + GateMotion.LIFT - 3, "half way")
			expect.near(place.gates[2].model.Grille.Bar1.CFrame.Position.Y, low, 1e-3)
			for i = 61, 60 * 9 do view:frame(now + i / 60) end
			expect.near(bar.CFrame.Position.Y, low + GateMotion.LIFT, 1e-3)
			expect.equal(played("clash"), 3, "the pulls from half way on"); expect.equal(dust, 0)
			local most, least = 0, math.huge
			local glow = find(GateMotion.GLOW)[1]
			local bright = glow.Brightness
			for i = 1, 200 do view:frame(now + 9 + i / 30); most, least = math.max(most, glow.Brightness), math.min(least, glow.Brightness) end
			expect.truthy(most > least and most < bright * 1.3 and least > bright * 0.7, `{least} to {most}`)
			table.clear(heard)
			place:close(1); place:step(DT, {})
			now = place.gates[1].model:GetAttribute("Since")
			for i = 0, 60 do view:frame(now + i / 60) end
			expect.near(bar.CFrame.Position.Y, low, 1e-3); expect.equal(played("quake"), 1, "it falls once"); expect.truthy(dust > 0)

			-- a barricade
			table.clear(heard); dust = 0
			local s = barricade(place)
			place:struck({ kind = "Wall", point = s.position + Vector3.new(0, 2.5, 0), direction = Vector3.xAxis, power = 1 })
			now = workspace:GetServerTimeNow()
			local late = ArenaView.new(nil, { play = function() error("whoever joins later hears it") end }, find)
			late:frame(now + 5)
			for i = 0, 30 do view:frame(now + i / 60) end
			expect.equal(played("snap"), 2); expect.truthy(dust > 0)
			ArenaView.new(nil, nil, find):frame(now) -- without effects and sound
		end)
	end)

	-- With real fighters, who are only held up by what t.here.walls says outside Studio.
	t.test("barricade: a hammer in a fighter's hands breaks it, a sword stops at it, and nobody behind it is touched", function()
		local Arena = require(Lab.Arena)
		local results = {}
		for _, case in { { "Hammer", "Swing", true }, { "Longsword", "Slash", false } } do
			with(function(place)
				local all, s = standing(place), barricade(place)
				if t.here then
					table.clear(t.here.walls)
					for _, p in parts(place.folder) do if p.CanCollide then table.insert(t.here.walls, { CFrame = p.CFrame, Size = p.Size }) end end
				end
				local folder = Instance.new("Folder"); folder.Parent = workspace
				local arena = Arena.new(folder, { looseCubes = false })
				local kinds = {}
				arena.listener = { impact = function(e) kinds[e.kind] = true; place:struck(e) end }
				local body_ = nil
				for _, d in place.folder:GetDescendants() do if d.Name == "Body" and (d.CFrame.Position - s.position).Magnitude < 4 then body_ = d end end
				local before = body_.CFrame * CFrame.new(0, -body_.Size.Y / 2, 0)
				local a = arena:spawn({ kit = Kit.get("Player"), frame = before * CFrame.new(0, 0, 2.6), weapon = case[1] })
				local v = arena:spawn({ kit = Kit.get("Player"), frame = before * CFrame.new(0, 0, -2.6) * CFrame.Angles(0, math.pi, 0), weapon = "Longsword" })
				local whole = v.character.structure.grid.count
				for _ = 1, 10 do arena:step(DT) end
				arena:request(a, { kind = "Attack", move = case[2], pitch = 0 })
				for _ = 1, 100 do place:step(DT, arena.fighters); arena:step(DT) end
				expect.equal(kinds.Wall, true, `{case[1]} met no wall`)
				expect.equal(standing(place) < all, case[3], case[1])
				expect.equal(v.character.structure.grid.count, whole, "the one behind it")
				table.insert(results, `{case[1]} {if case[3] then "breaks" else "stops"}`)
				arena:clear(); folder:Destroy()
				if t.here then table.clear(t.here.walls) end
			end, CFrame.new(0, 300, 900))
		end
		return table.concat(results, ", ")
	end)
end
