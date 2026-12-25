--!native
-- Body integrity: weakest cross-section, survival rules, thresholds. Pure voxel logic.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local VoxelGrid = require(Core.VoxelGrid)
	local Mannequin = require(Core.Mannequin)
	local Connectivity = require(Core.Connectivity)
	local Integrity = require(Core.Integrity)
	local PLAN = require(Core.HumanoidBody)
	local expect = t.expect

	local bodies = {}
	local function body(res)
		local g = Mannequin.build(res, 0.3, 1)
		bodies[res] = bodies[res] or Integrity.bind(PLAN, g, res)
		return g, bodies[res]
	end
	-- Inclusive cell boxes at resolution 1, scaled to the grid.
	local function remove(g, res, x0, y0, z0, x1, y1, z1)
		for z = z0 * res, (z1 + 1) * res - 1 do for y = y0 * res, (y1 + 1) * res - 1 do for x = x0 * res, (x1 + 1) * res - 1 do
			g:damage(g:index(x, y, z), 255)
		end end end
	end
	-- What World does: break weak links, keep only the component with most torso voxels, then judge.
	local function settle(g, b)
		for _, idx in Integrity.weakCells(b, g) do g:damage(idx, 255) end
		local best = Connectivity.body(Connectivity.label(g).components, 2)
		local keep = {}
		for _, idx in best and best.cells or {} do keep[idx] = true end
		for _, idx in g:occupied() do if not keep[idx] then g:damage(idx, 255) end end
		return Integrity.evaluate(b, g)
	end
	local function summary(s)
		return `{if s.alive then "alive" else "dead:" .. tostring(s.cause)} arms {s.arms} legs {s.legs} {s.locomotion} kick {s.canKick}`
	end
	local function case(name, want, ...)
		local boxes = { ... }
		t.test(name, function()
			for res = 1, 2 do
				local g, b = body(res)
				for _, c in boxes do remove(g, res, table.unpack(c)) end
				expect.equal(summary(settle(g, b)), want, `resolution {res}`)
			end
		end)
	end
	local WHOLE = "alive arms 2 legs 2 Normal kick true"

	---------------------------------------------------------------- strength
	t.test("strength: intact humanoid links have the cross-sections of the drawing", function()
		for res = 1, 2 do
			local g, b = body(res)
			local want = { Head = 9, Torso = 15, LeftArm = 6, RightArm = 6, LeftLeg = 6, RightLeg = 6 }
			for _, bound in b.bound do
				local s = Integrity.strength(g, bound.from, bound.to, math.huge)
				expect.equal(s, want[bound.part.name] * res * res, `{bound.part.name} at resolution {res}`)
			end
		end
	end)
	t.test("strength: remembered proofs never change a verdict while a body is worn down", function()
		local rng, reused, lost = Random.new(8), 0, 0
		for round = 1, 6 do
			local g, b = body(1)
			local proofs = table.clone(b.proofs)
			while true do
				local x, y, z = rng:NextInteger(0, g.sx - 1), rng:NextInteger(0, g.sy - 1), rng:NextInteger(0, g.sz - 1)
				if round % 2 == 0 then
					remove(g, 1, x, y, z, math.min(x + 2, g.sx - 1), y, math.min(z + 1, g.sz - 1)) -- a kerf
				else
					g:damage(g:index(x, y, z), 255)
				end
				local kept = table.clone(proofs)
				local a, c = Integrity.weakCells(b, g, proofs), Integrity.weakCells(b, g)
				expect.equal(table.concat(a, ","), table.concat(c, ","), "weak cells")
				local s, f = Integrity.evaluate(b, g, proofs), Integrity.evaluate(b, g)
				expect.equal(summary(s), summary(f), "verdict")
				for name, works in f.limbs do expect.equal(s.limbs[name], works, name) end
				for bound, proof in kept do
					if proofs[bound] == proof then reused += 1 else lost += 1 end
				end
				if not f.alive and f.arms == 0 then break end
			end
			if round % 5 == 0 then task.wait() end
		end
		expect.truthy(reused > 100 and lost > 100, "both ways were exercised")
		return `{reused} proofs reused, {lost} renewed or lost`
	end)
	t.test("strength: equals the smallest separating set found by brute force on 40 random structures", function()
		local rng, nonzero = Random.new(21), 0
		for case_ = 1, 40 do
			local g = VoxelGrid.new(3, 5, 2, 1)
			for z = 0, 1 do for y = 0, 4 do for x = 0, 2 do if rng:NextNumber() < 0.72 then g:fill(x, y, z, 1, 1) end end end end
			local from, to, middle = {}, {}, {}
			for _, idx in g:occupied() do
				local _, y = g:coords(idx)
				table.insert(if y == 4 then from elseif y == 0 then to else middle, idx)
			end
			local flow, cut = Integrity.strength(g, from, to, math.huge)
			local function connected(removed)
				local seen, stack = {}, {}
				for _, i in from do if not removed[i] then seen[i] = true; table.insert(stack, i) end end
				while #stack > 0 do
					local i = table.remove(stack)
					if table.find(to, i) then return true end
					for _, o in g.offsets do
						local n = i + o
						if g:isOccupied(n) and not removed[n] and not seen[n] then seen[n] = true; table.insert(stack, n) end
					end
				end
				return false
			end
			-- the returned set really separates, and has as many cells as the flow
			local set = {}
			for _, i in cut do set[i] = true end
			expect.equal(#cut, flow, "cut size"); expect.equal(connected(set), false, "cut separates")
			-- nothing smaller does: try every subset with flow-1 cells
			local all, tried = middle, 0
			local function subsets(start, left, removed)
				if left == 0 then tried += 1; expect.truthy(connected(removed), `a smaller cut exists in case {case_}`); return end
				for i = start, #all - left + 1 do removed[all[i]] = true; subsets(i + 1, left - 1, removed); removed[all[i]] = nil end
			end
			if flow > 0 then nonzero += 1; subsets(1, math.min(flow - 1, 3), {}) end
		end
		expect.truthy(nonzero > 15, "enough connected cases")
		return `{nonzero} connected structures`
	end)
	t.test("strength: an overstretched link breaks at its thin remnant, not in the solid material beside it", function()
		for res = 1, 2 do
			local g, b = body(res)
			remove(g, res, 3, 9, 0, 7, 9, 1); remove(g, res, 3, 9, 2, 6, 9, 2)
			local weak = Integrity.weakCells(b, g)
			expect.equal(#weak, res * res, "one remnant column")
			for _, idx in weak do
				local x, y, z = g:coords(idx)
				expect.equal(`{x // res},{y // res},{z // res}`, "7,9,2", "place")
			end
		end
	end)
	t.test("strength: a hand reduced to one voxel is not destroyed for being an end", function()
		local g, b = body(1)
		remove(g, 1, 9, 6, 0, 10, 6, 2); remove(g, 1, 9, 7, 0, 10, 7, 1); remove(g, 1, 9, 7, 2, 9, 7, 2)
		expect.equal(#Integrity.weakCells(b, g), 0); expect.equal(Integrity.evaluate(b, g).limbs.RightArm, false)
	end)
	t.test("strength: reroutes around an earlier path (needs flow cancelling)", function()
		-- two exits, but the straight path through the middle would block both unless it is undone
		local g = VoxelGrid.new(3, 4, 1, 1)
		for _, c in { { 0, 3 }, { 1, 3 }, { 1, 2 }, { 0, 2 }, { 2, 2 }, { 0, 1 }, { 1, 1 }, { 2, 1 }, { 0, 0 }, { 2, 0 } } do g:fill(c[1], c[2], 0, 1, 1) end
		local from, to = { g:index(0, 3, 0), g:index(1, 3, 0) }, { g:index(0, 0, 0), g:index(2, 0, 0) }
		expect.equal((Integrity.strength(g, from, to, math.huge)), 2)
	end)

	---------------------------------------------------------------- survival rules, resolutions 1 and 2
	case("status: undamaged", WHOLE)
	case("status: a chip off the head changes nothing", WHOLE, { 5, 17, 0, 5, 17, 0 })
	case("status: head severed at the neck is fatal", "dead:HeadLost arms 2 legs 2 Dead kick false", { 4, 13, 0, 6, 13, 2 })
	case("status: neck held by 2 of 9 voxels breaks and is fatal", "dead:HeadLost arms 2 legs 2 Dead kick false", { 4, 13, 0, 6, 13, 1 }, { 4, 13, 2, 4, 13, 2 })
	case("status: neck held by 3 of 9 voxels survives", WHOLE, { 4, 13, 0, 6, 13, 1 })
	case("status: head mostly destroyed is fatal although the neck holds", "dead:HeadLost arms 2 legs 2 Dead kick false", { 3, 15, 0, 7, 17, 2 })
	case("status: shallow torso cut is survivable", WHOLE, { 3, 9, 0, 7, 9, 0 })
	case("status: torso cut through is fatal", "dead:TorsoSplit arms 2 legs 0 Dead kick false", { 3, 9, 0, 7, 9, 2 })
	case("status: torso cut high, lower part stays the body: still reported as a torso split", "dead:TorsoSplit arms 0 legs 2 Dead kick false", { 3, 10, 0, 7, 10, 2 })
	case("status: torso held by one voxel is fatal", "dead:TorsoSplit arms 2 legs 0 Dead kick false", { 3, 9, 0, 7, 9, 1 }, { 3, 9, 2, 6, 9, 2 })
	case("status: torso held by two separate voxels is fatal (D2)", "dead:TorsoSplit arms 2 legs 0 Dead kick false", { 3, 9, 1, 7, 9, 1 }, { 4, 9, 0, 7, 9, 0 }, { 3, 9, 2, 6, 9, 2 })
	case("status: torso held by 4 of 15 voxels survives", WHOLE, { 3, 9, 0, 7, 9, 1 }, { 3, 9, 2, 3, 9, 2 })
	case("status: a slanted torso cut is judged by its own weakest section, not by a level plane", "dead:TorsoSplit arms 2 legs 0 Dead kick false",
		{ 3, 8, 0, 3, 8, 2 }, { 4, 8, 0, 4, 9, 2 }, { 5, 9, 0, 5, 9, 2 }, { 6, 9, 0, 6, 10, 2 }, { 7, 10, 0, 7, 10, 1 })
	case("status: left arm lost", "alive arms 1 legs 2 Normal kick true", { 2, 11, 0, 2, 12, 2 })
	case("status: right arm lost", "alive arms 1 legs 2 Normal kick true", { 8, 11, 0, 8, 12, 2 })
	case("status: both arms lost is survivable and still kicks", "alive arms 0 legs 2 Normal kick true", { 2, 11, 0, 2, 12, 2 }, { 8, 11, 0, 8, 12, 2 })
	case("status: partial arm damage leaves the arm working", WHOLE, { 9, 9, 0, 10, 9, 1 })
	case("status: an arm hanging by one voxel breaks off", "alive arms 1 legs 2 Normal kick true", { 9, 9, 0, 10, 9, 1 }, { 9, 9, 2, 9, 9, 2 })
	case("status: hand cut off, forearm still there: the arm does not work", "alive arms 1 legs 2 Normal kick true", { 9, 8, 0, 10, 8, 2 })
	case("status: left leg lost hops", "alive arms 2 legs 1 Hop kick true", { 3, 5, 0, 4, 5, 2 })
	case("status: right leg cut at the shin hops", "alive arms 2 legs 1 Hop kick true", { 6, 2, 0, 7, 2, 2 })
	case("status: both legs lost is fatal", "dead:LegsLost arms 2 legs 0 Dead kick false", { 3, 4, 0, 4, 4, 2 }, { 6, 2, 0, 7, 2, 2 })
	case("status: losing only the soles is harmless (D3)", WHOLE, { 3, 0, 0, 4, 0, 2 }, { 6, 0, 0, 7, 0, 2 })
	case("status: head and leg in one batch give one verdict", "dead:HeadLost arms 2 legs 1 Dead kick false", { 4, 13, 0, 6, 13, 2 }, { 3, 4, 0, 4, 4, 2 })
	case("status: body split lengthways is fatal", "dead:TorsoSplit arms 1 legs 1 Dead kick false", { 5, 6, 0, 5, 17, 2 })

	t.test("status: head threshold is exact", function()
		-- 69 head voxels, keep 0.5: 35 remain = alive, 34 = dead. The neck (9) stays untouched.
		for _, c in { { 34, true }, { 35, false } } do
			local g, b = body(1)
			local left = c[1]
			for z = 0, 2 do for y = 17, 14, -1 do for x = 3, 7 do
				if left > 0 and not (x == 5 and y == 14) then g:damage(g:index(x, y, z), 255); left -= 1 end
			end end end
			expect.equal(left, 0, "removed")
			expect.equal(Integrity.evaluate(b, g).integrity.Head, (69 - c[1]) / 69, "share")
			expect.equal(Integrity.evaluate(b, g).limbs.Head, c[2], `{c[1]} voxels removed`)
		end
	end)
	t.test("status: never improves as voxels disappear (200 random orders of destruction)", function()
		local rng = Random.new(8)
		for _ = 1, 20 do
			local g, b = body(1)
			local before = Integrity.evaluate(b, g)
			for _ = 1, 10 do
				local cells = g:occupied()
				for _ = 1, 12 do g:damage(cells[rng:NextInteger(1, #cells)], 255) end
				local now = Integrity.evaluate(b, g)
				for name, works in now.limbs do expect.truthy(before.limbs[name] or not works, `{name} came back`) end
				expect.truthy(before.alive or not now.alive, "came back to life")
				before = now
			end
		end
	end)
	t.test("status: a creature with four arms and six legs needs only its own plan", function()
		local g = VoxelGrid.new(9, 6, 14, 0.3)
		local function fill(x0, y0, z0, x1, y1, z1, region) for z = z0, z1 do for y = y0, y1 do for x = x0, x1 do g:fill(x, y, z, region, 1) end end end end
		fill(3, 3, 0, 5, 5, 13, 1)
		local function b3(x0, y0, z0, x1, y1, z1) return { min = Vector3.new(x0, y0, z0), max = Vector3.new(x1, y1, z1) } end
		local parts = { { name = "Trunk", kind = "Vital", region = 1, keep = 0.5, cause = "TrunkLost" } }
		local region = 1
		for i = 0, 5 do
			region += 1
			local x, z = if i % 2 == 0 then 2 else 6, (i // 2) * 5
			fill(x, 0, z, x, 4, z + 1, region)
			table.insert(parts, { name = `Leg{i + 1}`, kind = "Leg", region = region, keep = 0.4, tip = b3(x, 0, z, x + 1, 1, z + 2), tipKeep = 0.5, link = { from = b3(x, 0, z, x + 1, 1, z + 2), to = b3(4, 3, z, 5, 6, z + 2), keep = 0.5 } })
		end
		local b = Integrity.bind({ parts = parts, legsToWalk = 5, legsToLive = 3 }, g, 1)
		local function lose(i) for _, idx in b.bound[i + 1].tip do g:damage(idx, 255) end return Integrity.evaluate(b, g) end
		expect.equal(lose(1).locomotion, "Normal", "5 legs"); expect.equal(lose(2).locomotion, "Hop", "4 legs")
		expect.equal(lose(3).alive, true, "3 legs"); expect.equal(lose(4).cause, "LegsLost", "2 legs")
	end)
end
