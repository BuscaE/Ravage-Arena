-- Integration: real Parts, real physics, server side. Runs far from the lab so both can coexist.
return function(t)
	local RunService = game:GetService("RunService")
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Config = require(Core.Config)
	local VoxelGrid = require(Core.VoxelGrid)
	local Mannequin = require(Core.Mannequin)
	local Connectivity = require(Core.Connectivity)
	local Attack = require(Core.Attack)
	local World = require(Lab.World)
	local expect = t.expect
	local ORIGIN = CFrame.new(400, 0, 400)
	local CORNER = ORIGIN * CFrame.new(-1.65, 0, -0.45)
	local FRAME = ORIGIN * CFrame.new(0, 0, 2.6)
	local R = VoxelGrid.Region
	local Support = require(game:GetService("ServerStorage").UnitTest.Support)

	local function lab(res, mode)
		local folder = Instance.new("Folder"); folder.Name = "WorldTest"; folder.Parent = workspace
		local w = World.new(folder, mode)
		local s = w:spawn(Mannequin.build(res or 1, Config.BaseVoxelSize, 1), CORNER, true)
		return w, s, folder, s.grid.count
	end
	local function swing(w, name)
		local a = Attack.new(1, Attack.SWINGS[name], FRAME)
		local reports
		while not reports do
			local segments, done = a:advance(RunService.Heartbeat:Wait())
			w:sweep(a, segments)
			if done then reports = w:commit(a) end
			w:endStep()
		end
		return reports
	end
	-- Structural tests choose exact cells, through the same cut transaction the sword uses.
	local function cutCells(w, s, cells)
		return Support.cutCells(w, s, cells, Vector3.new(20, 0, 0))
	end
	local slab, check, lowest = Support.slab, Support.check, Support.lowest
	local function torsoVoxels(s)
		return World.regionCounts(s.grid)[R.Torso] or 0
	end
	-- Something other than the structure itself is directly under one of its boxes.
	local function supported(s)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { s.view.model }
		for _, box in s.view.owner do
			local c, h = box.part.CFrame, box.part.Size / 2
			local half = math.abs(c.XVector.Y) * h.X + math.abs(c.YVector.Y) * h.Y + math.abs(c.ZVector.Y) * h.Z
			for _, dx in { -0.9, 0, 0.9 } do
				for _, dz in { -0.9, 0, 0.9 } do
					local from = c * Vector3.new(dx * h.X, 0, dz * h.Z)
					if workspace:Raycast(from, Vector3.new(0, -(half + 0.25), 0), params) then return true end
				end
			end
		end
		return false
	end
	local function case(name, fn, res, mode)
		t.test(name, function()
			local w, s, folder, n = lab(res, mode)
			local ok, r = pcall(fn, w, s, n)
			folder:Destroy()
			if not ok then error(r, 0) end
			return r
		end)
	end

	for _, mode in { "Greedy", "Voxel" } do
		case(`intact mannequin matches its Parts ({mode})`, function(w, s, n)
			check(w, n); return `{s.view.boxCount} parts for {n} voxels`
		end, 1, mode)
	end

	case("destruction 1: surface damage leaves one body", function(w, s, n)
		local r = cutCells(w, s, { { 4, 9, 0 }, { 5, 9, 0 }, { 5, 10, 0 } })
		expect.equal(r.destroyed, 3); expect.equal(r.components, 1); expect.equal(#w.structures, 1); check(w, n)
	end)
	case("destruction 2: narrow torso cut leaves one body", function(w, s, n)
		local r = cutCells(w, s, slab(3, 9, 0, 6, 9, 2))
		expect.equal(r.destroyed, 12); expect.equal(r.components, 1); expect.equal(r.snapped, 0); check(w, n)
	end)
	case("destruction 3: complete cut separates exactly the cells beyond it", function(w, s, n)
		local r = cutCells(w, s, slab(9, 9, 0, 10, 9, 2))
		expect.equal(r.components, 2); expect.equal(#w.structures, 2)
		expect.equal(w.structures[2].grid.count, 18, "three forearm rows"); expect.truthy(s.standing); check(w, n)
	end)
	case("destruction 4: irregular (staircase) cut through the torso splits the torso itself", function(w, s, n)
		local cells = {}
		for x = 3, 7 do for z = 0, 2 do table.insert(cells, { x, 7 + (x + z) % 3, z }); table.insert(cells, { x, 8 + (x + z) % 3, z }) end end
		local before = Support.gridIds(s.grid)
		local r = cutCells(w, s, cells)
		check(w, n)
		Support.sameIds(Support.liveIds(w), Support.minus(before, Support.set(cells)), "exactly the chosen cells are gone")
		local holders, sum = 0, 0
		for _, st in w.structures do
			local torso = torsoVoxels(st)
			if torso > 0 then
				holders += 1
				sum += torso
				expect.truthy(torso > 20, `a real half of the torso ({torso})`)
			end
		end
		expect.equal(holders, 2, "structures holding torso voxels")
		expect.equal(sum, 105 - 30, "torso voxels")
		return `torso split inside its own region, {r.components} parts`
	end)
	case("destruction 5: one cut producing several groups", function(w, s, n)
		local cells = slab(0, 9, 0, 1, 9, 2)
		for _, c in slab(9, 9, 0, 10, 9, 2) do table.insert(cells, c) end
		for _, c in slab(3, 3, 0, 4, 3, 2) do table.insert(cells, c) end
		for _, c in slab(4, 13, 0, 6, 13, 2) do table.insert(cells, c) end
		local r = cutCells(w, s, cells)
		expect.equal(r.components, 5); expect.equal(#w.structures, 5); expect.truthy(s.standing, "one leg still supports it"); check(w, n)
	end)
	case("destruction 6a: overloaded one-voxel bridge snaps", function(w, s, n)
		local cells = slab(9, 9, 0, 10, 9, 2); table.remove(cells, 1)
		local r = cutCells(w, s, cells)
		-- 18 forearm voxels plus the bridge voxel itself hang from the attachment face
		expect.equal(r.largestBridgeLoad, 19, "load"); expect.equal(r.snapped, 1); expect.equal(r.components, 2)
		expect.equal(s.grid:isOccupied(s.grid:index(9, 9, 0)), false, "the bridge itself broke")
		expect.equal(w.structures[2].grid.count, 18, "forearm intact"); check(w, n)
	end)
	case("destruction 6b: lightly loaded one-voxel bridge holds", function(w, s, n)
		local cells = slab(9, 7, 0, 10, 7, 2); table.remove(cells, 1)
		local r = cutCells(w, s, cells)
		expect.equal(r.largestBridgeLoad, 7, "load"); expect.equal(r.snapped, 0); expect.equal(r.components, 1); check(w, n)
	end)
	case("destruction: stale contacts are skipped, not re-applied", function(w, s, n)
		cutCells(w, s, { { 5, 9, 0 } })
		local idx = s.grid:index(5, 9, 0)
		local r = w:cut(s, { map = { [idx] = Vector3.zero }, order = { idx }, duplicates = 0 }, 255)
		expect.equal(r.stale, 1); expect.equal(r.destroyed, 0); check(w, n)
	end)
	case("destroyed voxels leave no collision behind", function(w, s, n)
		local cells = slab(3, 9, 0, 6, 9, 2)
		cutCells(w, s, cells)
		w.looseCubes:ClearAllChildren()
		for _, c in cells do
			local p = CORNER * s.grid:center(s.grid:index(c[1], c[2], c[3]))
			expect.equal(#workspace:GetPartBoundsInBox(CFrame.new(p), Vector3.one * 0.2), 0, "parts in the cut")
		end
	end)

	for _, name in { "Waist", "Neck", "Vertical", "Diagonal", "Arm", "Legs", "Miss" } do
		case(`sword {name}: consistent state, fragments fall, land and settle`, function(w, s, n)
			local reports = swing(w, name)
			if name == "Miss" then
				expect.equal(#reports, 0); expect.equal(s.grid.revision, 0); check(w, n, 0.03)
				-- positive control: the same scene and the same machinery do cut
				expect.truthy(swing(w, "Waist")[1].destroyed > 0, "control swing cuts")
				return "untouched"
			end
			check(w, n, 0.03)
			local r = reports[1]
			expect.truthy(r.detached >= 1 or not s.standing, "something separated")
			local startY, minY, maxStep, last = {}, {}, 0, {}
			local startLow = {}
			for _, st in w.structures do startLow[st] = lowest(st) end
			for _, st in w.structures do startY[st] = st.view.root.AssemblyCenterOfMass.Y; minY[st] = math.huge; last[st] = st.view.root.AssemblyCenterOfMass end
			for step = 1, 480 do -- 3 s, and up to 8 while a piece still rolls
				local dt = RunService.Heartbeat:Wait()
				w:endStep()
				local rolling = false
				for st in startY do
					local c = st.view.root.AssemblyCenterOfMass
					maxStep = math.max(maxStep, (c - last[st]).Magnitude / dt)
					last[st] = c; minY[st] = math.min(minY[st], lowest(st))
					rolling = rolling or st.view.root.AssemblyLinearVelocity.Magnitude >= 0.5
				end
				if step >= 180 and not rolling then break end
			end
			local out, deepest = {}, 0
			for st in startY do
				expect.truthy(table.find(w.structures, st), "nothing vanished")
				if st.view.root.Anchored then
					expect.truthy((st.view.root.Position - CORNER.Position).Magnitude < 1e-3, "standing body did not move")
				else
					local drop = startY[st] - last[st].Y
					-- Plain Parts sink 0.3-0.5 studs for a few frames on hard impact (measured control), so the
					-- assertion is on where the body comes to rest; the transient is reported.
					expect.truthy(lowest(st) > -0.1, `rests on the floor ({lowest(st)})`)
					expect.truthy(minY[st] > -1, `never passed through the floor ({minY[st]})`)
					deepest = math.max(deepest, -minY[st])
					local speed = st.view.root.AssemblyLinearVelocity.Magnitude
					expect.truthy(startLow[st] < 0.1 or startLow[st] - lowest(st) > 0.2, `a raised piece came down ({startLow[st]} -> {lowest(st)})`)
					expect.truthy(lowest(st) < 0.15 or supported(st), `not left hanging in the air (lowest {lowest(st)})`)
					expect.truthy(speed < 0.5, `settled (speed {speed})`)
					table.insert(out, string.format("%dvox drop %.2f end speed %.2f", st.grid.count, drop, speed))
				end
			end
			expect.truthy(maxStep < 150, `no teleport or explosion (peak {maxStep})`)
			check(w, n, 0.03)
			return `contacts {r.contacts} comps {r.components} snapped {r.snapped} standing {s.standing} peak speed {math.round(maxStep)} impact sink {math.round(deepest * 100) / 100}: ` .. table.concat(out, "; ")
		end)
	end

	case("fragments stay cuttable; 12 random swings keep every invariant", function(w, s, n)
		local rng = Random.new(3)
		local names = { "Waist", "Neck", "Vertical", "Diagonal", "Arm", "Legs" }
		local fragmentCuts = 0
		for _ = 1, 12 do
			for _, r in swing(w, names[rng:NextInteger(1, #names)]) do if r.structure ~= s.id and r.destroyed > 0 then fragmentCuts += 1 end end
			check(w, n, 0.03)
		end
		expect.truthy(w.destroyedTotal > 0, "the swings cut something")
		expect.truthy(#w.structures > 1, "something separated")
		return `{#w.structures} structures, {fragmentCuts} fragment cuts, {w.destroyedTotal} voxels destroyed, {w.culled} culled`
	end)
end
