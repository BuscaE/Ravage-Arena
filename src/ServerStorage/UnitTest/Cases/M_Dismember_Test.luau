-- Dismemberment: a blade takes only the voxels it crosses, and everything that is still connected stays one rigid piece.
return function(t)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local BladeSweep = require(Core.BladeSweep)
	local Connectivity = require(Core.Connectivity)
	local Pose = require(Core.Pose)
	local Integrity = require(Core.Integrity)
	local World = require(Lab.World)
	local Support = require(game:GetService("ServerStorage").UnitTest.Support)
	local expect = t.expect
	local BLADE = Weapons.get("Longsword").boxes[1]
	local KITS = { "Player", "Raider", "Brute" }
	local X, Z = Vector3.xAxis, Vector3.zAxis

	local function lab(name)
		local folder = Instance.new("Folder"); folder.Name = "DismemberTest"; folder.Parent = workspace
		local w = World.new(folder, "Greedy", { looseCubes = false })
		local kit = Kit.get(name)
		local grid, rig = kit.build(1, 0.3, 100)
		local corner, poses = Pose.solve(kit, rig, Pose.center(grid.sx, grid.sz, grid.voxelSize), Pose.rest(CFrame.new(900, 0, 900), rig.supports))
		local s = w:spawn(grid, corner, true, false, poses, kit.CORE_REGION, Integrity.bind(kit.body, grid, 1))
		return { w = w, s = s, kit = kit, rig = rig, folder = folder, voxels = grid.count, bones = grid:boneBounds() }
	end
	local function close(b) b.w:clear(); b.folder:Destroy() end

	-- Draws the sword through a point of a structure, edge first: `edge` is where it moves, `along` where it points.
	local function stroke(b, s, through, edge, along)
		local hits = BladeSweep.newHits()
		local stats = BladeSweep.newStats()
		local turn = CFrame.fromMatrix(Vector3.zero, edge, edge:Cross(along), -along)
		local function at(d) return CFrame.new(through + edge * d) * turn * BLADE.offset.Rotation * CFrame.new(-BLADE.offset.Position) end
		for i = -20, 19 do
			for _, part in s.bones do
				BladeSweep.sweep(s.grid, BLADE, at(i * 0.2), at((i + 1) * 0.2), 0.2 / 40, hits, stats, false, part, 12, (i + 20) * 0.005)
			end
		end
		local touched = {}
		for _, idx in hits.order do touched[s.grid:voxelId(idx)] = true end
		return b.w:cut(s, hits, 255), touched
	end
	local function cellsOf(b, names)
		local set, n = {}, 0
		for _, name in names do
			local bone = b.rig.index[name]
			for _, idx in b.s.grid:occupied() do
				if buffer.readu8(b.s.grid.bone, idx) == bone then set[b.s.grid:voxelId(idx)] = true; n += 1 end
			end
		end
		return set, n
	end
	local function boundsOf(b, name)
		for _, p in b.bones do if p.bone == b.rig.index[name] then return p end end
		error(name)
	end
	local function fragments(b)
		local list = {}
		for _, s in b.w.structures do if s ~= b.s then table.insert(list, s) end end
		return list
	end
	local function ids(s) return Support.gridIds(s.grid) end
	local function size(set) local n = 0 for _ in set do n += 1 end return n end

	for _, name in KITS do
		local function limb(what, upper, lower, tail)
			local b = lab(name)
			local whole, total = cellsOf(b, { upper, lower, tail })
			local top, u = boundsOf(b, upper), b.s.grid.voxelSize
			local y = (top.y0 + 0.45 * (top.y1 + 1 - top.y0)) * u
			-- The blade reaches in from the side and ends at the inner edge of the limb, so nothing else is in its way.
			local through = Vector3.new(top.x0 * u + BLADE.size.Z / 2, y, (top.z0 + top.z1 + 1) / 2 * u)
			local r, touched = stroke(b, b.s, through, Z, X)
			local pieces = fragments(b)
			local mine
			for _, s in pieces do
				if not mine or s.grid.count > mine.grid.count then mine = s end
			end
			expect.truthy(mine, `the {what} comes off`)
			-- Only hanging cloth that the blade cut off as well may be a piece of its own.
			local rest, off = 0, {}
			for _, s in pieces do
				rest += if s ~= mine then s.grid.count else 0
				for id in ids(s) do off[id] = true end
			end
			expect.truthy(#pieces <= 3 and rest <= 0.06 * total, `{what}: {#pieces} pieces, {rest} voxels outside the largest`)
			expect.equal(#Connectivity.label(mine.grid).components, 1)
			-- Every voxel of the limb below the cut is in it.
			local lost = 0
			for id in whole do
				if not off[id] and not touched[id] and id // 1024 % 1024 < y / u - 1 then lost += 1 end
			end
			expect.equal(lost, 0, `{what}: voxels below the cut that did not come off`)
			expect.equal(r.destroyed + r.snapped, b.voxels - b.s.grid.count - mine.grid.count - rest, "accounted for")
			expect.truthy(r.destroyed <= 0.35 * total, `{what}: the blade ate {r.destroyed} of {total} voxels`)
			Support.check(b.w, b.voxels)
			return b, mine, r, total, touched
		end

		t.test(`dismember: {name} loses an arm at the upper arm as one intact piece and lives`, function()
			local b, arm, r, total = limb("arm", "RightUpperArm", "RightForearm", "RightHand")
			local st = b.s.status
			expect.truthy(st.alive and not st.limbs.RightArm and st.limbs.LeftArm and st.arms == 1 and st.locomotion == "Normal", "one arm lost")
			local text = `arm {total} voxels: piece {arm.grid.count} in one body of {arm.view.boxCount} parts, {r.destroyed} cut away, {r.snapped} snapped`
			close(b)
			return text
		end)

		t.test(`dismember: {name} loses a leg at the thigh as one intact piece and hops`, function()
			local b, leg, r, total = limb("leg", "RightThigh", "RightShin", "RightFoot")
			local st = b.s.status
			expect.truthy(st.alive and st.legs == 1 and st.locomotion == "Hop", "one leg lost")
			local text = `leg {total} voxels: piece {leg.grid.count} in one body of {leg.view.boxCount} parts, {r.destroyed} cut away, {r.snapped} snapped`
			close(b)
			return text
		end)

		t.test(`dismember: {name} beheaded: the head is one piece and the body dies`, function()
			local b = lab(name)
			local head, total = cellsOf(b, { "Head" })
			local neck, u = boundsOf(b, "Neck"), b.s.grid.voxelSize
			local y = b.rig.bones[b.rig.index.Head].pivot.Y
			local r, touched = stroke(b, b.s, Vector3.new((neck.x0 + neck.x1 + 1) / 2 * u, y, (neck.z0 + neck.z1 + 1) / 2 * u), Z, X)
			expect.equal(b.s.status.cause, "HeadLost")
			local best, most = nil, 0
			for _, s in fragments(b) do
				local n = 0
				for id in ids(s) do if head[id] then n += 1 end end
				if n > most then best, most = s, n end
			end
			local cut = 0
			for id in head do if touched[id] then cut += 1 end end
			expect.equal(most, total - cut, "all of the head that the blade did not touch is in one piece")
			Support.check(b.w, b.voxels)
			local text = `head {total} voxels: piece {best.grid.count}, {r.destroyed} cut away, {#fragments(b)} pieces`
			close(b)
			return text
		end)

		t.test(`dismember: {name} cut through the waist falls in two coherent halves`, function()
			local b = lab(name)
			local u = b.s.grid.voxelSize
			local y = b.rig.bones[b.rig.index.Torso].pivot.Y + 0.1
			local torso = boundsOf(b, "Torso")
			-- Edge first along the body's width, held front to back: the arms at the sides are cut as well.
			local r = stroke(b, b.s, Vector3.new((torso.x0 + torso.x1 + 1) / 2 * u, y, (torso.z0 + torso.z1 + 1) / 2 * u), X, Z)
			expect.equal(b.s.status.cause, "TorsoSplit")
			local sizes = { b.s.grid.count }
			for _, s in fragments(b) do table.insert(sizes, s.grid.count) end
			table.sort(sizes, function(x, y2) return x > y2 end)
			expect.truthy(sizes[2] > 0.2 * b.voxels, `second half has {sizes[2]} of {b.voxels}`)
			expect.truthy(#sizes <= 6, `{#sizes} pieces`)
			Support.check(b.w, b.voxels)
			local text = `{b.voxels} voxels: pieces {table.concat(sizes, ", ")}; {r.destroyed} cut away, {r.snapped} snapped`
			close(b)
			return text
		end)

		t.test(`dismember: {name}'s severed arm can be cut again, and again`, function()
			local b, arm = limb("arm", "RightUpperArm", "RightForearm", "RightHand")
			local u = arm.grid.voxelSize
			local sizes = { arm.grid.count }
			for _ = 1, 3 do
				local biggest = b.s
				for _, s in fragments(b) do if biggest == b.s or s.grid.count > biggest.grid.count then biggest = s end end
				local before = ids(biggest)
				local g = biggest.grid
				-- across the longest side of what is left of it, through its middle
				local lo, hi = Vector3.one * 1e3, Vector3.zero
				for _, idx in g:occupied() do
					local x, y, z = g:coords(idx)
					lo, hi = lo:Min(Vector3.new(x, y, z)), hi:Max(Vector3.new(x + 1, y + 1, z + 1))
				end
				local long = hi - lo
				local flat = if long.Y >= math.max(long.X, long.Z) then { Z, X } elseif long.X >= long.Z then { Vector3.yAxis, Z } else { X, Vector3.yAxis }
				local r, touched = stroke(b, biggest, (lo + hi) * (u / 2), flat[1], flat[2])
				expect.truthy(r.destroyed > 0 and r.components >= 2, "cut in two")
				-- What was there is now either destroyed or in one of the pieces.
				local left = 0
				for _, s in fragments(b) do
					expect.equal(#Connectivity.label(s.grid).components, 1)
					for id in ids(s) do if before[id] then left += 1 end end
				end
				expect.equal(left, size(before) - r.destroyed - r.snapped)
				for id in touched do expect.truthy(before[id], "only voxels of that piece were touched") end
				Support.check(b.w, b.voxels)
				table.insert(sizes, biggest.grid.count)
			end
			local text = `largest piece {table.concat(sizes, " -> ")}, {#fragments(b)} pieces in the end`
			close(b)
			return text
		end)
	end

	t.test("dismember: crumbs are gone soon, limbs stay", function()
		local b, arm = nil, nil
		b = lab("Player")
		local g = b.s.grid
		local hand = {}
		for _, idx in g:occupied() do
			if buffer.readu8(g.bone, idx) == b.rig.index.RightHand then table.insert(hand, { g:coords(idx) }) end
		end
		local bottom = hand[1]
		for _, c in hand do if c[2] < bottom[2] then bottom = c end end
		-- everything of the hand but its lowest voxel
		local cells = {}
		for _, c in hand do if c ~= bottom then table.insert(cells, c) end end
		Support.cutCells(b.w, b.s, cells)
		for _, s in fragments(b) do if s.grid.count == 1 then arm = s end end
		expect.truthy(arm, "a crumb came off")
		b.w:endStep()
		expect.truthy(table.find(b.w.structures, arm), "still there at first")
		local Config = require(Core.Config)
		for _, s in b.w.structures do s.born -= Config.CrumbLifetime + 0.1 end
		b.w:endStep()
		expect.equal(table.find(b.w.structures, arm), nil, "the crumb is gone")
		expect.truthy(table.find(b.w.structures, b.s), "the body is not")
		Support.check(b.w, b.voxels)
		close(b)
	end)

	t.test("dismember: sixty random strokes on a body and its pieces make pieces, not crumbs", function()
		local random = Random.new(5)
		local function direction()
			while true do
				local v = Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1))
				if v.Magnitude > 0.2 and v.Magnitude < 1 then return v.Unit end
			end
		end
		local cuts, made, single, small, destroyed = 0, 0, 0, 0, 0
		for _, name in KITS do
			local b = lab(name)
			for _ = 1, 20 do
				local s = b.w.structures[random:NextInteger(1, #b.w.structures)]
				local g = s.grid
				local list = g:occupied()
				local edge = direction()
				local along = edge:Cross(direction()).Unit
				local known = {}
				for _, other in b.w.structures do known[other] = true end
				local r = stroke(b, s, g:center(list[random:NextInteger(1, #list)]), edge, along)
				if r.destroyed > 0 then
					cuts += 1
					destroyed += r.destroyed
					for _, other in b.w.structures do
						if not known[other] then
							made += 1
							single += if other.grid.count == 1 then 1 else 0
							small += if other.grid.count <= 4 then 1 else 0
						end
					end
				end
				Support.check(b.w, b.voxels)
			end
			close(b)
		end
		expect.truthy(cuts >= 50, `{cuts} cuts`)
		expect.truthy(made / cuts <= 3, `{made} pieces from {cuts} cuts`)
		return string.format("%d cuts: %.1f voxels destroyed and %.2f new bodies per cut; %d bodies of one voxel, %d of at most four", cuts, destroyed / cuts, made / cuts, single, small)
	end)
end
