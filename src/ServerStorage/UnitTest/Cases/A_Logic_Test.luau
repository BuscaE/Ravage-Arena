--!native
-- Pure logic: grid, blade sweep, attack timing, connectivity. No Parts, no physics.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local VoxelGrid = require(Core.VoxelGrid)
	local Mannequin = require(Core.Mannequin)
	local BladeSweep = require(Core.BladeSweep)
	local Connectivity = require(Core.Connectivity)
	local Attack = require(Core.Attack)
	local expect = t.expect

	local function block(sx, sy, sz, size)
		local g = VoxelGrid.new(sx, sy, sz, size or 1)
		for z = 0, sz - 1 do for y = 0, sy - 1 do for x = 0, sx - 1 do g:fill(x, y, z, 2, 1) end end end
		return g
	end
	local function key(g, idx) local x, y, z = g:coords(idx); return `{x},{y},{z}` end
	local function keys(g, order)
		local list = {}
		for _, idx in order do table.insert(list, idx) end
		table.sort(list)
		for i, idx in list do list[i] = key(g, idx) end
		return table.concat(list, " ")
	end
	local function sweep(g, size, from, to, dup)
		local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
		BladeSweep.sweep(g, { size = size, offset = CFrame.identity }, from, to, 1 / 60, hits, stats, dup)
		return hits, stats
	end
	local function swing(g, corner, name, fps, frame)
		local attack = Attack.new(1, Attack.SWINGS[name], frame or CFrame.new(0, 0, 2.6))
		local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
		local inv = corner:Inverse()
		while attack:phase() ~= "Idle" do
			for _, s in (attack:advance(1 / fps)) do
				BladeSweep.sweep(g, Attack.BLADE, inv * s.from, inv * s.to, s.dt, hits, stats)
			end
		end
		return hits, stats
	end
	local CORNER = CFrame.new(-1.65, 0, -0.45) -- mannequin centred on the origin

	-- GRID -----------------------------------------------------------------
	t.test("grid: index/coords round-trip on a non-cubic grid, unique per cell", function()
		local g = VoxelGrid.new(3, 7, 5, 0.5)
		local seen = {}
		for z = 0, 4 do for y = 0, 6 do for x = 0, 2 do
			local i = g:index(x, y, z)
			expect.truthy(not seen[i], "unique index"); seen[i] = true
			local a, b, c = g:coords(i)
			expect.truthy(a == x and b == y and c == z, "round trip")
		end end end
	end)
	t.test("grid: a voxel is destroyed exactly once; durability is respected", function()
		local g = VoxelGrid.new(1, 1, 1, 1); g:fill(0, 0, 0, 1, 2)
		local i = g:index(0, 0, 0)
		expect.equal(g:damage(i, 1), false); expect.equal(g.count, 1)
		expect.equal(g:damage(i, 1), true); expect.equal(g.count, 0)
		expect.equal(g:damage(i, 1), false); expect.equal(g.count, 0)
	end)
	t.test("mannequin: voxel counts, one connected body, every region present", function()
		for res, want in { 342, 2736, 9234 } do
			local g = Mannequin.build(res, 0.3, 1)
			expect.equal(g.count, want, "count")
			local c = Connectivity.label(g).components
			expect.equal(#c, 1, "components")
			for r = 1, 6 do expect.truthy(c[1].regions[r] > 0, "region " .. r) end
		end
	end)
	t.test("grid: extraction preserves original voxel ids and conserves count", function()
		local g = block(4, 4, 4)
		local list = { g:index(2, 3, 1), g:index(3, 3, 1) }
		local ids = { g:voxelId(list[1]), g:voxelId(list[2]) }
		local f = g:extract(list)
		expect.equal(f.count + g.count, 64)
		for i, idx in f:occupied() do expect.equal(f:voxelId(idx), ids[i], "id") end
	end)

	-- COMBAT ---------------------------------------------------------------
	t.test("combat 1: single voxel contact affects only that voxel", function()
		local g = block(3, 3, 3)
		local h = sweep(g, Vector3.new(0.2, 0.2, 0.2), CFrame.new(1.5, 4, 1.5), CFrame.new(1.5, 2.6, 1.5))
		expect.equal(keys(g, h.order), "1,2,1")
	end)
	t.test("combat 2: multi-voxel contact returns the exact row, once each", function()
		local g = block(5, 3, 3)
		local h = sweep(g, Vector3.new(0.2, 0.2, 1.6), CFrame.new(-2, 1.5, 0.9), CFrame.new(7, 1.5, 0.9))
		expect.equal(keys(g, h.order), "0,1,0 1,1,0 2,1,0 3,1,0 4,1,0 0,1,1 1,1,1 2,1,1 3,1,1 4,1,1")
		expect.equal(#h.order, 10)
	end)
	t.test("combat 3: fast swing cannot tunnel a one-voxel wall in one step", function()
		local g = block(1, 5, 5, 0.1)
		local h = sweep(g, Vector3.new(0.02, 0.05, 0.3), CFrame.new(-50, 0.25, 0.25), CFrame.new(50, 0.25, 0.25))
		expect.equal(keys(g, h.order), "0,2,1 0,2,2 0,2,3")
		-- 170 degrees in a single step, target thinner than the blade's travel by a factor of 60
		local wall = block(1, 1, 40, 0.1)
		local blade = { size = Vector3.new(0.02, 0.05, 4), offset = CFrame.new(0, 0, -2) }
		local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
		local pivot = CFrame.new(0.05, 0.05, 4)
		BladeSweep.sweep(wall, blade, pivot * CFrame.Angles(0, -1.48, 0), pivot * CFrame.Angles(0, 1.48, 0), 1 / 60, hits, stats)
		expect.equal(#hits.order, 40, "voxels crossed")
		return `speed 6000 studs/s; substeps {stats.substeps}, substep cap reached: {stats.capped}`
	end)
	t.test("combat 4: boundary contact - flush is a miss, 0.01 voxel overlap is a hit, both faces when straddling", function()
		local g = block(3, 3, 3)
		local size = Vector3.new(1, 0.5, 1)
		local function at(y) return keys(g, sweep(g, size, CFrame.new(-3, y, 1.5), CFrame.new(6, y, 1.5)).order) end
		expect.equal(at(3.25), "", "flush on top face")
		expect.equal(at(3.24), "0,2,1 1,2,1 2,2,1", "slight overlap")
		expect.equal(at(2), "0,1,1 1,1,1 2,1,1 0,2,1 1,2,1 2,2,1", "straddling a boundary")
		for _ = 1, 50 do expect.equal(at(2.25), "0,2,1 1,2,1 2,2,1", "flush on an internal boundary is stable") end
	end)
	t.test("combat 5: a miss touches nothing", function()
		local g = Mannequin.build(1, 0.3, 1)
		expect.equal(#swing(g, CORNER, "Miss", 60).order, 0)
		expect.truthy(#swing(g, CORNER, "Waist", 60).order > 0, "control: the same grid and machinery do hit")
	end)
	t.test("combat 6: overlapping samples are counted but damage a voxel once", function()
		local g = VoxelGrid.new(1, 1, 1, 1); g:fill(0, 0, 0, 1, 2)
		local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
		for i = 0, 9 do
			BladeSweep.sweep(g, { size = Vector3.one * 0.5, offset = CFrame.identity }, CFrame.new(0.4 + i * 0.01, 0.5, 0.5), CFrame.new(0.41 + i * 0.01, 0.5, 0.5), 1 / 240, hits, stats, true)
		end
		expect.equal(#hits.order, 1); expect.equal(hits.duplicates, 9)
		for _, idx in hits.order do g:damage(idx, 1) end
		expect.equal(g.count, 1, "durability 2 voxel survives one attack")
	end)
	t.test("combat 7: horizontal, vertical and diagonal swings each cut the mannequin", function()
		local out = {}
		for _, name in { "Waist", "Neck", "Vertical", "Diagonal", "Arm", "Legs" } do
			local g = Mannequin.build(1, 0.3, 1)
			local h = swing(g, CORNER, name, 60)
			expect.truthy(#h.order > 0, name)
			-- where each swing's plane lies follows from its height and lateral offset in 0.3 stud cells
			local rows, columns = { Waist = 8, Neck = 13, Legs = 3 }, { Vertical = 6, Arm = 8 }
			local seenX, seenY = {}, {}
			for _, idx in h.order do
				local x, y = g:coords(idx)
				seenX[x], seenY[y] = true, true
				if rows[name] then expect.equal(y, rows[name], name .. " row") end
				if columns[name] then expect.equal(x, columns[name], name .. " column") end
			end
			if name == "Diagonal" then
				local nx, ny = 0, 0
				for _ in seenX do nx += 1 end
				for _ in seenY do ny += 1 end
				expect.truthy(nx > 2 and ny > 2, `diagonal spans columns and rows ({nx}, {ny})`)
			end
			table.insert(out, `{name}={#h.order}`)
		end
		return table.concat(out, " ")
	end)
	t.test("attack: no collision outside the active window, all of it inside", function()
		local a = Attack.new(1, Attack.SWINGS.Waist, CFrame.identity)
		local byPhase, finished = { Startup = 0, Active = 0, Recovery = 0, Idle = 0 }, 0
		for _ = 1, 1000 do
			local s, done = a:advance(0.001)
			byPhase[a:phase()] += #s
			if done then finished += 1 end
		end
		expect.equal(byPhase.Startup, 0); expect.equal(finished, 1, "active window ends once")
		expect.equal(byPhase.Active + byPhase.Recovery, 36, "ticks")
		expect.truthy(byPhase.Recovery <= 1, "only the closing tick lands on the boundary step")
		expect.equal(byPhase.Idle, 0)
	end)
	t.test("attack: active window finishes exactly once at every fixed frame rate from 1 to 480", function()
		for fps = 1, 480 do
			local a = Attack.new(1, Attack.SWINGS.Waist, CFrame.identity)
			local finished, ticks = 0, 0
			for _ = 1, fps + 1 do
				local s, done = a:advance(1 / fps)
				ticks += #s
				if done then finished += 1 end
			end
			expect.equal(finished, 1, `finishes at {fps} fps`); expect.equal(ticks, 36, `ticks at {fps} fps`)
		end
	end)
	t.test("attack: hit set is identical at 10, 30, 60 and 144 fps", function()
		local ref
		for _, fps in { 10, 30, 60, 144 } do
			local g = Mannequin.build(2, 0.3, 1)
			local k = keys(g, swing(g, CORNER, "Diagonal", fps).order)
			expect.truthy(k ~= "", `{fps} fps hits something`)
			ref = ref or k
			expect.truthy(k == ref, `{fps} fps matches`)
		end
	end)
	t.test("sweep: same result for a rotated and translated mannequin", function()
		local g = Mannequin.build(1, 0.3, 1)
		local a = keys(g, swing(g, CORNER, "Diagonal", 60).order)
		expect.truthy(a ~= "", "the swing hits something")
		local move = CFrame.new(31, 4, -17) * CFrame.Angles(0.3, 1.1, -0.4)
		expect.truthy(a == keys(g, swing(g, move * CORNER, "Diagonal", 60, move * CFrame.new(0, 0, 2.6)).order))
	end)
	t.test("sweep: agrees with an independent point-sampled reference", function()
		-- Reference: move a dense cloud of points filling the blade and record the cells they enter.
		-- points(blade) must be found by the sweep; sweep(shrunk blade) must be found by the points.
		local g = block(12, 12, 12)
		local rng = Random.new(7)
		local checked, missed, extra = 0, 0, 0
		for case = 1, 8 do
			local size = Vector3.new(1.5, 1, 9)
			local pivot = CFrame.new(rng:NextNumber(3, 9), rng:NextNumber(3, 9), 14) * CFrame.Angles(0, 0, rng:NextNumber(0, math.pi))
			local from, to = pivot * CFrame.Angles(0, -0.5, 0), pivot * CFrame.Angles(0, 0.5, 0) * CFrame.new(0, 0.7, 0)
			local function run(s)
				local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
				for i = 0, 15 do
					BladeSweep.sweep(g, { size = s, offset = CFrame.new(0, 0, -5) }, from:Lerp(to, i / 16), from:Lerp(to, (i + 1) / 16), 1 / 240, hits, stats)
				end
				return hits.map
			end
			local full, shrunk = run(size), run(size - Vector3.one * 0.5)
			local points = {}
			for step = 0, 160 do
				local pose = from:Lerp(to, step / 160) * CFrame.new(0, 0, -5)
				local ox, oy, oz, xx, yx, zx, xy, yy, zy, xz, yz, zz = pose:GetComponents()
				for a = -0.75, 0.75, 0.125 do for b = -0.5, 0.5, 0.125 do for c = -4.5, 4.5, 0.125 do
					local px, py, pz = ox + xx * a + yx * b + zx * c, oy + xy * a + yy * b + zy * c, oz + xz * a + yz * b + zz * c
					local x, y, z = math.floor(px), math.floor(py), math.floor(pz)
					if x >= 0 and y >= 0 and z >= 0 and x < 12 and y < 12 and z < 12 then
						-- ignore points within the documented 0.05 voxel tolerance of a cell face
						local fx, fy, fz = px - x, py - y, pz - z
						if math.min(fx, fy, fz, 1 - fx, 1 - fy, 1 - fz) > 0.05 then points[g:index(x, y, z)] = true end
					end
				end end end
				if step % 40 == 0 then task.wait() end
			end
			for idx in points do checked += 1; if not full[idx] then missed += 1 end end
			for idx in shrunk do if not points[idx] then extra += 1 end end
		end
		expect.equal(missed, 0, "cells the sweep missed")
		expect.equal(extra, 0, "cells the sweep invented")
		return `{checked} reference cells over 8 random swings`
	end)

	-- STRUCTURE ------------------------------------------------------------
	local function remove(g, x0, y0, z0, x1, y1, z1)
		for z = z0, z1 do for y = y0, y1 do for x = x0, x1 do g:damage(g:index(x, y, z), 255) end end end
	end
	local function counts(g)
		local c = {}
		for _, comp in Connectivity.label(g).components do table.insert(c, comp.count) end
		table.sort(c)
		return table.concat(c, ",")
	end
	t.test("connectivity: empty, single voxel, one missing voxel, cavity", function()
		expect.equal(counts(VoxelGrid.new(3, 3, 3, 1)), "")
		expect.equal(counts(block(1, 1, 1)), "1")
		local g = block(3, 3, 3); remove(g, 1, 1, 1, 1, 1, 1)
		expect.equal(counts(g), "26")
	end)
	t.test("connectivity: narrow cut stays whole, complete cut splits, bridge decides", function()
		local g = block(5, 5, 3)
		remove(g, 0, 2, 0, 3, 2, 2)
		expect.equal(counts(g), "63", "narrow cut")
		remove(g, 4, 2, 0, 4, 2, 1)
		expect.equal(counts(g), "61", "one-voxel bridge")
		remove(g, 4, 2, 2, 4, 2, 2)
		expect.equal(counts(g), "30,30", "bridge removed")
	end)
	t.test("connectivity: edge- or corner-only contact is NOT connected", function()
		local g = VoxelGrid.new(2, 2, 2, 1); g:fill(0, 0, 0, 1, 1); g:fill(1, 1, 0, 1, 1)
		expect.equal(counts(g), "1,1")
	end)
	t.test("connectivity: irregular staircase cut and multiple groups", function()
		local g = block(6, 6, 1)
		for x = 0, 5 do remove(g, x, x, 0, x, x, 0) end
		expect.equal(counts(g), "15,15", "diagonal staircase")
		remove(g, 3, 0, 0, 3, 2, 0)
		expect.equal(counts(g), "3,9,15", "second cut")
	end)
	t.test("connectivity: matches an independent union-find on 60 random structures", function()
		local rng = Random.new(99)
		for _ = 1, 60 do
			local g = block(9, 11, 7)
			for idx = 0, g.cells - 1 do if g:isOccupied(idx) and rng:NextNumber() < 0.55 then g:damage(idx, 255) end end
			local parent = {}
			local function find(a) while parent[a] ~= a do parent[a] = parent[parent[a]]; a = parent[a] end return a end
			local occ = g:occupied()
			for _, i in occ do parent[i] = i end
			for _, i in occ do
				local x, y, z = g:coords(i)
				if x + 1 < 9 and g:isOccupied(g:index(x + 1, y, z)) then parent[find(i)] = find(g:index(x + 1, y, z)) end
				if y + 1 < 11 and g:isOccupied(g:index(x, y + 1, z)) then parent[find(i)] = find(g:index(x, y + 1, z)) end
				if z + 1 < 7 and g:isOccupied(g:index(x, y, z + 1)) then parent[find(i)] = find(g:index(x, y, z + 1)) end
			end
			local res = Connectivity.label(g)
			local roots, n = {}, 0
			for _, i in occ do
				local r, l = find(i), buffer.readu16(res.labels, i * 2)
				if not roots[r] then roots[r] = l; n += 1 end
				expect.equal(l, roots[r], "label")
			end
			expect.equal(#res.components, n, "component count")
		end
	end)
	t.test("bridge: load matches brute-force removal on 25 random structures", function()
		local rng = Random.new(5)
		local found = 0
		for _ = 1, 25 do
			local g = block(6, 6, 4)
			for idx = 0, g.cells - 1 do if g:isOccupied(idx) and rng:NextNumber() < 0.42 then g:damage(idx, 255) end end
			for _, comp in Connectivity.label(g).components do
				local _, load = Connectivity.worstBridge(g, comp, 0)
				local bestLoad = 0
				if comp.count >= 3 then
					for _, idx in comp.cells do
						local probe = VoxelGrid.new(g.sx, g.sy, g.sz, 1)
						for _, o in comp.cells do if o ~= idx then local x, y, z = g:coords(o); probe:fill(x, y, z, 1, 1) end end
						local parts, largest = Connectivity.label(probe).components, 0
						for _, p in parts do largest = math.max(largest, p.count) end
						if #parts > 1 then bestLoad = math.max(bestLoad, comp.count - 1 - largest) end
					end
				end
				expect.equal(load, bestLoad, "load")
				if load > 0 then found += 1 end
			end
		end
		return `{found} components with bridges`
	end)
	t.test("bridge: what a grid remembers of its thin spots and bounds after cuts is what a fresh look finds", function()
		local rng = Random.new(23)
		local spots = 0
		local function key(list)
			table.sort(list)
			return table.concat(list, " ")
		end
		local function names(set) local list = {}; for idx in set do table.insert(list, idx) end; return key(list) end
		local function boxes(bounds)
			local list = {}
			for _, b in bounds do table.insert(list, `{b.bone}:{b.x0},{b.y0},{b.z0},{b.x1},{b.y1},{b.z1}`) end
			return key(list)
		end
		local kit = require(game:GetService("ReplicatedStorage").VoxelCore.Kit).get("Raider")
		for n = 1, 12 do
			local g = if n <= 3 then kit.build(1, 0.3, 100) else block(9, 11, 7)
			if n > 3 then for _, idx in g:occupied() do buffer.writeu8(g.bone, idx, 1 + select(2, g:coords(idx)) // 4) end end
			Connectivity.thin(g)
			local bounds = g:boneBounds()
			for _ = 1, 6 do
				local lost, all = {}, g:occupied()
				local middle = all[rng:NextInteger(1, #all)]
				for _, idx in all do
					if (g:center(idx) - g:center(middle)).Magnitude < g.voxelSize * 2.2 and rng:NextNumber() < 0.8 then
						g:damage(idx, 255); lost[buffer.readu8(g.bone, idx)] = true
					end
				end
				local found = Connectivity.label(g)
				local body = Connectivity.body(found.components)
				local load, voxel = 0, nil
				for _, c in found.components do
					local idx, l = Connectivity.worstBridgeInFull(g, c, 4)
					if l > load then voxel, load = idx, l end
				end
				local worst, worstLoad = Connectivity.weakest(g, found, 4, false)
				expect.equal(worst, voxel, "voxel"); expect.equal(worstLoad, load, "load")
				for _, c in found.components do
					if c ~= body then
						for _, idx in c.cells do lost[buffer.readu8(g.bone, idx)] = true end
						g:extract(c.cells)
					end
				end
				bounds = g:shrunk(bounds, lost, body.cells)
				expect.equal(boxes(bounds), boxes(g:boneBounds()), "bounds")
				local kept = names(Connectivity.thin(g))
				g.thin = nil
				expect.equal(kept, names(Connectivity.thin(g)), "thin")
				spots += #kept
			end
		end
		expect.truthy(spots > 100)
	end)
	t.test("bridge: the quick search finds the same voxel and load as the full one, on random structures and cut characters", function()
		local rng = Random.new(17)
		local compared, bridges = 0, 0
		local function compare(g, apart)
			local found = Connectivity.label(g, apart)
			local labels = if apart then found.labels else nil
			for _, comp in found.components do
				for _, limit in { 0, 4, 18 } do
					local a, load = Connectivity.worstBridge(g, comp, limit, labels)
					local b, full = Connectivity.worstBridgeInFull(g, comp, limit, labels)
					expect.equal(load, full, "load"); expect.equal(a, b, "voxel")
					compared += 1
					bridges += if full > 0 then 1 else 0
				end
			end
		end
		for n = 1, 45 do
			local g = block(9, 11, 7)
			local keep = rng:NextNumber(0.35, 0.95)
			for idx = 0, g.cells - 1 do
				if g:isOccupied(idx) then
					if rng:NextNumber() > keep then g:damage(idx, 255) elseif n % 3 == 0 then buffer.writeu8(g.region, idx, rng:NextInteger(1, 3)) end
				end
			end
			compare(g, if n % 3 == 0 then { [2] = true } else nil)
		end
		for _, name in { "Raider", "Brute" } do
			local kit = require(game:GetService("ReplicatedStorage").VoxelCore.Kit).get(name)
			for _ = 1, 2 do
				local g = kit.build(1, 0.3, 100)
				for _ = 1, 3 do -- slanted kerfs that end somewhere inside
					local at, slope, to = rng:NextNumber(0.2, 0.9) * g.sy, rng:NextNumber(-0.7, 0.7), rng:NextNumber(0.3, 0.8) * g.sx
					for _, idx in g:occupied() do
						local x, y = g:coords(idx)
						if math.abs(y - at - x * slope) < 0.7 and x < to then g:damage(idx, 255) end
					end
					compare(g)
				end
			end
		end
		expect.truthy(bridges > 100, `{bridges}`)
		return `{compared} searches, {bridges} with bridges`
	end)
end
