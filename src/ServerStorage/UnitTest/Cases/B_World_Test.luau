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
		local hits = { map = {}, order = {}, duplicates = 0 }
		for _, c in cells do
			local idx = s.grid:index(c[1], c[2], c[3])
			if s.grid:isOccupied(idx) then hits.map[idx] = Vector3.new(20, 0, 0); table.insert(hits.order, idx) end
		end
		return w:cut(s, hits, 1)
	end
	local function slab(x0, y0, z0, x1, y1, z1)
		local list = {}
		for z = z0, z1 do for y = y0, y1 do for x = x0, x1 do table.insert(list, { x, y, z }) end end end
		return list
	end

	-- Canonical state, Parts and assemblies must describe the same thing.
	local function check(w, initial)
		local ids, total = {}, 0
		local rootOf = {}
		for _, s in w.structures do
			local g, v = s.grid, s.view
			total += g.count
			expect.equal(#g:occupied(), g.count, "count matches state")
			expect.equal(#Connectivity.label(g).components, 1, "each structure is one component")
			for _, idx in g:occupied() do
				local id = g:voxelId(idx)
				expect.truthy(not ids[id], "voxel exists once"); ids[id] = true
				local box = v.owner[idx]
				expect.truthy(box and box.part.Parent == v.model, "voxel is covered by a box in its own model")
				local p = box.part.CFrame:PointToObjectSpace(v.root.CFrame * g:center(idx))
				local h = box.part.Size / 2
				expect.truthy(math.abs(p.X) < h.X and math.abs(p.Y) < h.Y and math.abs(p.Z) < h.Z, "box is where the voxel is")
			end
			for idx in v.owner do expect.truthy(g:isOccupied(idx), "no box covers a destroyed voxel") end
			local volume, boxes = 0, 0
			for _, part in v.model:GetChildren() do
				if part ~= v.root then
					boxes += 1
					volume += part.Size.X * part.Size.Y * part.Size.Z
					expect.truthy(part.CanCollide, "collidable")
					expect.equal(part.AssemblyRootPart, v.root.AssemblyRootPart, "box belongs to its structure's assembly")
				end
			end
			expect.equal(boxes, v.boxCount, "box count")
			expect.near(volume / g.voxelSize ^ 3, g.count, 0.01 * g.count + 0.01, "part volume equals voxel volume")
			expect.truthy(not rootOf[v.root.AssemblyRootPart], "no assembly spans two structures")
			rootOf[v.root.AssemblyRootPart] = s
		end
		expect.equal(total + w.destroyedTotal, initial, "voxels conserved")
	end
	local function regionsIntact(s, region, full)
		return Connectivity.label(s.grid).components[1].regions[region] == full
	end
	local function lowest(s)
		local y = math.huge
		for _, idx in s.grid:occupied() do y = math.min(y, (s.view.root.CFrame * s.grid:center(idx)).Y) end
		return y - s.grid.voxelSize / 2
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
	case("destruction 4: irregular (staircase) cut, not on any region boundary", function(w, s, n)
		local cells = {}
		for x = 3, 7 do for z = 0, 2 do table.insert(cells, { x, 7 + (x + z) % 3, z }); table.insert(cells, { x, 8 + (x + z) % 3, z }) end end
		local r = cutCells(w, s, cells)
		check(w, n)
		expect.truthy(r.components >= 2, "separated")
		for _, st in w.structures do
			if not regionsIntact(st, R.Torso, 105) and Connectivity.label(st.grid).components[1].regions[R.Torso] > 5 then return `torso split inside its own region into {r.components} parts` end
		end
		error("no structure holds part of the torso")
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
		local r = w:cut(s, { map = { [idx] = Vector3.zero }, order = { idx }, duplicates = 0 }, 1)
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
				expect.equal(#reports, 0); expect.equal(s.grid.revision, 0); check(w, n); return "untouched"
			end
			check(w, n)
			local r = reports[1]
			expect.truthy(r.detached >= 1 or not s.standing, "something separated")
			local startY, minY, maxStep, last = {}, {}, 0, {}
			for _, st in w.structures do startY[st] = st.view.root.AssemblyCenterOfMass.Y; minY[st] = math.huge; last[st] = st.view.root.AssemblyCenterOfMass end
			for _ = 1, 180 do
				local dt = RunService.Heartbeat:Wait()
				w:endStep()
				for st in startY do
					local c = st.view.root.AssemblyCenterOfMass
					maxStep = math.max(maxStep, (c - last[st]).Magnitude / dt)
					last[st] = c; minY[st] = math.min(minY[st], lowest(st))
				end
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
					table.insert(out, string.format("%dvox drop %.2f end speed %.2f", st.grid.count, drop, st.view.root.AssemblyLinearVelocity.Magnitude))
				end
			end
			expect.truthy(maxStep < 150, `no teleport or explosion (peak {maxStep})`)
			check(w, n)
			return `contacts {r.contacts} comps {r.components} snapped {r.snapped} standing {s.standing} peak speed {math.round(maxStep)} impact sink {math.round(deepest * 100) / 100}: ` .. table.concat(out, "; ")
		end)
	end

	case("fragments stay cuttable; 12 random swings keep every invariant", function(w, s, n)
		local rng = Random.new(3)
		local names = { "Waist", "Neck", "Vertical", "Diagonal", "Arm", "Legs" }
		local fragmentCuts = 0
		for _ = 1, 12 do
			for _, r in swing(w, names[rng:NextInteger(1, #names)]) do if r.structure ~= s.id and r.destroyed > 0 then fragmentCuts += 1 end end
			if w.culled > 0 then break end
			check(w, n)
		end
		return `{#w.structures} structures, {fragmentCuts} fragment cuts, {w.destroyedTotal} voxels destroyed, {w.culled} culled`
	end)
end
