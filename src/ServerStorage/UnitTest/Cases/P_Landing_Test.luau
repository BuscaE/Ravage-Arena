--!native
-- When a blow lands: at which moment of a swing its cut is committed, and that it is committed once per body. The table in
-- the results is the measurement; run it again after changing moves, bodies or World.sweep.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local Arena = require(Lab.Arena)
	local Legs = require(Lab.Legs)
	local Support = require(game:GetService("ServerStorage").UnitTest.Support)
	local expect = t.expect

	local DT = 1 / 60
	local STANCES = { stand = Vector3.zero, left = Vector3.new(-1, 0, 0), right = Vector3.new(1, 0, 0), retreat = Vector3.new(0, 0, -0.6) }

	type Strike = { weapon: string, move: string, at: { Vector3 }, wish: Vector3?, pitch: number?, dts: (() -> number)?, rtt: number? }
	-- One attack at Players standing at `at`, who face the attacker. Everything about each of them, in action time.
	local function strike(spec: Strike)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local world = arena.world
		local a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(), weapon = spec.weapon })
		local victims, rows = {}, {}
		for i, position in spec.at do
			local v = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(position, Vector3.zero) })
			victims[i] = v
			rows[i] = { commits = {}, cells = 0, ids = Support.gridIds(v.character.structure.grid), source = v.character.structure.source }
			local legs = Legs.new(v.character, { others = function() return { a.character } end })
			if spec.wish then legs:steer(spec.wish, nil) end
		end
		Legs.new(a.character, { others = function()
			local list = {}
			for i, v in victims do list[i] = v.character end
			return list
		end })
		for _ = 1, 10 do arena:step(DT) end
		local sweep = world.sweep
		world.sweep = function(self, attack, segments)
			sweep(self, attack, segments)
			for i, v in victims do
				local hits = self.contacts[attack] and self.contacts[attack][v.character.structure]
				for _, at in if hits then hits.at else {} do
					rows[i].first, rows[i].last = math.min(rows[i].first or at, at), math.max(rows[i].last or at, at)
				end
			end
		end
		arena.listener = {
			damaged = function(f, cells)
				local i = table.find(victims, f)
				if i then
					table.insert(rows[i].commits, arena.clock - a.machine.since)
					rows[i].cells += #cells
				end
			end,
		}
		local ok, why = arena:request(a, { kind = "Attack", move = spec.move, pitch = spec.pitch or -0.1 }, spec.rtt)
		assert(ok, why)
		local action = a.machine.action
		local hitBy = {} -- structure id -> how often this swing changed it
		for _ = 1, 2000 do
			for _, r in arena:step(if spec.dts then spec.dts() else DT) do
				hitBy[r.structure] = (hitBy[r.structure] or 0) + 1
			end
			local now = a.machine.action
			if not now or now.id ~= action.id then break end
		end
		for _, row in rows do
			row.lost = Support.minus(row.ids, Support.liveIds(world, row.source))
		end
		local leaked = next(world.contacts) ~= nil or next(world.left) ~= nil
		arena:clear()
		folder:Destroy()
		return rows, hitBy, leaked
	end

	local function straight(distance: number): { Vector3 }
		return { Vector3.new(0, 0, -distance) }
	end

	for _, id in { "Longsword", "Katana", "Hammer", "Kick" } do
		t.test(`landing: the {id} commits its cut as it leaves the body, standing and moving`, function()
			local n, touch, leave, worst, late = 0, 0, 0, 0, {}
			for name, move in Weapons.get(id).moves do
				if move.ultimate or name == Weapons.get(id).armless then continue end -- see P_Ultimate_Test, P_Armless_Test
				for stance, wish in STANCES do
					for _, distance in if id == "Kick" then { 2.4, 2.8 } else { 2.5, 3.3, 4.2 } do
						local row = strike({ weapon = if id == "Kick" then "Longsword" else id, move = name, at = straight(distance), wish = wish })[1]
						expect.truthy(#row.commits <= 1, `{name} {stance} {distance}: committed {#row.commits} times`)
						local at = row.commits[1]
						if not at then continue end
						local after = at - row.last
						n += 1
						touch += at - row.first
						leave += after
						worst = math.max(worst, after)
						-- a hammer ends its blow in the body; its window for contacts is part of the blow
						local most = 2 * DT + 0.01 + (if move.profile.impact then move.profile.impact.window else 0)
						if after > most then
							table.insert(late, `{name} {stance} {distance}: {math.round(after * 1000)} ms after the last contact`)
						end
					end
				end
			end
			expect.truthy(n >= 2, `{n} hits`)
			-- a gap in the contacts that turns out to be the end of them is waited out once in a while
			expect.truthy(#late <= n * 0.15, table.concat(late, "; "))
			return string.format("%d hits, touch to cut %.0f ms, leaving to cut %.0f ms, worst %.0f ms", n, touch / n * 1000, leave / n * 1000, worst * 1000)
		end)
	end

	t.test("landing: one swing through two bodies cuts each of them once, each at its own moment", function()
		local rows, hitBy, leaked = strike({ weapon = "Longsword", move = "Slash", at = { Vector3.new(1.9, 0, -2.7), Vector3.new(-1.6, 0, -2.9) } })
		expect.equal(#rows[1].commits, 1, "first body"); expect.equal(#rows[2].commits, 1, "second body")
		expect.truthy(rows[1].cells > 0 and rows[2].cells > 0)
		expect.truthy(rows[1].commits[1] < rows[2].commits[1] - 0.015, `at {rows[1].commits[1]} and {rows[2].commits[1]}`)
		for id, times in hitBy do expect.equal(times, 1, `structure {id}`) end
		expect.truthy(not leaked, "the swing leaves nothing behind")
		return string.format("cut at %.0f and %.0f ms", rows[1].commits[1] * 1000, rows[2].commits[1] * 1000)
	end)

	t.test("landing: the pieces a swing cuts off are not cut again by it", function()
		for _, move in { "Slash", "Chop" } do
			local rows, hitBy = strike({ weapon = "Longsword", move = move, at = straight(3.3) })
			expect.truthy(rows[1].cells > 0, "it cuts")
			local n = 0
			for _, times in hitBy do n += times end
			expect.equal(n, 1, `{move}: structures changed`)
		end
	end)

	-- Katana, Kesa, low: a hand is touched one voxel deep, 17 ms before the blade reaches the thigh behind it. An animated
	-- body is interpolated between steps, which moves one or two voxels with the frame rate, also without all this.
	t.test("landing: a gap inside the body does not end the cut, at any frame rate", function()
		local out = {}
		for _, case in { { "Katana", "Kesa", 4.2, -0.6 }, { "Katana", "Kesa", 3.3, -0.6 }, { "Longsword", "Slash", 3.3, -0.1 } } do
			local function run(dts)
				local row = strike({ weapon = case[1], move = case[2], at = straight(case[3]), pitch = case[4], dts = dts })[1]
				return row.lost, row.cells
			end
			local reference, cells = run(function() return 1 / 240 end)
			expect.truthy(cells > 50, `{case[2]} at {case[3]}: only {cells} cells`)
			local function same(dts, what)
				local other = run(dts)
				local differ = Support.count(Support.minus(reference, other)) + Support.count(Support.minus(other, reference))
				expect.truthy(differ <= 0.03 * cells, `{case[2]} {case[3]} {what}: {differ} voxels differ of {cells}`)
			end
			for _, fps in { 60, 30, 12 } do
				same(function() return 1 / fps end, `at {fps} fps`)
			end
			local rng = Random.new(5)
			same(function() return rng:NextNumber(1 / 120, 1 / 12) end, "with jitter")
			table.insert(out, `{case[1]} {case[2]} {case[3]}: {cells}`)
		end
		return table.concat(out, ", ")
	end)
end
