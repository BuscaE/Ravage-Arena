--!native
-- Two who strike at each other: whose blow counts, and when their blades meet.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local ClashSweep = require(Core.ClashSweep)
	local Arena = require(Lab.Arena)
	local CombatState = require(Core.CombatState)
	local Weapons = require(Core.Weapons)
	local World = require(Lab.World)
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
		-- Aimed a little down: whoever chops bends so low that a level slash passes over the head.
		local o = { starts = { 0.03, 0.19 }, moves = { "Chop", "Slash" }, distance = 2.8, pitch = { -0.2, -0.2 } }
		local r = exchange(o)
		expect.truthy(r.lost[2] > 30 and r.lost[1] == 0, `{r.lost[1]} and {r.lost[2]}`)
		o.weight = 3
		local heavy = exchange(o)
		expect.truthy(heavy.lost[2] > 30, "it is cut all the same"); expect.truthy(not heavy.broken[2])
		expect.truthy(heavy.lost[1] > 30, `and strikes back ({heavy.lost[1]})`)
	end)

	-- A cut into somebody whose windup is nearly over. Returns whether it broke the blow, whether a limb was lost, how large the
	-- wound was, and whether the victim lives.
	local function cutInto(o)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local kit = table.clone(Kit.get(o.kit))
		kit.steady = o.steady
		local a = arena:spawn({ kitName = "Player", frame = CFrame.new(), weapon = "Longsword" })
		local v = arena:spawn({ kit = kit, frame = CFrame.lookAt(Vector3.new(0, 0, -o.distance), Vector3.zero), weapon = o.weapon })
		local body, wound = v.character.structure, 0
		local spent = World.spent
		World.spent = function(world, attack)
			local at, holds = spent(world, attack) -- what lies behind armour that stops the blade is no wound
			local hits = world.contacts[attack] and world.contacts[attack][body]
			wound = if hits then math.max(wound, world:wound(body, hits)) else wound
			return at, holds
		end
		local own, theirs = Weapons.get("Longsword").moves[o.move], Weapons.get(o.weapon).moves[o.heavy]
		local start = math.max(0, own.startup + 0.05 - theirs.startup * 0.8)
		assert(arena:request(a, { kind = "Attack", move = o.move, pitch = o.pitch }))
		local asked, broken = false, false
		for i = 0, 40 do
			if not asked and i / 60 >= start then
				asked = true
				assert(arena:request(v, { kind = "Attack", move = o.heavy, pitch = 0 }))
			end
			arena:step(1 / 60)
			broken = broken or (v.machine.action ~= nil and v.machine.action.kind == "Stagger") -- also when it lost the weapon
		end
		World.spent = spent
		local lost = false
		for _, works in v.status.limbs do lost = lost or not works end
		local alive = v.status.alive
		arena:clear(); folder:Destroy()
		return broken, lost, wound, alive
	end

	t.test("exchange: a steady body strikes on through a cut, but not without an arm", function()
		local through, stopped, rows = 0, 0, {}
		for _, move in { "Slash", "Backslash", "Chop" } do
			for _, at in { { 3.2, 0 }, { 4, -0.1 } } do
				local o = { kit = "Brute", weapon = "Cleaver", heavy = "Execute", move = move, distance = at[1], pitch = at[2], steady = 1.5 }
				local broken, lost, wound, alive = cutInto(o)
				table.insert(rows, string.format("%s %.1f: %.2f%s%s", move, at[1], wound, if lost then " limb" else "", if broken then " broken" else ""))
				if alive then
					expect.equal(broken, lost or wound >= 1.5, rows[#rows])
					if broken then stopped += 1 elseif wound >= CombatState.STEADY then
						through += 1
						o.steady = nil
						expect.truthy((cutInto(o)), `{rows[#rows]}: breaks the blow of anybody else`)
					end
				end
			end
		end
		expect.truthy(through > 0 and stopped > 0, `{through} struck on, {stopped} did not: {table.concat(rows, "; ")}`)
		return table.concat(rows, "; ")
	end)

	t.test("exchange: nobody can be kept from striking: after a broken blow the answer comes, however slow it is", function()
		-- One cuts without pause; the other strikes back as soon as it can, or a while later. Its body forgets every wound, so
		-- that only the rule decides.
		local rows = {}
		for _, o in { { "Longsword", "Chop", 0 }, { "Cleaver", "Execute", 0 }, { "Cleaver", "Execute", 0.6 } } do
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false })
			local a = arena:spawn({ kitName = "Player", frame = CFrame.new(), weapon = "Longsword" })
			local v = arena:spawn({ kitName = "Player", frame = CFrame.lookAt(Vector3.new(0, 0, -3), Vector3.zero), weapon = o[1] })
			local world = arena.world
			world.wound = function(_, s) return if s == v.character.structure then 1 else 0 end
			world.commitAll = function(_, attacks)
				for _, attack in attacks do world:cancel(attack) end
				return {}
			end
			local broken, struck, inARow, worst = 0, 0, 0, 0
			local firm, free, last = nil, 0, nil
			for _ = 1, 60 * 12 do
				arena:request(a, { kind = "Attack", move = if a.machine.action then "Backslash" else "Slash", pitch = 0 })
				local action = v.machine.action
				free = if action then 0 else free + 1 / 60
				if not action and free > o[3] then arena:request(v, { kind = "Attack", move = o[2], pitch = 0 }) end
				arena:step(1 / 60)
				action = v.machine.action
				if v.machine.firm ~= firm and action and action.kind == "Stagger" then
					firm = v.machine.firm
					broken += 1; inARow += 1
					worst = math.max(worst, inARow)
				end
				local attack = v.character.attack
				local met = action and action.kind == "Attack" and action.stopAt -- its blade met the other's
				if attack and attack ~= last and (met or attack.elapsed >= attack.startup + attack.active * 0.9) then
					last = attack
					struck += 1; inARow = 0
				end
			end
			table.insert(rows, `{o[2]} after {o[3]} s: {broken} broken, {struck} struck, at most {worst} in a row`)
			expect.truthy(broken > 0, `{rows[#rows]}: the rule is at work`)
			expect.equal(worst, 1, rows[#rows])
			expect.truthy(struck >= broken - 1, rows[#rows])
			arena:clear(); folder:Destroy()
		end
		return table.concat(rows, "; ")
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
