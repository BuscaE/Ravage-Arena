--!nocheck
-- What a player's body cannot live without holds the first light cut (Integrity.holds): neck and skull, the belly, the last leg. The edge
-- stops halfway and leaves a wound; the next one goes through, from wherever it comes. Heavy blows go through at once, and opponents
-- hold nothing.
return function(t)
	local expect = t.expect
	local SS, Core = game:GetService("ServerStorage"), game:GetService("ReplicatedStorage").VoxelCore
	local Arena, Integrity, Kit, Weapons = require(SS.VoxelLab.Arena), require(Core.Integrity), require(Core.Kit), require(Core.Weapons)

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
				left[bound.part.name] = if bound.intact > 0 then (Integrity.strength(s.grid, bound.from, bound.stem, bound.intact)) / bound.intact else 1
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
end
