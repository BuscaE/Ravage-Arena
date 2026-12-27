--!nocheck
-- How much one step of the arena may have to do when a giant or a hammer strikes: in cells looked at, rays and parts, which are the same
-- on every computer. Every limit is a third above what was needed when it was set; before that it was three to ten times as much, and
-- the server stood still for a moment with every heavy blow (docs/combat-test-results.md). To see where time goes: UnitTest/StepClock.
return function(t)
	local expect, here = t.expect, t.here
	local SS, Core = game:GetService("ServerStorage"), game:GetService("ReplicatedStorage").VoxelCore
	local Arena, Legs = require(SS.VoxelLab.Arena), require(SS.VoxelLab.Legs)
	local Connectivity, Impact, Integrity, Kit, VoxelGrid, Weapons, Work = require(Core.Connectivity), require(Core.Impact), require(Core.Integrity),
		require(Core.Kit), require(Core.VoxelGrid), require(Core.Weapons), require(Core.Work)

	-- The most of everything that any single step of these blows needs. One after the other, on the same body.
	local function most(by, weapon, moves, kit, held, gap)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false, hidden = Instance.new("Folder"), spread = true })
		local a = arena:spawn({ kitName = by, weapon = weapon, loadout = if weapon then { weapon } else nil, frame = CFrame.new(0, 0, gap) })
		local v = arena:spawn({ kitName = kit, weapon = held, loadout = if held then { held } else nil, frame = CFrame.Angles(0, math.pi, 0) })
		local stand = v.character.now.frame
		v.character.drive = function() return stand, 0 end
		local legs = Legs.new(a.character, { exclude = arena.walls, group = arena.group, others = function() return { a.character, v.character } end })
		local need, struck, before = {}, 0, {}
		local function step()
			for k in Work do Work[k] = 0 end
			for k, n in if here then here.counted else {} do before[k] = n end
			legs:steer(Vector3.zero, 0)
			for _, r in arena:step(1 / 60) do struck += if r.contacts > 0 then 1 else 0 end
			for k, n in Work do need[k] = math.max(need[k] or 0, n) end
			for k, n in if here then here.counted else {} do need[k] = math.max(need[k] or 0, n - before[k]) end
		end
		for i = 0, 5 do
			if not v.status.alive then break end
			a.character.now.frame = CFrame.new(0, 0, gap)
			for _ = 1, 8 do step() end
			arena:request(a, { kind = "Attack", move = moves[i % #moves + 1], pitch = 0 })
			for _ = 1, 400 do step(); if not a.machine.action then break end end
			for _ = 1, 20 do step() end
		end
		arena:clear(); folder:Destroy()
		return need, struck
	end
	local LIMIT = { strike = 2700, searches = 24, flow = 2700, label = 9000, bridge = 520, rays = 170, boxes = 0, instances = math.huge }
	LIMIT.instances = 130 -- because pieces and corpses get their parts over several steps (Config.BuildMost)
	for _, c in {
		{ "Stalker", nil, { "Pounce" }, "Player", "Longsword", 5 }, { "Ravager", nil, { "Ram" }, "Player", "Longsword", 7 }, { "Colossus", nil, { "Stomp" }, "Player", "Longsword", 6 },
		{ "Player", "Hammer", { "Smash", "Swing" }, "Raider", "Longsword", 3 }, { "Player", "Hammer", { "Smash", "Swing" }, "Ravager", nil, 4 }, { "Player", "Hammer", { "Smash", "Swing" }, "Colossus", nil, 4 },
		{ "Player", "Longsword", { "Slash", "Chop", "Backslash" }, "Gladiator", "Gladius", 3 },
		-- light cuts that a player's body holds: how far they may go is asked in every step in which the edge is in it
		{ "Raider", "Longsword", { "Slash", "Backslash" }, "Player", "Longsword", 3 }, { "Player", "Katana", { "Kesa", "Rise" }, "Player", "Longsword", 3 },
	} do
		t.test(`work: a step in which {c[1]} strikes {c[4]} ({table.concat(c[3], ", ")}) looks at no more than it needs`, function()
			local need, struck = most(table.unpack(c, 1, 6))
			expect.truthy(struck > 0, "nothing was struck")
			local told = {}
			for k, n in need do table.insert(told, `{k} {n}`) end
			table.sort(told)
			for k, n in need do expect.truthy(n <= LIMIT[k], `{k}: {n}, at most {LIMIT[k]} ({table.concat(told, ", ")})`) end
			return table.concat(told, ", ")
		end)
	end

	t.test("work: a link that has lost some of its paths looks only for those, and one that is severed for none", function()
		local kit = Kit.get("Ravager")
		local grid = kit.build(1, 0.3, 100)
		local body = Integrity.bind(kit.body, grid, 1)
		local proofs = table.clone(body.proofs)
		local widest
		for _, b in body.bound do if not widest or b.need > widest.need then widest = b end end
		local path = proofs[widest].paths[1]
		grid:damage(path[#path // 2], 255)
		for k in Work do Work[k] = 0 end
		Integrity.weakCells(body, grid, proofs)
		local mended = Work.searches
		for k in Work do Work[k] = 0 end
		Integrity.weakCells(body, grid)
		expect.truthy(widest.need > 5 and mended <= 2 and Work.searches > mended, `{mended} searches with what was known, {Work.searches} without, for {widest.need} paths`)
		-- all of its paths gone, with everything between the two ends
		local ends = {}
		for _, list in { widest.from, widest.to } do for _, idx in list do ends[idx] = true end end
		for _, idx in grid:occupied() do if not ends[idx] then grid:damage(idx, 255) end end
		Integrity.weakCells(body, grid, proofs)
		for k in Work do Work[k] = 0 end
		expect.equal(#Integrity.weakCells(body, grid, proofs), 0); expect.equal(Integrity.evaluate(body, grid, proofs).alive, false)
		expect.equal(Work.searches, 0, "searches for a body whose links are all severed")
		return `{mended} searches, not {widest.need}`
	end)

	t.test("work: plates that let go cost what they are large, not what the body is", function()
		local kit = Kit.get("Gladiator")
		local grid = kit.build(1, 0.3, 100)
		grid.thin = table.clone(Integrity.bind(kit.body, grid, 1).thin)
		local plate, cells = nil, 0
		for _, idx in grid:occupied() do
			local r = buffer.readu8(grid.region, idx)
			if r >= VoxelGrid.PLATE then plate = plate or r; cells += if r == plate then 1 else 0 end
		end
		expect.truthy(plate, "a Gladiator without a plate")
		local apart = { [plate] = true }
		local found = Connectivity.label(grid, apart)
		for k in Work do Work[k] = 0 end
		Connectivity.weakest(grid, found, 1000, apart)
		expect.truthy(Work.bridge < cells + 0.25 * grid.count, `{Work.bridge} cells looked at, the plate has {cells}, the body {grid.count}`)
		return `{Work.bridge} cells for a plate of {cells} on a body of {grid.count}`
	end)

	t.test("work: the flood of a blunt blow gives every cell its nearest source, as a search from every source by itself does", function()
		local rng = Random.new(4)
		local profile = Weapons.get("Hammer").moves.Smash.profile
		for round = 1, 12 do
			-- A full block: there the way through the material is never longer than the straight one.
			local grid = VoxelGrid.new(9, 9, 9, 0.2)
			for x = 0, 8 do for y = 0, 8 do for z = 0, 8 do grid:fill(x, y, z, 2, 100, 0) end end end
			local hits = { map = {}, at = {}, order = {}, duplicates = 0 }
			local way = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)).Unit * 40
			for _ = 1, 5 do
				local idx = grid:index(rng:NextInteger(0, 8), rng:NextInteger(0, 8), rng:NextInteger(0, 8))
				if not hits.map[idx] then hits.map[idx], hits.at[idx] = way, 0; table.insert(hits.order, idx) end
			end
			local function away(idx)
				local best = math.huge
				for _, source in hits.order do
					local d = grid:center(idx) - grid:center(source)
					local along = d:Dot(way.Unit)
					best = math.min(best, if along <= 0 then d.Magnitude else math.sqrt(math.max(0, d:Dot(d) - along * along) + (along / 1.5) ^ 2))
				end
				return best
			end
			local taken, farthest, nearest = {}, 0, math.huge
			for _, blow in Impact.strike(grid, hits, profile) do taken[blow.idx] = blow.damage; farthest = math.max(farthest, away(blow.idx)) end
			for _, idx in grid:occupied() do if not taken[idx] then nearest = math.min(nearest, away(idx)) end end
			expect.truthy(next(taken) ~= nil, "it harms nothing")
			expect.truthy(farthest <= nearest + 0.03, string.format("round %d: harmed at %.3f studs, but not at %.3f", round, farthest, nearest))
		end
	end)
end
