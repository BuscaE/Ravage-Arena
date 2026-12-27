-- The arena as a place: what it is made of, that there is room for everybody it is made for, its gates, its barricades, and
-- that the light is given back.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local GateMotion = require(game:GetService("ReplicatedStorage").VoxelNet.GateMotion)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Feedback = require(game:GetService("ReplicatedStorage").VoxelNet.Feedback)
	local ArenaLight = require(Lab.ArenaLight)
	local ArenaPlace = require(Lab.ArenaPlace)
	local Colosseum = require(Lab.Arenas.Colosseum)
	local Configure = require(Lab.Arenas.Configure)
	local Places = require(Lab.Encounters.Places)
	local Kit, Locomotion = require(Core.Kit), require(Core.Locomotion)
	local expect = t.expect
	local CENTER = CFrame.new(300, 40, -200) * CFrame.Angles(0, 0.3, 0) -- anywhere, and turned
	local DT = 1 / 60
	local INSIDE, PATH = 10 / math.tan(math.pi / 16), 7 -- studs from the middle to a wall's face; half of what stays clear on the axes
	local DEEP, CHAMBER = 7, Vector3.new(17, 20, 18) -- of a gate's wall, and what is behind it
	local OLD = Configure.of(Colosseum, "OldRing")
	local giant = require(Core.Kits.Colossus)
	local WIDE, HIGH = giant.size[1] * giant.voxel, giant.size[2] * giant.voxel -- of the Colossus

	local function with(run, center, configuration, options)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local o = options or {}; o.light = false
		local place = ArenaPlace.build(configuration or OLD, center or CENTER, folder, o)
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
			expect.truthy(PATH * 2 >= 2 * Kit.get("Colossus").radius + 1.5, "room for its legs")
			expect.equal(#place.gates, 4)
			for i, g in place.gates do
				for _, p in parts(folder) do
					local low, up = span(p, g.frame)
					if p.CanCollide and p.Name ~= "Bar" and up.Y > 0.1 and low.Y < high and low.X < wide and up.X > -wide and low.Z < DEEP + CHAMBER.Z - 1 and up.Z > -INSIDE then
						error(`{p.Name} stands in the way from gate {i}`)
					end
					if p.Transparency < 1 and up.Y > 0.15 and up.Y < 0.5 and math.abs((low.X + up.X) / 2) < wide and up.Z > -INSIDE and low.Z < 0 then error(`{p.Name} is a step`) end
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
					behind = math.min(behind, INSIDE - out - a.radius)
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
					expect.truthy(at.Z - room > 3 and at.Z + room < DEEP + CHAMBER.Z and math.abs(at.X) + room < CHAMBER.X / 2, "not in the chamber")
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

	t.test("place: The Old Ring stands as it did before there were configurations, to the thousandth of a stud", function()
		return with(function(place, folder)
			local wanted = {}
			for line in require(game:GetService("ServerStorage").UnitTest.OldRing):gmatch("[^\n]+") do
				local words = line:split(" ")
				local name = table.remove(words, 1)
				local row = {}
				for i, word in words do row[i] = tonumber(word) end
				wanted[name] = wanted[name] or {}
				table.insert(wanted[name], row)
			end
			local count, worst = 0, 0
			local function compare(name, cf, size)
				local at = CENTER:ToObjectSpace(cf)
				local has = {}
				for _, v in { at.Position, at.RightVector, at.UpVector, size } do for _, axis in { "X", "Y", "Z" } do table.insert(has, v[axis]) end end
				local best, least = nil, math.huge
				local thin = math.min(size.X, size.Y, size.Z)
				local paint = thin > 0 and thin < 0.3 -- its height alone may differ: it was laid lower, under the plates of the traps (P_Sign_Test)
				for i, row in wanted[name] or {} do
					local off = 0
					for k = 1, 12 do
						local d = math.abs(row[k] - has[k])
						off = math.max(off, if k == 2 and paint then math.max(0, d - 0.05) else d)
					end
					if off < least then best, least = i, off end
				end
				if least > 2e-3 then error(`{name} at {at.Position} stood nowhere near, {least} off`, 0) end
				table.remove(wanted[name], best)
				count += 1; worst = math.max(worst, least)
			end
			local NEWER = { SideDoor = true, Cell = true } -- doors on the diagonals, which came later and stay shut here
			local LOOKS = { RingFloor = true, Chamber = true } -- made of the same parts as before, which stood there one by one
			local function walk(parent)
				for _, d in parent:GetChildren() do
					if d:IsA("BasePart") then
						if d.Name ~= "Origin" then compare(d.Name, d.CFrame, d.Size) end
					elseif NEWER[d.Name] then continue
					elseif d.ClassName == "Folder" or d == place.model or LOOKS[d.Name] then walk(d)
					else
						compare(d.Name, d.PrimaryPart.CFrame, Vector3.zero)
						for _, c in d:GetChildren() do if c:IsA("BasePart") and c.Transparency == 1 and c.Name ~= "Origin" then compare(c.Name, c.CFrame, c.Size) end end
					end
				end
			end
			walk(folder)
			for name, rows in wanted do
				for i = #rows, 1, -1 do -- in place of the doors there were walls
					if name == "Wall" and math.abs(math.abs(rows[i][1]) - math.abs(rows[i][3])) < 1e-2 then table.remove(rows, i); count += 1 end
				end
				if #rows > 0 then error(`{#rows} of {name} are missing`) end
			end
			expect.equal(count, 141)
			-- those who choose go by the order
			for i, s in place.starts do
				local turn = CENTER * CFrame.Angles(0, (i - 1) // 2 * math.pi / 2, 0) * CFrame.new(if i % 2 == 1 then -4 else 4, 0, 10)
				expect.near((s.Position - turn.Position).Magnitude, 0, 1e-3)
			end
			for i, g in place.gates do expect.near((g.frame.Position - (CENTER * CFrame.Angles(0, (i - 1) * math.pi / 2, 0) * CFrame.new(0, 0, INSIDE)).Position).Magnitude, 0, 1e-3) end
			local pillars, breaks = 0, 0
			for _, s in place.solids do
				if s.top then pillars += 1; expect.equal(s.piece, "Pillar"); expect.near(s.height, 12, 1e-6); expect.near(s.radius, 4.95, 1e-2) end
				if s.breaks then breaks += 1; expect.near(s.radius, 4.866, 1e-3); expect.near(s.height, 5, 1e-3) end
			end
			expect.equal(#place.solids, 20); expect.equal(pillars, 4); expect.equal(breaks, 8)
			return string.format("%d things, at most %.4f studs off", count, worst)
		end)
	end)

	t.test("place: built and cleared fifty times, it leaves nothing: no instance, no solid, no light", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local lighting = if t.here then nil else game:GetService("Lighting")
		local before = if lighting then #lighting:GetChildren() else 0
		local slowest, built = 0, 0
		for i = 1, 50 do
			local budget = if i % 10 == 0 then 1e-3 else nil -- some of them over many frames
			local started = os.clock()
			local place = ArenaPlace.build(OLD, CENTER * CFrame.new(i % 3 * 5, 0, 0), folder, { light = if lighting then nil else false, budget = budget })
			if not budget then slowest = math.max(slowest, os.clock() - started) end
			local count = #folder:GetDescendants()
			if built > 0 then expect.equal(count, built, "not the same arena") end
			built = count
			place:open(1); place:struck({ kind = "Wall", point = barricade(place).position + Vector3.new(0, 2.5, 0), direction = Vector3.xAxis, power = 1 })
			place:step(DT, { body(CENTER.Position) })
			expect.truthy(#parts(place.loose) > 0, "splinters fly")
			place:clear(budget)
			expect.equal(#folder:GetDescendants(), 0, `left after {i} times`)
			for _, name in { "solids", "barricades", "gates", "starts", "splinters", "ground", "bodies", "last", "named", "thresholds" } do
				if next(place[name]) ~= nil then error(`{name} is not empty`) end
			end
			place:step(DT, {}) -- whoever still steps it does no harm
		end
		if lighting then expect.equal(#lighting:GetChildren(), before) end
		folder:Destroy()
		return string.format("%d instances, at most %.0f ms to build", built, slowest * 1000)
	end)

	t.test("place: taken down while the next one is played in, it leaves the arena its fighters", function()
		local folder = Instance.new("Folder")
		local place = ArenaPlace.build(OLD, CENTER, folder, { light = false })
		local fighters = { body(CENTER.Position) } -- the arena's own list, and not a copy
		place:step(DT, fighters)
		place:clear()
		expect.equal(#fighters, 1)
		folder:Destroy()
	end)

	t.test("place: an entrance that is not in the game is there and stays shut", function()
		local some = table.clone(OLD)
		some.entrances, some.closed = { OLD.entrances[2], OLD.entrances[4] }, { OLD.entrances[1], OLD.entrances[3] }
		with(function(place, folder)
			expect.equal(#place.gates, 2)
			local gates, bars, spots = 0, 0, {}
			for _, d in folder:GetDescendants() do
				if d:HasTag(GateMotion.TAG) then gates += 1 end
				if d.Name == "Bar" and d.CanCollide then bars += 1 end
				if d:HasTag(Places.OPPONENT) then spots[d:GetAttribute(Places.GATE)] = true end
			end
			expect.equal(gates, 4); expect.equal(bars, 4); expect.equal(#spots, 2)
			expect.near((place.gates[1].frame.Position - (CENTER * OLD.entrances[2].at).Position).Magnitude, 0, 1e-3, "in the order of the configuration")
			place:open(2); expect.equal(place:shut(2), false)
		end, nil, some)
	end)

	-- Entrances are for opponents.
	t.test("place: behind an entrance that stays shut there is a room only if one sees it", function()
		for name, want in { Colosseum = { Chamber = 4, Cell = 0 }, Underground = { DockRoom = 1, ServiceRoom = 0 } } do
			local c = table.clone(Configure.of(require(Lab.Arenas[name])))
			c.closed = table.clone(c.closed)
			for i = #c.entrances, 2, -1 do table.insert(c.closed, c.entrances[i]) end -- only the first one opens
			c.entrances = { c.entrances[1] }
			with(function(place)
				for room, count in want do
					local n = 0
					for _, m in place.model:GetChildren() do if m.Name == room then n += 1 end end
					expect.equal(n, count, room)
				end
				expect.equal(#place.thresholds, #c.closed + 1, "nobody gets in anyway")
			end, nil, c)
		end
	end)

	t.test("fence: it stops the capsule of a player at every threshold and no ray of anybody else; the numbers say the same", function()
		if not t.here then return "groups are the server's; see Studio" end
		local PlayerBinding = require(Lab.Net.PlayerBinding)
		PlayerBinding.setupCollisions()
		local Obstacles = require(Lab.Obstacles)
		local options = { fence = PlayerBinding.FENCE_GROUP, group = PlayerBinding.VOXEL_GROUP }
		with(function(place, folder)
			for i, g in place.gates do
				place:open(i); g.bar.CanCollide, g.bar.CanQuery = false, false
				t.here.look(folder)
				local from, to = (g.frame * CFrame.new(3, 2, -6)).Position, (g.frame * CFrame.new(3, 2, 10)).Position
				local point = Obstacles.hit(from, to, {}, PlayerBinding.CAPSULE_GROUP)
				expect.truthy(point, "a capsule walks in"); expect.near(g.frame:PointToObjectSpace(point).Z, 0, 1e-3)
				expect.truthy(Obstacles.hit(from, to, {}, PlayerBinding.RIDE_GROUP), "a roll goes in")
				expect.equal(Obstacles.hit(from, to, {}, PlayerBinding.VOXEL_GROUP), nil, "an opponent, a blade or its Route"); expect.equal(Obstacles.hit(to, from, {}, PlayerBinding.VOXEL_GROUP), nil, "on the way out")
				expect.equal(Obstacles.hit(from, to, {}, nil), nil, "the camera, or whoever looks for ground")
				expect.equal(place:holds((g.frame * CFrame.new(3, 3, -0.6)).Position), true, "right before it"); expect.equal(place:holds((g.frame * CFrame.new(3, 3, 0.2)).Position), false)
				expect.equal(place:holds((g.frame * CFrame.new(0, 3, 20)).Position), false, "in the chamber")
			end
			for _, s in place.starts do expect.equal(place:holds(s.Position), true) end
			for a = 0, 2 * math.pi, 0.05 do -- up to the walls everything is theirs, as before
				expect.equal(place:holds((CENTER * CFrame.Angles(0, a, 0) * CFrame.new(0, 3, INSIDE - 1)).Position), true)
				expect.equal(place:holds((CENTER * CFrame.Angles(0, a, 0) * CFrame.new(0, 3, INSIDE + 2)).Position), false)
			end
		end, nil, nil, options)
		-- an edge without walls: all the way round, whichever way the corners go
		for _, reversed in { false, true } do
			local bare = table.clone(OLD)
			bare.within, bare.edge = { Vector3.new(-30, 0, -20), Vector3.new(30, 0, -20), Vector3.new(24, 0, 20), Vector3.new(-30, 0, 20) }, "Fence"
			if reversed then bare.within = { bare.within[4], bare.within[3], bare.within[2], bare.within[1] } end
			bare.items, bare.obstacles, bare.entrances, bare.closed = {}, {}, {}, {}
			with(function(place, folder)
				t.here.look(folder)
				for a = 0, 2 * math.pi, 0.03 do
					local way = CENTER:VectorToWorldSpace(Vector3.new(math.sin(a), 0, math.cos(a)))
					local from = CENTER.Position + Vector3.yAxis * 3
					local point = Obstacles.hit(from, from + way * 60, {}, PlayerBinding.CAPSULE_GROUP)
					expect.truthy(point, `a gap at {a}`)
					expect.equal(Obstacles.hit(from, from + way * 60, {}, PlayerBinding.VOXEL_GROUP), nil)
					expect.equal(place:holds(point - way * 1.5), true, "before the fence"); expect.equal(place:holds(point + way * 0.5), false, "behind it")
				end
			end, nil, bare, options)
			bare.edge = "Drop"
			with(function(place) expect.equal(#place.fences:GetChildren(), 0); expect.equal(place:holds(CENTER.Position + Vector3.xAxis * 100), true, "whoever falls, falls") end, nil, bare, options)
		end
		t.here.look(Instance.new("Folder"))
	end)

	t.test("ground: slabs at two heights with a ramp between them carry a body up; it stops at an edge that is too high", function()
		if not t.here then return "see Studio" end
		local Arena, Legs = require(Lab.Arena), require(Lab.Legs)
		local high = table.clone(OLD)
		high.items, high.obstacles, high.entrances, high.closed = {}, {}, {}, {}
		local lean = math.atan2(5, 15)
		high.ground = {
			{ at = CFrame.identity, size = Vector3.new(60, 4, 60) },
			{ at = CFrame.new(0, 5, -20), size = Vector3.new(20, 5, 14), look = "Sand" },
			{ at = CFrame.new(0, 2.5, -5.5) * CFrame.Angles(lean, 0, 0), size = Vector3.new(8, 1, math.sqrt(250)) },
		}
		return with(function(place, folder)
			expect.equal(#place.ground, 3); expect.equal(#place.floor, 4); expect.equal(#folder:GetChildren(), 5, "the ground, the model, the splinters")
			for i, slab in high.ground do
				local top = place.ground[i].CFrame * CFrame.new(0, slab.size.Y / 2, 0)
				expect.near((top.Position - (place.center * slab.at).Position).Magnitude, 0, 1e-3, "its upper face")
			end
			t.here.look(folder)
			local bodies = Instance.new("Folder"); bodies.Parent = workspace
			local arena = Arena.new(bodies, { looseCubes = false })
			local f = arena:spawn({ kit = Kit.get("Player"), frame = place.center * CFrame.new(0, 0, 8), weapon = "Longsword" })
			local legs = Legs.new(f.character, { falls = true, exclude = arena.walls, group = arena.group })
			local function seconds(n, way) legs:steer(place.center:VectorToWorldSpace(way), nil); for _ = 1, n * 60 do arena:step(DT) end; return place.center:PointToObjectSpace(f.character.now.frame.Position) end
			local at = seconds(2.8, Vector3.new(0, 0, -1))
			expect.near(at.Y, 5, 0.05, `up there, at {at}`)
			at = seconds(3, Vector3.new(1, 0, 0))
			expect.near(at.Y, 5, 0.05, "it does not walk off a platform 5 high"); expect.truthy(at.X > 8 and at.X <= 10, `{at}`)
			local stood = at.X
			arena:clear(); bodies:Destroy()
			t.here.look(Instance.new("Folder"))
			return string.format("stops %.1f studs before the edge", 10 - stood)
		end, CFrame.new(0, 300, 900), high)
	end)

	t.test("way: on real legs round the column and up the ramp to who stands on a platform; without the map it does not get there", function()
		if not t.here then return "see Studio" end
		local Arena, Legs, Guide = require(Lab.Arena), require(Lab.Legs), require(Lab.Arenas.Guide)
		local said = {}
		with(function(place, folder)
			t.here.look(folder)
			local function walk(kit, from, to, guided)
				local bodies = Instance.new("Folder"); bodies.Parent = workspace
				local arena = Arena.new(bodies, { looseCubes = false })
				local f = arena:spawn({ kit = Kit.get(kit), frame = place.center * CFrame.new(from), weapon = if kit == "Player" then "Longsword" else nil })
				local legs = Legs.new(f.character, { falls = true, exclude = arena.walls, group = arena.group, within = function(at) return place:within(at) end })
				local guide = Guide.new(function(...) return place:way(...) end)
				local goal, now, near = place.center:PointToWorldSpace(to), 0, math.huge
				while now < 25 do
					local way = (goal - f.character.now.frame.Position) * Vector3.new(1, 0, 1)
					near = (goal - f.character.now.frame.Position).Magnitude
					if near < 3 then break end
					local wish = way.Unit
					if guided then wish = guide:turn(f, wish, goal, now) end
					legs:steer(wish, nil, way.Magnitude)
					arena:step(DT); place:step(DT, arena.fighters)
					now += DT
				end
				arena:clear(); bodies:Destroy()
				return near, now
			end
			local up, below = Vector3.new(-27, 5, 6), Vector3.new(-36, 0, 6)
			local near, took = walk("Player", below, up, true)
			expect.truthy(near < 3, `ends {near} studs away`)
			table.insert(said, string.format("a man from the platform's back up onto it in %.1f s", took))
			local lost = walk("Player", below, up, false)
			expect.truthy(lost > 4, "it gets there without the map: the test proves nothing")
			near, took = walk("Player", place.configuration.starts[1].Position, Vector3.new(26, 5, -4), true)
			expect.truthy(near < 3, `ends {near} studs away`)
			table.insert(said, string.format("across the arena onto the other one in %.1f s", took))
			t.here.look(Instance.new("Folder"))
		end, CFrame.new(0, 300, 900) * CFrame.Angles(0, 0.7, 0), Configure.of(Colosseum, "FallenArena"))
		return table.concat(said, "; ")
	end)

	t.test("ground: a ledge is a step or a wall, whatever its height: nobody ends up inside it", function()
		if not t.here then return "see Studio" end
		local Arena, Legs = require(Lab.Arena), require(Lab.Legs)
		local ledges = table.clone(OLD)
		ledges.items, ledges.obstacles, ledges.entrances, ledges.closed = {}, {}, {}, {}
		local HIGH = { 0.5, 1.4, 1.5, 1.53, 1.58, 1.62, 1.75, 1.9, 2.05, 3 }
		ledges.ground = { { at = CFrame.identity, size = Vector3.new(130, 4, 60) } }
		for i, high in HIGH do -- slabs, up to their middle in the floor
			table.insert(ledges.ground, { at = CFrame.new(-60 + 10 * i, high, -14), size = Vector3.new(8, 4, 16) })
		end
		-- the side of a ramp, 1.75 high where somebody meets it, and its foot
		local lean = math.atan2(5, 16)
		table.insert(ledges.ground, { at = CFrame.new(0, 1.75, 16) * CFrame.Angles(0, 0, lean), size = Vector3.new(math.sqrt(281), 1, 8) })
		return with(function(place, folder)
			t.here.look(folder)
			local bodies = Instance.new("Folder"); bodies.Parent = workspace
			local arena = Arena.new(bodies, { looseCubes = false })
			local function walk(from, way, n, ahead)
				local f = arena:spawn({ kit = Kit.get("Player"), frame = place.center * CFrame.new(from), weapon = "Longsword" })
				local legs = Legs.new(f.character, { falls = true, exclude = arena.walls, group = arena.group })
				legs:steer(place.center:VectorToWorldSpace(way), nil, ahead)
				local aside = 0
				for _ = 1, n * 60 do
					arena:step(DT)
					local p = (place.center:PointToObjectSpace(f.character.now.frame.Position) - from) * Vector3.new(1, 0, 1)
					aside = math.max(aside, (p - way * p:Dot(way)).Magnitude)
				end
				local at = place.center:PointToObjectSpace(f.character.now.frame.Position)
				arena:remove(f)
				return at, aside
			end
			for i, high in HIGH do
				local at = walk(Vector3.new(-60 + 10 * i, 0, 0), Vector3.new(0, 0, -1), 1.5)
				if high <= 1.55 then
					expect.near(at.Y, high, 0.02, `a step {high} high: {at}`); expect.truthy(at.Z < -8, `{high}: {at}`)
				else
					expect.near(at.Y, 0, 0.02, `a wall {high} high: {at}`); expect.truthy(at.Z > -6 + Locomotion.RADIUS - 0.05, `{high}: in front of it, at {at}`)
				end
			end
			local side = walk(Vector3.new(0, 0, 26), Vector3.new(0, 0, -1), 2)
			expect.near(side.Y, 0, 0.02, `{side}`); expect.truthy(side.Z > 20 + Locomotion.RADIUS - 0.05, `beside the ramp, at {side}`)
			-- a ramp is no wall to walk round
			local up, aside = walk(Vector3.new(-16, 0, 16), Vector3.new(1, 0, 0), 1.9, 7)
			expect.truthy(up.Y > 2 and aside < 0.3, `up the ramp, at {up}, {aside} aside`)
			arena:clear(); bodies:Destroy()
			t.here.look(Instance.new("Folder"))
			return `stops at {side.Z - 20} before the side, at {up} on the ramp`
		end, CFrame.new(0, 300, 900), ledges)
	end)

	t.test("configure: a pit that is not in the game is closed", function()
		local plug = { at = CFrame.new(5, 0, 5), size = Vector3.new(6, 1, 6) }
		local pit = { id = "Pit1", kind = "Pit", at = CFrame.new(5, 0, 5), size = Vector3.new(6, 6, 6), plug = plug }
		local layout = table.clone(Colosseum.layouts[1])
		layout.name, layout.ground = "Pits", Colosseum.ground
		layout.traps = { { name = "Plain", of = {}, least = 0, most = 0, danger = 0 }, { name = "Pits", of = { pit }, least = 1, most = 1, danger = 0.3 }, { name = "More", of = { pit }, least = 1, most = 1, danger = 0.3 } }
		local definition = table.clone(Colosseum)
		definition.layouts = { layout }
		local plain = Configure.of(definition, "Pits")
		expect.equal(#plain.ground, 2, "once, although two sets have it"); expect.equal(plain.ground[2], plug)
		expect.equal(#Colosseum.ground, 1, "the definition is nobody's to write in")
		layout.traps = { layout.traps[2], layout.traps[1] }
		expect.equal(#Configure.of(definition, "Pits").ground, 1, "and open where it is")
	end)

	-- Which share of a gate's opening is seen from a point, past everything that stands about.
	local function seen(place, g, eye)
		local boxes = {}
		for _, p in parts(place.model) do
			if p.CanCollide and p.CFrame.Position.Y < CENTER.Y + 9 and (p.CFrame.Position - CENTER.Position).Magnitude < INSIDE - 3 then table.insert(boxes, p) end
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

	t.test("way: opponents of every build get at a player on a platform, with the ramp on its far side", function()
		if not t.here then return "see Studio" end
		local Arena, Guide, Director = require(Lab.Arena), require(Lab.Arenas.Guide), require(Lab.AI.Director)
		local said = {}
		with(function(place, folder)
			t.here.look(folder)
			for _, kind in { "Gladiator", "Assassin", "Ravager" } do
				local bodies = Instance.new("Folder"); bodies.Parent = workspace
				local arena = Arena.new(bodies, { looseCubes = false })
				table.insert(arena.walls, place.loose)
				local up = place.center:PointToWorldSpace(Vector3.new(27, 5, -6))
				local player = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(up), weapon = "Longsword" })
				local guide = Guide.new(function(...) return place:way(...) end)
				local director = Director.new(arena, {
					seed = 1, rouse = true, isTarget = function(f) return f == player end, within = function(at) return place:within(at) end,
					guide = function(...) return guide:turn(...) end,
				})
				local from = place.center * CFrame.new(38, 0, -6) -- behind the platform, 11 studs from the player and 5 below
				local foe = director:add({ kind = kind, frame = from }).fighter
				local now, near = 0, math.huge
				while now < 25 and near > 6 and player.status.alive do
					director:step(DT); arena:step(DT); place:step(DT, arena.fighters)
					now += DT
					local away = foe.character.now.frame.Position - player.character.now.frame.Position
					near = if math.abs(away.Y) < 1.5 then math.min(near, (away * Vector3.new(1, 0, 1)).Magnitude) else near
				end
				table.insert(said, string.format("%s %.1f s", kind, now))
				expect.truthy(near <= 6 or not player.status.alive, `the {kind} is at {place.center:PointToObjectSpace(foe.character.now.frame.Position)} after {now} s`)
				director:clear(); arena:clear(); bodies:Destroy()
			end
			t.here.look(Instance.new("Folder"))
		end, CFrame.new(0, 300, 900) * CFrame.Angles(0, 0.7, 0), Configure.of(Colosseum, "FallenArena"))
		return table.concat(said, ", ")
	end)

	t.test("way: whoever comes in on a landing goes on at its brink and does not stand there", function()
		if not t.here then return "see Studio" end
		local Arena, Guide, Director = require(Lab.Arena), require(Lab.Arenas.Guide), require(Lab.AI.Director)
		local said = {}
		with(function(place, folder)
			t.here.look(folder)
			local south
			for _, gate in place.gates do south = if gate.entrance.id == "South" then gate else south end
			for _, kind in { "Ravager", "Colossus" } do
				local bodies = Instance.new("Folder"); bodies.Parent = workspace
				local arena = Arena.new(bodies, { looseCubes = false })
				table.insert(arena.walls, place.loose)
				arena.ground = place.floor
				local player = arena:spawn({ kit = Kit.get("Player"), frame = place.center * CFrame.new(21, 0, 21), weapon = "Longsword" })
				local guide = Guide.new(function(...) return place:way(...) end)
				local director = Director.new(arena, {
					seed = 1, rouse = true, isTarget = function(f) return f == player end, within = function(at) return place:within(at) end,
					guide = function(...) return guide:turn(...) end,
				})
				local function depth(at) return -south.frame:PointToObjectSpace(at).Z end
				local foe = director:add({ kind = kind, frame = south.frame * CFrame.new(0, 0, -2), entrance = {
					to = (south.frame * CFrame.new(0, 0, -9)).Position, bars = function() return nil end, passes = function() return true end,
					inside = function(at) return depth(at) > 4 end,
				} }).fighter
				local now, on = 0, nil
				while now < 20 and not on do
					director:step(DT); arena:step(DT); place:step(DT, arena.fighters)
					now += DT
					on = if depth(foe.character.now.frame.Position) > 24 then now else nil -- the landing is 10 deep, and then come the bridges
				end
				expect.truthy(on and on < 9, `the {kind} is {depth(foe.character.now.frame.Position)} studs from its gate after {now} s`)
				table.insert(said, string.format("%s on its bridge after %.1f s", kind, now))
				director:clear(); arena:clear(); bodies:Destroy()
			end
			t.here.look(Instance.new("Folder"))
		end, CFrame.new(0, 300, 900), require(Lab.Modes.Venue).drawn("TwinDecks"))
		return table.concat(said, ", ")
	end)

	t.test("way: through where a barricade stood; round a danger; the map of the place is seen from the world", function()
		with(function(place)
			local b = place.barricades[1]
			local before, behind = (b.solid.box.at * CFrame.new(0, 0, -4)).Position, (b.solid.box.at * CFrame.new(0, 0, 4)).Position
			local flat = Vector3.new(1, 0, 1)
			before = before * flat + Vector3.yAxis * CENTER.Y; behind = behind * flat + Vector3.yAxis * CENTER.Y
			expect.truthy(place:way(before, behind, 1.1, false), "straight through a barricade"); expect.equal(place:way(before, behind, 3, true), nil)
			for _ = 1, 2 do place:struck({ kind = "Wall", point = b.solid.box.at.Position, direction = b.at.LookVector, power = 1 }) end
			expect.equal(b.model, nil); expect.equal(place:way(before, behind, 1.1, false), nil)
			place:mend(); place:step(DT, {})
			expect.truthy(b.model); expect.truthy(place:way(before, behind, 1.1, false), "it stands again")
			local from, to = (CENTER * CFrame.new(0, 0, 8)).Position, (CENTER * CFrame.new(0, 0, -8)).Position
			expect.equal(place:way(from, to, 1.1, false), nil)
			place:danger("One", { { at = CENTER, size = Vector3.new(8, 3, 6) } })
			local round = place:way(from, to, 1.1, false)
			expect.truthy(round and math.abs(CENTER:PointToObjectSpace(round).X) > 3, `goes by {round and CENTER:PointToObjectSpace(round)}`)
			place:danger("One", nil); expect.equal(place:way(from, to, 1.1, false), nil)
			expect.truthy(place.model:GetAttribute("BuildMs") > 0)
		end)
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
			local whole: any = require(Lab.ArenaPiece).build("Barricade", CFrame.identity)
			expect.equal(#loose, #whole.Breaks:GetChildren(), "every part of it flies")
			whole:Destroy()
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
			-- Right in front of it, in two steps: how long they are, how far it goes in between, and what it is doing.
			local function near(one, way, two, action, t, turn, off)
				place:mend(); place:step(DT, {}); expect.equal(standing(place), all)
				local front = place.barricades[1].at -- always the same one: mend turns the order of `solids` about
				local f = body(Vector3.zero, nil, action)
				local now = f.character.now
				now.actionT, now.frame = t, front * CFrame.new(0, 0, (off or 2.1) + way) * CFrame.Angles(0, turn or 0, 0)
				place:step(one, { f })
				now.frame = front * CFrame.new(0, 0, off or 2.1) * CFrame.Angles(0, turn or 0, 0)
				place:step(two, { f })
				return standing(place) < all
			end
			-- After a long frame the bodies have moved for Config.MaxStep, not for as long as it hung.
			expect.equal(near(DT, 18 * DT, 0.5), true, "a fast one, while the server hangs"); expect.equal(near(0.5, 12 * 0.1, DT), false, "a man who runs, after it hung")
			-- A dash and a throw that begin there: there is no step before that one could go by.
			local move = require(Core.Weapons).get("StalkerClaws").moves.Drop
			local dash = { kind = "Attack", weapon = "StalkerClaws", move = "Drop", startup = move.startup, duration = move.startup + move.active + move.recovery }
			expect.equal(near(DT, 0, DT, dash, move.startup - 0.1), false, "it still winds up"); expect.equal(near(DT, 0, DT, dash, move.startup - 0.005), true, "its first step")
			expect.equal(near(DT, 0, DT, dash, move.startup, 0, 4), false, "still out of reach"); expect.equal(near(DT, 0, 0.5, dash, move.startup, 0, 4), true, "a long step gets there")
			expect.equal(near(DT, 0, DT, { kind = "Stagger", move = "Thrown", yaw = 0, duration = Locomotion.THROW.time }, 0, math.pi), true, "thrown")
			expect.equal(near(DT, 0, DT, { kind = "Roll", yaw = 0 }, 0), false, "a roll begins")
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
			expect.equal(#find(GateMotion.TAG), 8); expect.equal(#find(GateMotion.GLOW), 8)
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

	t.test("view: every door opens the way its piece says and shuts again, bars and leaves, whichever way the gate looks", function()
		local ArenaView = require(game:GetService("StarterPlayer").StarterPlayerScripts.ArenaView)
		local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
		local ArenaPiece = require(Lab.ArenaPiece)
		local told = {}
		for _, name in { "Gate", "FortGate", "SideDoor", "HallDoor", "HallUpperDoor", "HallDock", "BlastDoor", "ShaftDoor", "Cleft" } do
			local at = CFrame.new(40, 7, -90) * CFrame.Angles(0, 0.8, 0)
			local gate = ArenaPiece.build(name, at)
			local folder = Instance.new("Folder"); gate.Parent = folder
			gate:SetAttribute("Up", false); gate:SetAttribute("Since", 0)
			local heard = {}
			local view = ArenaView.new(nil, { play = function(_, what) table.insert(heard, what) end }, function(tag) return if tag == GateMotion.TAG then { gate } else {} end)
			local rest, moving = {}, {}
			for _, d in gate:GetDescendants() do
				if d:IsA("BasePart") then
					rest[d] = d.CFrame
					local group = d.Parent
					local move = { by = group:GetAttribute("by"), about = group:GetAttribute("about"), axis = group:GetAttribute("axis"), turn = group:GetAttribute("turn") }
					if group ~= gate and (move.by or move.turn) then
						moving[d] = at * HazardMotion.moved(move, 1) * at:Inverse() * d.CFrame
					elseif group.Name == "Grille" then
						moving[d] = d.CFrame + Vector3.yAxis * GateMotion.LIFT
					end
				end
			end
			expect.truthy(next(moving) ~= nil, `{name}: something of it moves`)
			local function run(since, seconds) for i = 0, math.round(seconds * 60) do view:frame(since + i / 60) end end
			local function off(part, wanted) return (part.CFrame.Position - wanted.Position).Magnitude + (part.CFrame.LookVector - wanted.LookVector).Magnitude end
			run(100, 0.1)
			for d, home in rest do expect.near(off(d, home), 0, 1e-3, `{name}: shut`) end
			gate:SetAttribute("Up", true); gate:SetAttribute("Since", 200); run(200, GateMotion.RISE + 0.1)
			local count = 0
			for d, home in rest do expect.near(off(d, moving[d] or home), 0, 1e-2, `{name}: {d.Name} when it is open`); count += if moving[d] then 1 else 0 end
			local opened = #heard; expect.truthy(opened > 0, `{name}: it is heard`)
			gate:SetAttribute("Up", false); gate:SetAttribute("Since", 300); run(300, GateMotion.FALL + 0.1)
			for d, home in rest do expect.near(off(d, home), 0, 1e-2, `{name}: shut again`) end
			expect.truthy(#heard > opened, `{name}: it is heard as it shuts`)
			table.insert(told, `{name} {count}`)
		end
		return `parts that move: {table.concat(told, ", ")}`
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
