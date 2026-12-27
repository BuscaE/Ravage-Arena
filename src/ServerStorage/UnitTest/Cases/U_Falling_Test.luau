--!native
-- Over the edge: who falls and who does not, how long it takes, what becomes of a blow under way, where it ends, and for whom it
-- counts. On the real ground of the arenas.
return function(t)
	if not t.here then return end -- needs the rays of the local runner
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local CombatState = require(Core.CombatState)
	local Falling, Kit, Locomotion, Pose = require(Core.Falling), require(Core.Kit), require(Core.Locomotion), require(Core.Pose)
	local Arena, ArenaPlace, Legs = require(Lab.Arena), require(Lab.ArenaPlace), require(Lab.Legs)
	local Configure = require(Lab.Arenas.Configure)
	local Nexus, Wasteland = require(Lab.Arenas.Nexus), require(Lab.Arenas.Wasteland)
	local Hazards = require(Lab.Hazards.Hazards)
	local VoxelGrid = require(Core.VoxelGrid)
	local Spread = require(Lab.Modes.Spread)
	local expect = t.expect
	local DT = 1 / 60
	local FLAT = Vector3.new(1, 0, 1)
	local CENTER = CFrame.new(300, 40, -200) * CFrame.Angles(0, 0.3, 0)

	-- An arena as it is played. s.put(kit, at, looks, more): a body on its own legs, in studs of the arena.
	local function with(theme, layout, run, traps)
		local folder, bodies = Instance.new("Folder"), Instance.new("Folder")
		folder.Parent, bodies.Parent = workspace, workspace
		local configuration = table.clone(Configure.of(theme, layout))
		configuration.traps = traps or {}
		local place = ArenaPlace.build(configuration, CENTER, folder, { light = false })
		t.here.look(folder)
		local s = { layout = layout, now = 0, died = {}, impacts = {}, place = place, fighters = {} }
		s.arena = Arena.new(bodies, { looseCubes = false })
		s.arena.walls, s.arena.ground = { bodies }, place.floor
		s.hazards = Hazards.new(s.arena, { now = function() return s.now end })
		s.hazards:start({ configuration = configuration, center = CENTER })
		s.arena.listener = {
			died = function(f, cause, by, what) s.died[f] = { cause = cause, by = by, what = what, at = s.now } end,
			impact = function(e) table.insert(s.impacts, e) end,
		}
		function s.put(kit, at, looks, more)
			local from = CENTER:PointToWorldSpace(at)
			local options = more or {}
			options.kit, options.frame = Kit.get(kit), CFrame.lookAt(from, from + CENTER:VectorToWorldSpace(looks))
			local f = s.arena:spawn(options)
			table.insert(s.fighters, f)
			s[f] = Legs.new(f.character, { falls = true, exclude = s.arena.walls, group = s.arena.group, ground = function() return s.arena.ground end, others = function()
				local list = {}
				for _, other in s.arena.fighters do table.insert(list, other.character) end
				return list
			end })
			return f, s[f]
		end
		function s.at(f) return CENTER:PointToObjectSpace(Falling.feet(f.character.now)) end
		function s.push(f, way) f.character.push = CENTER:VectorToWorldSpace(way) end
		function s.run(seconds, each)
			for _ = 1, math.round(seconds / DT) do
				s.now += DT
				s.hazards:step()
				s.arena:step(DT)
				if each and each() then return true end
			end
			return false
		end
		local ok, result = pcall(run, s)
		s.hazards:clear(); s.arena:clear(); place:clear()
		t.here.look(Instance.new("Folder"))
		folder:Destroy(); bodies:Destroy()
		if not ok then error(result, 0) end
		return result
	end
	local function doing(f) local a = f.character.now.action; return a and (a.move or a.kind) end

	-- A place on a deck, a direction in which nothing is in the way to its edge, and beyond that only the shaft. How far it is there.
	local SPOTS = {
		TheCore = { Vector3.new(20, 0, 8), Vector3.new(1, 0, 1).Unit }, TwinDecks = { Vector3.new(38, 0, 16), Vector3.new(0, 0, 1) },
		TheGrid = { Vector3.new(20, 0, 20), Vector3.new(1, 0, 0) },
	}
	local function shore(s)
		local from, way = table.unpack(SPOTS[s.layout])
		local params, far = RaycastParams.new(), 0
		params.FilterDescendantsInstances = s.arena.walls
		while workspace:Raycast(CENTER:PointToWorldSpace(from + way * far + Vector3.yAxis), Vector3.yAxis * -4, params) do far += 0.05 end
		expect.truthy(far > 9 and far < 14, `the deck is not what it was: {far}`)
		return from, way, far
	end

	t.test("falling: the rule: distance, time, what is seen, and how hard it ends", function()
		local function nothing() return nil end
		local fall = Falling.new(0, Vector3.new(1, 0, 0), 0)
		expect.near(fall.drift.X, Falling.SLIDE, 1e-6, "it comes off the edge")
		for _ = 1, 60 do expect.equal(Falling.step(fall, DT, nothing), false) end
		expect.near(fall.feet, -30, 1e-6, "after a second")
		local y, air = Falling.shown(fall, nothing)
		expect.near(y + air, fall.feet, 1e-9); expect.equal(air, Falling.REACH)
		-- however long the steps are, it lands on the floor and at the same speed
		for _, dt in { 1 / 240, 1 / 60, 0.1, 0.5 } do
			local f = Falling.new(0, Vector3.zero, 0)
			local n = 0
			local function floor(feet, reach) return if feet >= -20 and feet - reach <= -20 then -20 else nil end
			while not Falling.step(f, dt, floor) do n += 1; expect.truthy(n < 1000, "it goes through the floor") end
			expect.equal(f.feet, -20); expect.near(Falling.depth(f), 20, 1e-6)
		end
		expect.equal(Falling.stagger(4), 0); expect.near(Falling.stagger(10), 0.625, 1e-6); expect.equal(Falling.stagger(60), 1)
		expect.near(Falling.depth(Falling.new(3, Vector3.zero, 60)), 30, 1e-6, "with a speed it has fallen already")
	end)

	t.test("falling: the machine: it breaks off everything, and what was cut short goes on after it", function()
		local caps = { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = "Sword", hand = "RightArm" }
		local function machine() local m = CombatState.new(); CombatState.update(m, 0, caps); return m end
		local m = machine()
		expect.truthy(CombatState.request(m, { kind = "Attack", move = "Slash" }, 0, caps))
		CombatState.interrupt(m, { kind = "Falling" }, 0.2)
		expect.equal(m.action.move, "Falling"); expect.equal(m.action.from.kind, "Attack")
		CombatState.interrupt(m, { kind = "Falling" }, 0.3); expect.equal(m.since, 0.2, "once")
		for _, kind in { "Hit", "Knockdown", "Wall", "Clash" } do CombatState.interrupt(m, { kind = kind, duration = 1 }, 0.3) end
		expect.equal(m.action.move, "Falling")
		expect.equal(CombatState.request(m, { kind = "Attack", move = "Slash" }, 0.3, caps), false)
		expect.equal(CombatState.request(m, { kind = "Roll", yaw = 0 }, 0.3, caps), false)
		local less = table.clone(caps); less.limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = false }
		CombatState.update(m, 0.4, less); expect.equal(m.action.move, "Falling", "a leg less does not end it")
		CombatState.interrupt(m, { kind = "Landed", duration = 0 }, 0.5); expect.equal(m.action, nil, "it goes on")
		CombatState.interrupt(m, { kind = "Landed", duration = 1 }, 0.5); expect.equal(m.action, nil, "nobody lands who did not fall")
		-- a high fall
		CombatState.interrupt(m, { kind = "Falling" }, 1); CombatState.interrupt(m, { kind = "Landed", duration = 0.6 }, 2)
		expect.equal(m.action.move, "Landing"); expect.near(m.action.duration, 0.6, 1e-9)
		-- a stagger goes on
		m = machine()
		CombatState.interrupt(m, { kind = "Hit", duration = 1 }, 0); CombatState.interrupt(m, { kind = "Falling" }, 0.1)
		CombatState.interrupt(m, { kind = "Landed", duration = 0 }, 0.5)
		expect.near(m.action.duration, 0.5, 1e-9, "the rest of the blow")
		-- a throw that ends over nothing: it lies there, and is not knocked down twice
		m = machine()
		CombatState.interrupt(m, { kind = "Thrown", yaw = 1 }, 0); CombatState.update(m, 0.71, caps); expect.equal(m.action.move, "Knockdown")
		CombatState.interrupt(m, { kind = "Falling" }, 0.71); CombatState.interrupt(m, { kind = "Landed", duration = 0.4 }, 1.5)
		expect.equal(m.action.move, "Knockdown"); expect.equal(m.action.yaw, 1); expect.truthy(m.steady > 1.5 + CombatState.KNOCKDOWN)
	end)

	for _, layout in { "TheCore", "TwinDecks", "TheGrid" } do
		t.test(`falling: {layout}: nobody walks, rolls or dashes over an edge by themselves`, function()
			return with(Nexus, layout, function(s)
				local from, way, far = shore(s)
				local told = {}
				for _, case in { { "Player", "Longsword" }, { "Player", "Longsword", "Roll" }, { "Ravager", nil, "Ram" }, { "Stalker", nil, "Pounce" }, { "Colossus" } } do
					local f, legs = s.put(case[1], from + way * (far - 6), way, { weapon = case[2] })
					legs:steer(CENTER:VectorToWorldSpace(way))
					s.run(0.1)
					if case[3] == "Roll" then expect.truthy(s.arena:request(f, { kind = "Roll", yaw = math.pi }))
					elseif case[3] then expect.truthy(s.arena:request(f, { kind = "Attack", move = case[3], pitch = 0 }), case[3]) end
					local worst = 0
					s.run(3, function()
						expect.truthy(doing(f) ~= "Falling", `{case[1]} {case[3] or "walks"} over it`)
						worst = math.max(worst, (s.at(f) - from):Dot(way))
					end)
					expect.truthy(worst < far, "beyond"); expect.truthy(worst > far - 2, `{case[1]} {case[3] or ""} stops {far - worst} before it`)
					expect.near(s.at(f).Y, 0, 0.05)
					table.insert(told, string.format("%s %.1f", case[3] or case[1], far - worst))
					s.arena:remove(f)
				end
				return table.concat(told, ", ") .. " studs before it"
			end)
		end)

		t.test(`falling: {layout}: pushed over the edge: its blow broken off, seen to fall, gone in the dark, and it counts`, function()
			return with(Nexus, layout, function(s)
				local from, way, far = shore(s)
				local f = s.put("Player", from + way * (far - 0.8), way, { weapon = "Longsword" })
				local by = s.put("Player", from + way * (far - 5), way, { weapon = "Longsword" })
				s.run(0.1)
				expect.truthy(s.arena:request(f, { kind = "Attack", move = f.character and "Slash", pitch = 0 }))
				s.run(0.1)
				f.wronged = { by = by, at = s.arena.clock }
				s.push(f, way * 14)
				expect.truthy(s.run(0.5, function() return doing(f) == "Falling" end), "it falls")
				local began, last, deep = s.now, s.at(f).Y, 0
				s.run(3, function()
					if s.died[f] then return true end
					local y = s.at(f).Y
					expect.truthy(y <= last + 1e-6, "it never rises"); expect.truthy(last - y < 75 * DT + 0.1, "nor jumps")
					expect.equal(doing(f), "Falling")
					last, deep = y, math.min(deep, y)
					return false
				end)
				local d = s.died[f]
				expect.truthy(d, "it is over"); expect.equal(d.what, "Abyss"); expect.equal(d.by, by)
				expect.truthy(deep < -50, "whole until it is in the dark")
				expect.truthy(d.at - began > 1 and d.at - began < 1.6, `{d.at - began} s`)
				s.run(1)
				for _, structure in s.arena.world.structures do
					expect.truthy(structure.view.root.CFrame.Position.Y > CENTER.Y - 60 or structure ~= f.character.structure, "nothing lies down there")
				end
				return string.format("%.2f s, seen down to %.0f", d.at - began, deep)
			end)
		end)
	end

	t.test("falling: nothing that lies under an edge holds anybody up, or keeps them alive, unless it belongs to the arena", function()
		return with(Nexus, "TheGrid", function(s)
			local from, way, far = shore(s)
			local under = CENTER:PointToWorldSpace(from + way * far)
			-- a floor nobody has taken away, and what may lie or stand on it; boxes a test puts up belong to nothing
			table.insert(t.here.walls, { CFrame = CFrame.new(under - Vector3.yAxis * 28), Size = Vector3.new(400, 16, 400) }) -- top 20 below
			for i = 1, 5 do table.insert(t.here.walls, { CFrame = CFrame.new(under + CENTER:VectorToWorldSpace(way) * (i * 3) - Vector3.yAxis * (17 + i)), Size = Vector3.new(3, 2, 12) }) end
			local told = {}
			for _, kit in { "Player", "Brute", "Stalker", "Ravager", "Colossus" } do
				local f = s.put(kit, from + way * (far - 0.8), way, {})
				s.run(0.1); s.push(f, way * 60)
				expect.truthy(s.run(0.8, function() return doing(f) == "Falling" end), `{kit} falls`)
				local began, slowest, last = s.now, math.huge, s.at(f).Y
				s.run(3, function()
					if s.died[f] then return true end
					local y = s.at(f).Y
					if s.now - began > 0.5 then slowest = math.min(slowest, (last - y) / DT) end
					last = y
					return false
				end)
				expect.truthy(s.died[f], `{kit} stands at {s.at(f).Y}, alive`); expect.equal(s.died[f].what, "Abyss")
				expect.truthy(s.died[f].at - began < 1.6, `{s.died[f].at - began} s`); expect.truthy(slowest > 25, `held up: {slowest} studs/s`)
				table.insert(told, string.format("%s %.2f s", kit, s.died[f].at - began))
				s.arena:remove(f)
			end
			table.clear(t.here.walls)
			return table.concat(told, ", ")
		end)
	end)

	t.test("falling: whatever keeps somebody in the air, after two seconds they are gone; and whoever is that deep is, without falling", function()
		return with(Nexus, "TheCore", function(s)
			local f = s.put("Player", Vector3.new(20, 0, 8), Vector3.xAxis, { weapon = "Longsword" })
			local g = s.put("Player", Vector3.new(20, 0, 2), Vector3.xAxis, { weapon = "Longsword" })
			s.run(0.1)
			local at = f.character.now.frame - Vector3.yAxis * 12
			f.character.drive = function() return at, 0 end -- it hangs there
			CombatState.interrupt(f.machine, { kind = "Falling" }, s.arena.clock)
			local began = s.now
			s.run(1.9); expect.equal(f.status.alive, true)
			s.run(0.2); expect.equal(f.status.alive, false); expect.equal(s.died[f].what, "Abyss")
			local deep = g.character.now.frame - Vector3.yAxis * 60
			g.character.drive = function() return deep, 0 end -- it stands there
			s.run(0.1); expect.equal(g.status.alive, false); expect.equal(s.died[g].what, "Abyss")
			return string.format("%.2f s", s.died[f].at - began)
		end)
	end)

	t.test("falling: nothing of the arena lies under the edges of the Nexus either, until long after somebody is gone", function()
		local told = {}
		for _, layout in Nexus.layouts do
			with(Nexus, layout.name, function(s)
				local spots, found = 0, {}
				for x = -60, 60, 2 do for z = -60, 60, 2 do
					local from = CENTER:PointToWorldSpace(Vector3.new(x + 0.13, 0, z + 0.21))
					if s.place:within(from) or not workspace:Raycast(from + Vector3.yAxis * 2, Vector3.yAxis * -5, RaycastParams.new()) then
						spots += 1
						local hit = workspace:Raycast(from - Vector3.yAxis * 3, Vector3.yAxis * -70, RaycastParams.new())
						if hit and not workspace:Raycast(from + Vector3.yAxis * 2, Vector3.yAxis * -5, RaycastParams.new()) then table.insert(found, `{hit.Instance.Name} {CENTER:PointToObjectSpace(hit.Position)}`) end
					end
				end end
				expect.equal(#found, 0, table.concat(found, ", "):sub(1, 400))
				table.insert(told, `{layout.name} {spots}`)
			end)
		end
		return table.concat(told, ", ") .. " places"
	end)

	t.test("falling: from how far a push takes whom over the edge", function()
		return with(Nexus, "TheCore", function(s)
			local from, way, far = shore(s)
			local told = {}
			for _, kit in { "Player", "Brute", "Stalker", "Ravager", "Colossus" } do
				for name, shove in { Boot = 12, Hammer = 18, Titan = 30 } do
					local reach = 0
					for d = 0.1, 6, 0.3 do
						local f = s.put(kit, from + way * (far - d), way, {})
						s.run(DT)
						s.push(f, way * shove / (f.character.kit.weight or 1))
						if s.run(1, function() return doing(f) == "Falling" end) then reach = d end
						s.arena:remove(f)
						if reach < d then break end
					end
					table.insert(told, string.format("%s %s %.1f", kit, name, reach))
					if kit == "Colossus" then expect.equal(reach, 0, name) end
					if kit == "Player" then expect.truthy(reach > 0.9, name) end
				end
			end
			return table.concat(told, ", ")
		end)
	end)

	t.test("falling: a real kick: who is struck in the middle of a blow goes over, and it is the kicker's", function()
		return with(Nexus, "TwinDecks", function(s)
			local from, way, far = shore(s)
			local f = s.put("Player", from + way * (far - 1), -way, { weapon = "Longsword" })
			local by = s.put("Player", from + way * (far - 4), way, { weapon = "Longsword" })
			s.run(0.1)
			expect.truthy(s.arena:request(by, { kind = "Attack", move = "Kick", pitch = 0 }))
			expect.truthy(s.run(1, function() return doing(f) == "Falling" end), "over")
			expect.truthy(s.run(3, function() return s.died[f] ~= nil end))
			expect.equal(s.died[f].by, by); expect.equal(s.died[f].what, "Abyss")
			expect.equal(by.status.alive, true); expect.near(s.at(by).Y, 0, 0.05)
		end)
	end)

	t.test("falling: a swing that the fall breaks off keeps what it has cut", function()
		return with(Nexus, "TheCore", function(s)
			local from, way, far = shore(s)
			local side = Vector3.new(-way.Z, 0, way.X)
			local f = s.put("Player", from + way * (far - 0.6), side, { weapon = "Longsword" })
			local victim = s.put("Player", from + way * (far - 0.8) + side * 4, -side, { weapon = "Longsword" })
			local cut = 0
			s.arena.listener.damaged = function(who, cells) if who == victim then cut += #cells end end
			s.run(0.1)
			expect.truthy(s.arena:request(f, { kind = "Attack", move = "Slash", pitch = 0 }))
			local pushed = false
			expect.truthy(s.run(2, function()
				local a = f.character.attack
				if not pushed and a and next(s.arena.world.contacts[a] or {}) then pushed = true; s.push(f, way * 40) end
				return doing(f) == "Falling"
			end), "it falls")
			expect.truthy(pushed, "in the middle of its cut")
			s.run(0.1)
			expect.truthy(cut > 0, "the cut counts")
			return `{cut} voxels`
		end)
	end)

	t.test("falling: thrown over the edge by the Ravager, and it counts for it", function()
		return with(Nexus, "TheCore", function(s)
			local from, way, far = shore(s)
			local beast = s.put("Ravager", from + way * (far - 9), way)
			local man = s.put("Player", from + way * (far - 3.5), -way, { weapon = "Longsword" })
			s.run(0.1)
			expect.truthy(s.arena:request(beast, { kind = "Attack", move = "Seize", pitch = 0 }))
			expect.truthy(s.run(1.5, function() return man.heldBy ~= nil end), "it has got them")
			expect.truthy(s.run(4, function() return doing(man) == "Thrown" end), "thrown")
			local last, fast = s.at(man), 0
			expect.truthy(s.run(1.5, function() return doing(man) == "Falling" end), "it goes on as a fall")
			expect.truthy((s.at(man) - from):Dot(way) > far, "beyond the edge")
			last = s.at(man)
			s.run(0.1, function() local p = s.at(man); fast = math.max(fast, (last.Y - p.Y) / DT); last = p end)
			expect.truthy(fast > 25, `with the speed of the throw, not from rest: {fast}`)
			expect.truthy(s.run(3, function() return s.died[man] ~= nil end), "gone")
			expect.equal(s.died[man].what, "Abyss"); expect.equal(s.died[man].by, beast)
			expect.equal(beast.status.alive, true)
		end)
	end)

	t.test("falling: whoever holds somebody and falls lets go of them", function()
		return with(Nexus, "TheCore", function(s)
			local from, way, far = shore(s)
			local beast = s.put("Ravager", from + way * (far - 1), -way)
			local man = s.put("Player", from + way * (far - 6.5), way, { weapon = "Longsword" })
			s.run(0.1)
			expect.truthy(s.arena:request(beast, { kind = "Attack", move = "Seize", pitch = 0 }))
			expect.truthy(s.run(1.5, function() return man.heldBy ~= nil end), "it has got them")
			s.push(beast, way * 60)
			expect.truthy(s.run(1, function() return doing(beast) == "Falling" end), "it falls")
			s.run(0.1)
			expect.equal(man.heldBy, nil); expect.equal(beast.grip, nil)
			s.run(3)
			expect.truthy(s.died[beast]); return if man.status.alive then "the man lives" else "both are gone"
		end)
	end)

	t.test("falling: into the crater: down the slope on their feet, out of a throw onto their back, and on again", function()
		return with(Wasteland, "TheCrater", function(s)
			local way = Vector3.new(0, 0, 1)
			local f, legs = s.put("Player", Vector3.new(0, 0, -27), way, { weapon = "Longsword" })
			s.run(0.1); s.push(f, way * 18); legs:steer(CENTER:VectorToWorldSpace(way))
			s.run(1.6, function() expect.truthy(doing(f) ~= "Falling", "a slope is no drop") end)
			expect.near(s.at(f).Y, -4, 0.3)
			local g = s.put("Player", Vector3.new(5, 0, -27), way, { weapon = "Longsword" })
			s.run(0.1)
			CombatState.interrupt(g.machine, { kind = "Thrown", yaw = math.pi }, s.arena.clock)
			expect.truthy(s.run(1.2, function() return doing(g) == "Knockdown" end), "it lies there")
			s.run(3)
			expect.equal(doing(g), nil); expect.equal(g.status.alive, true); expect.truthy(s.at(g).Y < -1 and s.at(g).Y > -4.3)
			expect.equal(next(s.died), nil)
		end)
	end)

	t.test("falling: whoever cuts a corner of a bridge walks along its edge onto the deck; straight out nobody creeps, and nobody walks over", function()
		local told = with(Nexus, "TwinDecks", function(s)
			-- where one stood for a minute in a match, 0.8 before the deck, and wanted past the corner
			local from, wish = Vector3.new(-21.7, 0, -28.8), Vector3.new(-0.51, 0, 0.68)
			local told = {}
			for _, kit in { "Player", "Brute", "Stalker" } do
				local f, legs = s.put(kit, from, wish)
				legs:steer(CENTER:VectorToWorldSpace(wish))
				local began = s.now
				expect.truthy(s.run(6, function() return s.at(f).Z > -26 end), `{kit} stands at {s.at(f)}`)
				table.insert(told, string.format("%s %.1f s", kit, s.now - began))
				expect.equal(doing(f), nil); s.arena:remove(f)
			end
			return table.concat(told, ", ")
		end)
		return with(Nexus, "TheGrid", function(s) -- every way that leads out over a straight edge, on foot
			local place, way, far = shore(s)
			local crept = 0
			for _, kit in { "Player", "Stalker" } do
				for angle = -80, 80, 20 do
					local out = CFrame.Angles(0, math.rad(angle), 0) * way
					local f, legs = s.put(kit, place + way * (far - 2), out)
					legs:steer(CENTER:VectorToWorldSpace(out))
					s.run(2); local at = s.at(f); s.run(2)
					expect.truthy(f.status.alive and doing(f) ~= "Falling" and s.at(f).Y > -0.5, `{kit} walked over it at {angle} degrees`)
					if angle == 0 then
						crept = math.max(crept, ((s.at(f) - at) * FLAT).Magnitude)
						expect.truthy(math.abs((s.at(f) - place):Dot(way:Cross(Vector3.yAxis))) < 0.8, `{kit} went aside to {s.at(f)}`)
					end
					s.arena:remove(f)
				end
			end
			expect.truthy(crept < 0.05, `it creeps {crept} studs in 2 s`)
			return told
		end)
	end)

	t.test("falling: a shelf of 4 is taken in stride, one of 9 is not", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false }); arena.walls = { folder }
		table.insert(t.here.walls, { CFrame = CFrame.new(0, -1, 0), Size = Vector3.new(10, 2, 10) }) -- top 0, edges at 5
		table.insert(t.here.walls, { CFrame = CFrame.new(20, -5, 0), Size = Vector3.new(30, 2, 10) }) -- top -4
		table.insert(t.here.walls, { CFrame = CFrame.new(-20, -10, 0), Size = Vector3.new(30, 2, 10) }) -- top -9
		local told = {}
		for _, case in { { 1, -4, 0 }, { -1, -9, 0.575 } } do
			local f = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(4.4 * case[1], 0, 0), weapon = "Longsword" })
			Legs.new(f.character, { falls = true, exclude = arena.walls })
			arena:step(DT); f.character.push = Vector3.new(14 * case[1], 0, 0)
			local fell, landed, longest = 0, false, 0
			for _ = 1, 120 do
				arena:step(DT)
				if doing(f) == "Falling" then fell += DT end
				if doing(f) == "Landing" then longest += DT end
			end
			expect.near(f.character.now.frame.Y, case[2], 1e-3); expect.equal(f.character.now.air, 0); expect.equal(doing(f), nil)
			expect.near(fell, math.sqrt(-2 * case[2] / Locomotion.GRAVITY), 0.04); expect.near(longest, case[3], 0.03)
			table.insert(told, string.format("%d studs in %.2f s, %.2f s to recover", -case[2], fell, longest))
		end
		table.clear(t.here.walls); arena:clear(); folder:Destroy()
		return table.concat(told, "; ")
	end)

	t.test("falling: nothing of the body jumps where a throw becomes a fall, nor where that meets the ground", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false }); arena.walls = { folder }
		table.insert(t.here.walls, { CFrame = CFrame.new(0, -1, 0), Size = Vector3.new(20, 2, 20) }) -- top 0, edges at 10
		table.insert(t.here.walls, { CFrame = CFrame.new(40, -10, 0), Size = Vector3.new(60, 2, 40) }) -- top -9
		local told, worst = {}, 0
		for _, kit in { "Player", "Brute" } do
			local f = arena:spawn({ kit = Kit.get(kit), frame = CFrame.new(2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), weapon = "Longsword" })
			local c = f.character
			Legs.new(c, { falls = true, exclude = arena.walls })
			arena:step(DT)
			CombatState.interrupt(f.machine, { kind = "Thrown", yaw = math.pi }, arena.clock)
			local last, steps, before, seen, label = nil, nil, nil, {}, {} -- label: what it did in the frames before this one
			local most, at_ = 0, ""
			for _ = 1, 150 do
				arena:step(DT)
				local state = c.now
				local corner, poses = Pose.solve(c.kit, c.rig, c.center, state)
				local feet = Falling.feet(state) + Vector3.yAxis * (if doing(f) == "Falling" then 0 else math.max(0, state.air))
				local now, step = {}, {}
				for i, bone in c.rig.bones do now[i] = corner * poses[i] * bone.pivot - feet end
				if last then for i, p in now do step[i] = (p - last[i]).Magnitude end end
				if steps and before then
					for i, d in steps do
						local jump = d - math.max(before[i] or d, step[i])
						if jump > most and label[1] ~= label[3] then most, at_ = jump, `{c.rig.bones[i].name} in {label[1]} > {label[3]}` end
					end
				end
				before, steps, last = steps, if last then step else nil, now
				label = { label[2], label[3], doing(f) or "free" }
				seen[doing(f) or "free"] = true
			end
			expect.truthy(seen.Thrown and seen.Falling and seen.Knockdown, kit); expect.near(c.now.frame.Y, -9, 1e-3)
			table.insert(told, string.format("%s %.2f (%s)", kit, most, at_))
			worst = math.max(worst, most)
			arena:remove(f)
		end
		table.clear(t.here.walls); arena:clear(); folder:Destroy()
		expect.truthy(worst < 0.2, table.concat(told, "; "))
		return table.concat(told, "; ")
	end)

	t.test("falling: a Stalker that leaps off a wall stops at the edge; struck in the air it flies on over it; and so does who is kicked down", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false }); arena.walls = { folder }
		table.insert(t.here.walls, { CFrame = CFrame.new(-5, -1, 0), Size = Vector3.new(30, 2, 60) }) -- top 0, edge at x = 10
		table.insert(t.here.walls, { CFrame = CFrame.new(40, -10, 0), Size = Vector3.new(60, 2, 60) }) -- top -9
		table.insert(t.here.walls, { CFrame = CFrame.new(-3.8, 10, 0), Size = Vector3.new(2, 20, 40) }) -- its near face at x = -2.8
		local told = {}
		local function leap(struck)
			local f = arena:spawn({ kit = Kit.get("Stalker"), frame = CFrame.new() * CFrame.Angles(0, -math.pi / 2, 0) })
			Legs.new(f.character, { falls = true, exclude = arena.walls })
			for _ = 1, 6 do arena:step(DT) end
			local ok, why = arena:request(f, { kind = "Attack", move = "Drop", pitch = 0 }); expect.truthy(ok, why)
			local top, fell, hit, far = 0, false, false, 0
			for _ = 1, 60 * 5 do
				arena:step(DT)
				local c = f.character.now
				top, far = math.max(top, c.air), math.max(far, c.frame.X)
				if struck and not hit and c.frame.X > 6 then hit = true; f.character.push = Vector3.xAxis * 40 end
				if doing(f) == "Falling" then fell = true; expect.truthy(c.frame.X > 10, "not before the edge") end
			end
			expect.near(top, 8.5, 0.1, "it was up there"); expect.equal(f.status.alive, true); expect.equal(f.character.now.air, 0)
			local y = f.character.now.frame.Y
			arena:remove(f)
			return fell, far, y
		end
		local fell, far, y = leap(false)
		expect.equal(fell, false); expect.near(y, 0, 1e-3); expect.truthy(far > 9 and far < 10, far)
		table.insert(told, string.format("%.1f studs before it", 10 - far))
		fell, far, y = leap(true)
		expect.equal(fell, true); expect.near(y, -9, 1e-3)
		table.insert(told, string.format("struck: %.1f beyond", far - 10))
		local man = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(9, 0, 0), weapon = "Longsword" })
		Legs.new(man.character, { falls = true, exclude = arena.walls })
		arena:step(DT)
		CombatState.interrupt(man.machine, { kind = "Knockdown", yaw = math.pi }, arena.clock); man.character.push = Vector3.xAxis * 18 -- Drive
		local seen = {}
		for _ = 1, 60 * 4 do arena:step(DT); seen[doing(man) or "free"] = true end
		expect.truthy(seen.Falling and seen.free, "over, and up again"); expect.near(man.character.now.frame.Y, -9, 1e-3)
		table.clear(t.here.walls); arena:clear(); folder:Destroy()
		return table.concat(told, "; ")
	end)

	t.test("falling: a pit that opens takes who stands on it, and its stakes get them at the bottom", function()
		local size = Vector3.new(8, 7, 8)
		local trap = { id = "Pit", kind = "SpikePit", at = CFrame.new(300, 0, 300), size = size }
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false }); arena.walls = { folder }
		local now, died, lost = 0, {}, 0
		local hazards = Hazards.new(arena, { now = function() return now end })
		hazards:start({ configuration = { traps = { trap } }, center = CFrame.identity })
		arena.listener = { died = function(f, _, by, what) died[f] = { what = what, by = by } end, damaged = function(_, cells) lost += #cells end }
		local pit = hazards.traps[1]
		local walls = t.here.walls
		walls[1] = { CFrame = trap.at * CFrame.new(0, -size.Y - 1, 0), Size = Vector3.new(8, 2, 8) }
		local lid = { CFrame = trap.at * CFrame.new(0, -0.5, 0), Size = Vector3.new(8, 1, 8) }
		walls[2] = lid
		local f = arena:spawn({ kit = Kit.get("Player"), frame = trap.at, weapon = "Longsword" })
		Legs.new(f.character, { falls = true, exclude = arena.walls })
		local fell, early = 0, 0
		for _ = 1, 60 * 20 do
			now += DT
			hazards:step()
			local open = pit.state == "Activation" or pit.state == "Active" or pit.state == "Deactivation"
			walls[2] = if open then nil else lid
			arena:step(DT)
			if doing(f) == "Falling" then
				fell += DT
				if Falling.feet(f.character.now).Y > -size.Y + 1 then early = lost end
			end
			if open and pit.state == "Deactivation" then break end
		end
		table.clear(walls)
		expect.near(fell, math.sqrt(2 * size.Y / Locomotion.GRAVITY), 0.05); expect.equal(early, 0, "nothing on the way down")
		expect.truthy(lost > 0, "the stakes")
		hazards:clear(); arena:clear(); folder:Destroy()
		return string.format("%.2f s down, %d voxels, %s", fell, lost, if died[f] then "dead" else "alive")
	end)

	for _, name in { "Colosseum", "Underground", "Wasteland", "Nexus" } do
		t.test(`falling: {name}: everywhere somebody is put there is ground under them`, function()
			local theme = require(Lab.Arenas:FindFirstChild(name))
			local wrong, all = {}, 0
			for _, layout in theme.layouts do
				with(theme, layout.name, function(s)
					local params = RaycastParams.new()
					local function look(what, frame)
						all += 1
						local hit = workspace:Raycast(frame.Position + Vector3.yAxis * 1.6, Vector3.yAxis * -(1.6 + Falling.REACH), params)
						if not hit or math.abs(hit.Position.Y - frame.Position.Y) > 0.6 then
							table.insert(wrong, `{layout.name} {what} {if hit then string.format("%.1f lower", frame.Position.Y - hit.Position.Y) else "nothing"}`)
						end
					end
					for i, frame in s.place.starts do look(`start {i}`, frame) end
					for i, frame in s.place.configuration.duel or {} do look(`duel {i}`, CENTER * frame) end
					for i, gate in s.place.gates do
						for k, w in gate.entrance.waiting do look(`gate {i} place {k}`, gate.frame * w.at) end
					end
					for i, spot in Spread.spots(s.place.configuration, s.place.grid) do look(`spot {i}`, CENTER * CFrame.new(spot)) end
				end)
			end
			expect.equal(#wrong, 0, table.concat(wrong, ", "):sub(1, 500))
			return `{all} places`
		end)
	end

	t.test("falling: what comes off somebody and a dropped weapon do not lie about in the dark", function()
		return with(Nexus, "TheCore", function(s)
			local world = s.arena.world
			local f = s.put("Player", Vector3.new(20, 0, 20), Vector3.xAxis, { weapon = "Longsword" })
			s.run(0.1)
			local before = #world.structures
			local function piece()
				local grid = VoxelGrid.new(2, 2, 2, 0.3)
				for x = 0, 1 do for y = 0, 1 do for z = 0, 1 do grid:fill(x, y, z, 1, 1) end end end
				return grid
			end
			local part = Instance.new("Model"); part.Parent = s.arena.world.folder
			local handle = Instance.new("Part"); handle.Parent = part; part.PrimaryPart = handle
			handle.CFrame = CENTER * CFrame.new(0, -70, 0)
			world:drop(part, "Longsword")
			local left = world:spawn(piece(), CENTER * CFrame.new(0, -70, 0), false, true)
			local near = world:spawn(piece(), CENTER * CFrame.new(0, -20, 0), false, true)
			expect.equal(#world.structures, before + 2)
			s.run(0.2)
			expect.equal(table.find(world.structures, left), nil); expect.truthy(table.find(world.structures, near)); expect.equal(#world.drops, 0)
			expect.equal(f.status.alive, true)
		end)
	end)
end
