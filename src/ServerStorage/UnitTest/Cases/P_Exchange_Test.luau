--!native
-- Two who strike at each other: whose blow counts, and when their blades meet.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local ClashSweep = require(Core.ClashSweep)
	local Arena = require(Lab.Arena)
	local expect = t.expect


	-- Two with longswords, 3 studs apart. swapped: the other way round in the arena's list. Returns what happened to each.
	local function exchange(o)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local frames = { CFrame.new(), CFrame.lookAt(Vector3.new(0, 0, -(o.distance or 3)), Vector3.zero) }
		local f = {}
		for _, i in if o.swapped then { 2, 1 } else { 1, 2 } do
			local kit = table.clone(Kit.get("Player"))
			kit.weight = if i == 2 then o.weight else nil
			f[i] = arena:spawn({ kit = kit, kitName = "Player", frame = frames[i], weapon = "Longsword" })
		end
		local r = { lost = { 0, 0 }, told = {}, broken = { false, false }, f = f }
		arena.listener = {
			damaged = function(who, cells)
				local i = if who == f[1] then 1 else 2
				r.lost[i] += #cells
			end,
			impact = function(e) table.insert(r.told, e) end,
		}
		local dt = 1 / (o.rate or 60)
		for step = 0, math.round(1.25 / dt) do
			for i = 1, 2 do
				if step == math.round((o.starts[i] or 99) / dt) then
					assert(arena:request(f[i], { kind = "Attack", move = (o.moves or {})[i] or "Slash", pitch = (o.pitch or {})[i] or 0 }))
				end
			end
			arena:step(dt)
			for i = 1, 2 do
				local a = f[i].machine.action
				r.broken[i] = r.broken[i] or (a ~= nil and a.kind == "Stagger" and a.move == nil)
			end
		end
		function r.count(kind, by)
			local n = 0
			for _, e in r.told do
				if e.kind == kind and e.by == f[by].id then n += 1 end
			end
			return n
		end
		arena:clear()
		folder:Destroy()
		return r
	end

	t.test("exchange: whoever is clearly earlier wins outright, whichever stands first in the list", function()
		for _, swapped in { false, true } do
			for first = 1, 2 do
				local second = 3 - first
				-- A chop that touches 0.1 s before a slash: without the rule both lose hundreds of voxels.
				local starts, moves = {}, {}
				starts[first], starts[second] = 0.03, 0.19
				moves[first], moves[second] = "Chop", "Slash"
				local r = exchange({ starts = starts, moves = moves, swapped = swapped, distance = 2.8, pitch = { -0.2, -0.2 } })
				expect.truthy(r.lost[second] > 30, `the later one is cut ({r.lost[second]})`)
				expect.equal(r.lost[first], 0, "the earlier one is not"); expect.equal(r.count("Flesh", second), 0, "and nobody hears a hit")
			end
		end
	end)

	t.test("exchange: a wound breaks a windup, unless the body is too heavy for it", function()
		local o = { starts = { 0.03, 0.19 }, moves = { "Chop", "Slash" }, distance = 2.8 }
		local r = exchange(o)
		expect.truthy(r.lost[2] > 30 and r.lost[1] == 0, `{r.lost[1]} and {r.lost[2]}`)
		o.weight = 3
		local heavy = exchange(o)
		expect.truthy(heavy.lost[2] > 30, "it is cut all the same"); expect.truthy(not heavy.broken[2])
		expect.truthy(heavy.lost[1] > 30, "and strikes back")
	end)

	t.test("exchange: the same one wins at any frame rate", function()
		local out = {}
		for _, rate in { 20, 30, 60, 120 } do -- the starts fall on whole frames at each of them
			local r = exchange({ starts = { 0, 0.15 }, moves = { "Chop", "Slash" }, distance = 2.8, rate = rate })
			expect.truthy(r.lost[2] > 30 and r.lost[1] == 0, `{rate} fps: {r.lost[1]} and {r.lost[2]}`)
			table.insert(out, `{rate}: {r.lost[2]}`)
		end
		return table.concat(out, ", ")
	end)

	t.test("exchange: together is together: neither breaks the other", function()
		local a = exchange({ starts = { 0, 0 } })
		local b = exchange({ starts = { 0, 0 }, swapped = true })
		expect.truthy((a.lost[1] > 0) == (a.lost[2] > 0), `{a.lost[1]} and {a.lost[2]}`)
		expect.equal(a.lost[1], b.lost[1]); expect.equal(a.lost[2], b.lost[2])
	end)

	t.test("exchange: blades that pass within a hand of each other have met; the margin makes none longer", function()
		local blade = { size = Vector3.new(0.4, 0.1, 3), offset = CFrame.new(0, 0, -1.5) }
		local function pass(height, along, room)
			-- one lies still, the other moves across it
			local from = CFrame.new(-3, height, -along) * CFrame.Angles(0, math.pi, 0)
			return ClashSweep.time(blade, CFrame.new(), CFrame.new(), blade, from, from + Vector3.xAxis * 6, room)
		end
		expect.truthy(pass(0.05, 3)); expect.equal(pass(0.4, 3), nil); expect.truthy(pass(0.4, 3, 0.4)); expect.equal(pass(0.6, 3, 0.4), nil)
		expect.equal(pass(0, 6.2, 0.4), nil, "tip to tip with air between them")
	end)
end
