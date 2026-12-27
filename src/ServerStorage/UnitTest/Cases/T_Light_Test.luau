--!nocheck
-- What a player's body cannot live without holds the first light cut (Integrity.holds): neck and skull, the belly, the last leg. The edge
-- stops halfway and leaves a wound; the next one goes through, from wherever it comes. Heavy blows go through at once, and opponents
-- hold nothing.
return function(t)
	local expect = t.expect
	local SS, Core = game:GetService("ServerStorage"), game:GetService("ReplicatedStorage").VoxelCore
	local Arena, Holding, Integrity, Kit, VoxelGrid, Weapons = require(SS.VoxelLab.Arena), require(Core.Holding), require(Core.Integrity), require(Core.Kit),
		require(Core.VoxelGrid), require(Core.Weapons)

	-- Blows one after the other at somebody who stands still: { move, pitch, side, gap }. What each has left of them.
	local function blows(kit, weapon, list, prepare)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false, hidden = Instance.new("Folder") })
		local a = arena:spawn({ kitName = "Player", weapon = weapon, loadout = { weapon }, frame = CFrame.new(0, 0, 3) })
		local v = arena:spawn({ kitName = kit, weapon = "Longsword", loadout = { "Longsword" }, frame = CFrame.Angles(0, math.pi, 0) })
		local stand, s = v.character.now.frame, v.character.structure
		v.character.drive = function() return stand, 0 end
		if prepare then prepare(s) end
		local out = {}
		for _, b in list do
			local gap, side = b[4] or 3.2, b[3] or 0
			local at = CFrame.new(0, 0, gap) * CFrame.Angles(0, math.atan2(side, gap), 0)
			a.character.drive = function() return at, 0 end
			for _ = 1, 40 do arena:step(1 / 60) end
			local before = s.grid.count
			expect.truthy(arena:request(a, { kind = "Attack", move = b[1], pitch = b[2] }), `{weapon} {b[1]}`)
			for _ = 1, 240 do arena:step(1 / 60); if not a.machine.action then break end end
			local left = {}
			for _, bound in s.body.bound do
				left[bound.part.name] = if bound.way then (Integrity.strength(s.grid, bound.from, bound.stem, #bound.way.paths)) / #bound.way.paths else 1
			end
			table.insert(out, { taken = before - s.grid.count, alive = v.status.alive, cause = v.status.cause, legs = v.status.legs, left = left })
			if not v.status.alive then break end
		end
		arena:clear(); folder:Destroy()
		return out
	end

	-- A body that holds nothing, like everybody's before.
	local function bare(s)
		local plan = table.clone(s.body.plan)
		plan.holds = nil
		s.body = table.clone(s.body); s.body.plan = plan
	end

	-- Two cuts each: the second from the other side, or a little higher or lower than the first.
	local PAIRS = {
		neck = { { { 0.1, 0 }, { 0.1, 0 } }, { { 0.08, -0.2 }, { 0.13, 0.2 } }, { { 0.13, 0.15 }, { 0.08, -0.1 } } },
		belly = { { { -0.22, 0 }, { -0.22, 0 } }, { { -0.18, -0.2 }, { -0.27, 0.2 } }, { { -0.27, 0.15 }, { -0.18, -0.1 } } },
	}
	local LINK = { neck = "Head", belly = "Torso" }
	local CUTS = { { "Longsword", "Slash", "Backslash" }, { "Katana", "Crosscut", "Crosscut" }, { "Gladius", "Cut", "Cleave" } }
	for _, zone in { "neck", "belly" } do
		t.test(`light: the first cut into the {zone} is a deep wound, the second one kills, also beside the first`, function()
			local told, killed, series = {}, 0, 0
			for _, w in CUTS do
				for i, pair in PAIRS[zone] do
					local out = blows("Player", w[1], { { w[2], pair[1][1], pair[1][2] }, { w[3], pair[2][1], pair[2][2] } })
					local first, second = out[1], out[2]
					local what = `{w[1]} {i}: {first.taken} voxels, {math.round(first.left[LINK[zone]] * 100)} % left`
					expect.truthy(first.alive, `{what}: dead of the first ({first.cause})`)
					expect.truthy(first.taken >= 20, `{what}: nobody sees that wound`)
					series += 1; killed += if second and not second.alive then 1 else 0
					table.insert(told, `{what}, then {if second.alive then "alive" else second.cause}`)
				end
			end
			expect.truthy(killed >= series - 1, `{killed} of {series} dead of the second: {table.concat(told, "; ")}`)
			return `{killed} of {series} dead of the second: {table.concat(told, "; ")}`
		end)
	end

	t.test("light: one leg comes off as ever and leaves the last one alone, which holds once and falls with the next", function()
		local told = {}
		for _, w in CUTS do
			local out = blows("Player", w[1], { { w[2], -0.8, 0 }, { w[3], -0.8, 0 }, { w[2], -0.8, 0.1 }, { w[3], -0.8, -0.1 } })
			local first, legs = out[1], {}
			expect.truthy(first.alive, `{w[1]}: dead of the first`)
			expect.equal(first.legs, 1, `{w[1]}: legs after the first`)
			expect.truthy(math.max(first.left.LeftLeg, first.left.RightLeg) >= 0.75, `{w[1]}: the first went on into the last leg, {math.max(first.left.LeftLeg, first.left.RightLeg)}`)
			expect.truthy(out[2].alive, `{w[1]}: dead of the second`)
			expect.truthy(#out <= 4 and not out[#out].alive, `{w[1]}: {#out} cuts, alive {out[#out].alive}`)
			table.insert(told, `{w[1]} {#out}`)
		end
		return "cuts until the last leg is off: " .. table.concat(told, ", ")
	end)

	t.test("light: a cut that meets both legs at once takes one and leaves the other unhurt", function()
		local told, both = {}, 0
		for i = 0, 11 do -- slanted cuts from below; some of them are in the one foot before the other leg is off
			local out = blows("Player", "Katana", { { if i % 2 == 0 then "Rise" else "Kesa", -0.66 - 0.02 * (i // 2), (i % 3 - 1) * 0.2, 2.9 + 0.1 * (i % 4) }, { "Crosscut", -0.72, 0, 3.1 } })
			if out[1].legs == 1 then
				both += 1
				expect.truthy(out[2].alive, `{i}: dead of the second, {math.max(out[1].left.LeftLeg, out[1].left.RightLeg)} of the last leg was left`)
			end
			expect.truthy(out[1].alive, `{i}: dead of the first`)
		end
		expect.truthy(both >= 6, `only {both} of 12 took a leg`)
		return `{both} of 12 took a leg`
	end)

	t.test("light: the same cuts go through at once when they are heavy, and into every opponent", function()
		for _, zone in { "neck", "belly" } do
			local b = PAIRS[zone][1][1]
			local open = blows("Player", "Longsword", { { "Slash", b[1], b[2] } }, bare)
			expect.equal(open[1].alive, false, `{zone}: without it`)
			local slash = Weapons.all.Longsword.moves.Slash
			slash.light = nil
			local ok, heavy = pcall(blows, "Player", "Longsword", { { "Slash", b[1], b[2] } })
			slash.light = true
			assert(ok, heavy)
			expect.equal(heavy[1].alive, false, `{zone}: heavy`)
			expect.equal(heavy[1].taken, open[1].taken, `{zone}: heavy, voxels`)
			local raider = blows("Raider", "Longsword", { { "Slash", b[1], b[2] } })
			local same = blows("Raider", "Longsword", { { "Slash", b[1], b[2] } }, bare)
			expect.equal(raider[1].taken, same[1].taken, `{zone}: Raider`)
		end
		for _, name in { "Raider", "Assassin", "Gladiator", "Sentinel", "Champion", "Executioner", "Brute", "Ravager", "Stalker", "Colossus" } do
			expect.equal(Kit.get(name).body.holds, nil, name)
		end
		for _, look in game:GetService("ReplicatedStorage").VoxelCore.Looks:GetChildren() do
			if require(look).kit == "Player" then expect.equal(Kit.get("Player", look.Name).body.holds, true, look.Name) end
		end
	end)

	t.test("light: what follows a cut cell by cell finds the same as a search from the beginning after every cell", function()
		local kit = Kit.get("Player")
		local told, held = {}, 0
		for seed = 1, 24 do
			local rng = Random.new(seed)
			local grid = kit.build(1, 0.3, 100)
			local body = Integrity.bind(kit.body, grid, 1)
			-- What does not belong to the way is not there for the other search either: no way leads through an arm.
			local function bare(b)
				local other = table.clone(grid)
				other.state = buffer.create(grid.cells)
				buffer.copy(other.state, 0, grid.state)
				for _, idx in grid:occupied() do if buffer.readu8(b.way.place, idx) == 0 then buffer.writeu8(other.state, idx, 2) end end
				return other
			end
			for _, b in body.bound do
				if not b.way then continue end
				expect.equal(#b.way.paths, (Integrity.strength(bare(b), b.from, b.stem, 999)), `{b.part.name}: undamaged`)
				-- a slab through the body at some height and slant, cut from one side to the other
				local low, high = 1e6, -1e6
				for _, idx in b.from do local _, y = grid:coords(idx); low = math.min(low, y) end
				for _, idx in b.stem do local _, y = grid:coords(idx); high = math.max(high, y) end
				if low < high then low, high = high, low end
				local at, slant, turned = rng:NextNumber(high - 2, low + 2), rng:NextNumber(-0.8, 0.8), rng:NextNumber(-0.6, 0.6)
				local side, met = if rng:NextNumber() < 0.5 then 1 else -1, {}
				for _, idx in grid:occupied() do
					local x, y, z = grid:coords(idx)
					if math.abs(y - at - (x - grid.sx / 2) * slant - (z - grid.sz / 2) * turned) < 1 and buffer.readu8(grid.region, idx) < VoxelGrid.PLATE then table.insert(met, idx) end
				end
				table.sort(met, function(p, q)
					local px, _, pz = grid:coords(p)
					local qx, _, qz = grid:coords(q)
					if px + pz * 0.3 == qx + qz * 0.3 then return p < q end
					return (px + pz * 0.3) * side < (qx + qz * 0.3) * side
				end)
				local turn = buffer.create(grid.cells * 2)
				for n, idx in met do buffer.writeu16(turn, idx * 2, n) end
				local want = math.ceil(#b.way.paths / 2)
				local got, paths = Holding.falls(b.way, grid, b.way.paths, met, turn, want)
				local other, truth = bare(b), nil
				for n, idx in met do
					buffer.writeu8(other.state, idx, 2)
					if (Integrity.strength(other, b.from, b.stem, want)) < want then truth = n; break end
				end
				expect.equal(got, truth, `{b.part.name}, seed {seed}, {#met} cells`)
				if got then
					held += 1
				else -- the paths it hands on are real ones: enough, whole, no cell on two of them
					local seen, whole = {}, 0
					for _, path in paths do
						local good = true
						for i = 2, #path do
							good = good and table.find(grid.offsets, path[i] - path[i - 1]) ~= nil and other:isOccupied(path[i])
							if i < #path then good = good and not seen[path[i]]; seen[path[i]] = true end
						end
						whole += if good then 1 else 0
					end
					expect.truthy(whole >= want, `{b.part.name}, seed {seed}: {whole} good paths of {#paths}, {want} wanted`)
				end
			end
		end
		expect.truthy(held >= 20, `only {held} of these cuts went through half of anything`)
		return `{held} cuts through half of a link, 96 looked at`
	end)
end
