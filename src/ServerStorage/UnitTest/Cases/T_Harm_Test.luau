--!native
-- What the arena itself does to bodies: solid things that move, and shapes that take what is in them. Both are blows without
-- a hand: the same voxels, armour, verdicts and reports as everything else.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Locomotion = require(Core.Locomotion)
	local Arena = require(Lab.Arena)
	local Harm = require(Lab.Harm)
	local Legs = require(Lab.Legs)
	local World = require(Lab.World)
	local expect = t.expect
	local DT = 1 / 60

	local SPIKE = { id = "Spike", kind = "Cut", damage = 130, minSpeed = 4, mass = 4, impulse = 0.3, stagger = 0.3, shove = 0 }
	local FIRE = { id = "Fire", kind = "Cut", damage = 25, minSpeed = 0, mass = 0, impulse = 0, stagger = 0, shove = 0 }
	local PRESS = { id = "Press", kind = "Cut", damage = 130, minSpeed = 2, mass = 60, impulse = 0.2, stagger = 0.8, shove = 0 }
	local STONE = {
		id = "Stone", kind = "Blunt", damage = 100, minSpeed = 6, mass = 30, impulse = 0.5, stagger = 0.8, shove = 10,
		impact = { window = 0.05, core = 1.2, reach = 2, cost = 9000, most = 3 },
	}
	-- Spikes in a square of 3 x 3 studs. They rise 1.8 studs in 0.1 s, stand, and are gone after `time`.
	local function spikes(at: Vector3, time: number, more)
		local boxes = {}
		for x = -1, 1 do for z = -1, 1 do
			table.insert(boxes, { size = Vector3.new(0.5, 1.8, 0.5), offset = CFrame.new(x * 1.1, 0.9, z * 1.1) })
		end end
		local spec = { what = "Spikes", profile = SPIKE, boxes = boxes, time = time, at = function(s: number): CFrame
			return CFrame.new(at) * CFrame.new(0, -1.8 + 18 * math.min(s, 0.1), 0)
		end }
		for key, value in more or {} do (spec :: any)[key] = value end
		return spec
	end

	local function stage(places, kitName)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, men = {}, lost = {}, by = {}, impacts = {}, reports = {}, wishes = {} }
		local all = {}
		for i, at in places do
			local f = arena:spawn({ kit = Kit.get(kitName or "Player"), frame = CFrame.new(at), weapon = if kitName then nil else "Longsword" })
			s.men[i], s.lost[f] = f, 0
			table.insert(all, f.character)
		end
		for i, c in all do s.wishes[i] = Legs.new(c, { others = function() return all end }) end
		arena.listener = {
			damaged = function(f, cells, _, by) s.lost[f] += #cells; table.insert(s.by, by or 0) end,
			impact = function(e) table.insert(s.impacts, e) end,
		}
		function s.run(seconds: number, each)
			for _ = 1, math.round(seconds / DT) do
				if each then each() end
				for _, r in arena:step(DT) do
					if r.destroyed + r.cracked > 0 then table.insert(s.reports, r) end
				end
			end
		end
		function s.done() arena:clear(); folder:Destroy() end
		s.run(0.1)
		return s
	end

	t.test("dangers: whoever loses every voxel in one commit is dead, told once, and out of the way", function()
		for _, kitName in { false, "Stalker" } do
			local s = stage({ Vector3.zero, Vector3.new(6, 0, 0) }, kitName or nil)
			local died = {}
			s.arena.listener.died = function(f, cause, by, what) table.insert(died, { f = f, cause = cause, what = what }) end
			local gone = s.men[1]
			local ALL = { id = "Abyss", kind = "Cut", damage = 255, minSpeed = 0, mass = 0, impulse = 0, stagger = 0, shove = 0 }
			expect.truthy(s.arena:harm(gone, { what = "Abyss", profile = ALL, inside = function() return 1 end }) > 1000)
			s.run(0.1)
			expect.equal(gone.character.structure.grid.count, 0); expect.equal(gone.status.alive, false); expect.equal(gone.character.active, false)
			expect.equal(#died, 1); expect.equal(died[1].f, gone); expect.equal(died[1].what, "Abyss"); expect.equal(died[1].cause, "TorsoSplit")
			s.run(1)
			expect.equal(#died, 1, "once"); expect.equal(s.men[2].status.alive, true)
			s.arena:remove(gone)
			s.run(0.1)
			expect.equal(#s.arena.fighters, 1)
			s.done()
		end
	end)

	t.test("dangers: spikes take what stands on them, once in an activation, and nobody beside them", function()
		local s = stage({ Vector3.zero, Vector3.new(4.5, 0, 0) })
		s.arena:strike(spikes(Vector3.zero, 1.5))
		s.run(0.3)
		local lost = s.lost[s.men[1]]
		expect.truthy(lost > 20, `{lost} voxels`)
		expect.truthy(s.men[1].status.alive, "and life goes on")
		s.run(1.5)
		expect.equal(s.lost[s.men[1]], lost, "standing on in them costs no more")
		expect.equal(s.lost[s.men[2]], 0, "beside them")
		expect.equal(#s.arena.dangers, 0, "it is over")
		expect.equal(next(s.arena.world.contacts), nil, "nothing is left of it")
		local first = s.impacts[1]
		expect.equal(first.weapon, "Spikes"); expect.equal(first.by, nil); expect.equal(first.swing, nil)
		expect.equal(first.on, s.men[1].id)
		s.done()
		return `{lost} voxels`
	end)

	t.test("dangers: whoever walks into standing spikes is harmed, whoever stands beside them quietly is not", function()
		local s = stage({ Vector3.new(0, 0, 4.5), Vector3.new(0, 0, -3) })
		s.arena:strike(spikes(Vector3.zero, 4))
		s.run(0.5)
		expect.equal(s.lost[s.men[1]] + s.lost[s.men[2]], 0, "they rise between the two")
		s.wishes[1]:steer(Vector3.new(0, 0, -1), 0)
		s.run(0.6)
		expect.truthy(s.lost[s.men[1]] > 5, `{s.lost[s.men[1]]} voxels of the one who walked in`)
		expect.equal(s.lost[s.men[2]], 0)
		s.done()
	end)

	t.test("dangers: who rolls is not touched by a beam, but by spikes that are still there after it", function()
		local s = stage({ Vector3.zero, Vector3.new(6, 0, 0) })
		local beam = { what = "Beam", profile = SPIKE, time = 0.2, boxes = { { size = Vector3.new(20, 0.3, 0.3), offset = CFrame.new() } }, at = function(at: number): CFrame
			return CFrame.new(0, 1.4, 3 - 30 * at)
		end }
		assert(s.arena:request(s.men[1], { kind = "Roll", yaw = math.pi }))
		s.run(Locomotion.ROLL.evadeFrom)
		s.arena:strike(beam)
		s.run(0.3)
		expect.equal(s.lost[s.men[1]], 0, "the one who rolls"); expect.truthy(s.lost[s.men[2]] > 0, "the one who stands")
		local told = false
		for _, e in s.impacts do told = told or (e.kind == "Evaded" and e.on == s.men[1].id) end
		expect.truthy(told, "and it is told")
		s.done()

		s = stage({ Vector3.zero })
		s.arena:strike(spikes(Vector3.new(0, 0, -6), 1.4, { boxes = { { size = Vector3.new(2.7, 1.8, 2.7), offset = CFrame.new(0, 0.9, 0) } } }))
		s.run(0.3)
		assert(s.arena:request(s.men[1], { kind = "Roll", yaw = math.pi }))
		s.run(Locomotion.ROLL.evadeTo)
		expect.equal(s.lost[s.men[1]], 0, "while it is over its shoulder")
		s.wishes[1]:steer(Vector3.new(0, 0, -1), 0)
		s.run(0.6)
		expect.truthy(s.lost[s.men[1]] > 5, `{s.lost[s.men[1]]} voxels: it came out among them`)
		s.done()
	end)

	t.test("dangers: fire eats from outside in, and armour holds it off twice as long", function()
		local s = stage({ Vector3.zero })
		local f = s.men[1]
		local g = f.character.structure.grid
		local whole, open = g.count, {}
		for _, idx in g:occupied() do
			for _, off in g.offsets do
				if not g:isOccupied(idx + off) then open[idx] = true; break end
			end
		end
		-- at its belly, from in front: a ring all around would weaken what holds the body together
		local shape = { what = "Fire", profile = FIRE, inside = Harm.box(CFrame.new(0, 3, -1), Vector3.new(0.9, 0.9, 2)), skin = true }
		local touched = s.arena:harm(f, shape)
		expect.truthy(touched > 10, tostring(touched))
		s.run(DT)
		for _ = 1, 2 do s.arena:harm(f, shape); s.run(DT) end
		expect.equal(g.count, whole, "three touches of a quarter each only blacken it")
		s.arena:harm(f, shape); s.run(DT)
		local gone = g:gone()
		expect.truthy(#gone >= 0.7 * touched, `{#gone} of {touched} voxels burnt`)
		for _, idx in gone do expect.truthy(open[idx], "only what lay open") end
		expect.truthy(f.status.alive)
		s.done()

		s = stage({ Vector3.zero }, "Brute")
		f = s.men[1]; g = f.character.structure.grid
		-- one place of its iron, and how often that is touched before it gives way
		local plate
		for _, idx in g:occupied() do
			if g:armored(idx) and not g:isOccupied(idx - g:index(0, 0, 1) + g:index(0, 0, 0)) then plate = idx; break end
		end
		expect.truthy(plate, "it wears some")
		local touches = 0
		repeat
			local at = World.cellPosition(f.character.structure, plate)
			expect.truthy(s.arena:harm(f, { what = "Fire", profile = FIRE, inside = Harm.ball(at, 0.25), skin = true }) > 0)
			s.run(DT); touches += 1
		until not g:isOccupied(plate) or touches > 20
		expect.equal(touches, 8, "iron")
		s.done()
		return `{#gone} voxels after 4 touches, iron after {touches}`
	end)

	t.test("dangers: a shape says how much it took, takes the lowest rank first, and nothing from the dead", function()
		local s = stage({ Vector3.zero, Vector3.new(20, 0, 0) })
		local f = s.men[1]
		local cut = table.clone(SPIKE); cut.damage = 255
		local low = { what = "Pit", profile = cut, most = 40, inside = function(p: Vector3): number? return if p.Y < 1 then p.Y else nil end }
		expect.equal(s.arena:harm(s.men[2], { what = "Pit", profile = cut, inside = Harm.ball(Vector3.zero, 5) }), 0, "far away")
		expect.equal(#s.arena.touches, 0)
		expect.equal(s.arena:harm(f, low), 40)
		local before = f.character.structure.grid.count
		s.run(DT)
		expect.truthy(before - f.character.structure.grid.count >= 40)
		for _, idx in f.character.structure.grid:gone() do
			expect.truthy(select(2, f.character.structure.grid:coords(idx)) <= 3, "from the feet up")
		end
		-- the box around a shape changes nothing but the work
		local ball = { what = "Pit", profile = FIRE, inside = Harm.ball(Vector3.new(20, 3, 0), 1) }
		local free = s.arena:harm(s.men[2], ball)
		ball.bounds = { at = CFrame.new(20, 3, 0), size = Vector3.one * 2 }
		expect.equal(s.arena:harm(s.men[2], ball), free); expect.truthy(free > 50, tostring(free))
		s.run(DT)
		local all = { what = "Pit", profile = cut, inside = Harm.box(CFrame.new(0, 4.5, 0), Vector3.new(8, 4, 8)) }
		s.arena:harm(f, all)
		s.run(DT)
		expect.equal(f.status.alive, false)
		expect.equal(s.arena:harm(f, all), 0, "dead")
		s.done()
	end)

	t.test("dangers: what several do to a body in one step is one batch with one verdict", function()
		local s = stage({ Vector3.zero })
		local f = s.men[1]
		local cut = table.clone(SPIKE)
		for _, x in { -0.5, 0.5 } do
			s.arena:harm(f, { what = "Steam", profile = cut, by = f, inside = Harm.ball(Vector3.new(x, 3, 0), 0.6), most = 20 })
		end
		s.run(DT)
		expect.equal(#s.reports, 1); expect.equal(#s.reports[1].attacks, 2)
		expect.equal(#s.by, 1); expect.equal(s.by[1], f.id, "whoever set it off")
		s.done()
	end)

	t.test("dangers: whoever threw a man into them a moment ago answers for his death, else who set them off, else nobody", function()
		local cut = table.clone(SPIKE); cut.damage = 255
		local pit = { what = "Pit", profile = cut, inside = Harm.box(CFrame.new(0, 4, 0), Vector3.new(8, 5, 8)) }
		for _, case in { "struck", "long ago", "set off", "nobody" } do
			local s = stage({ Vector3.zero, Vector3.new(0, 0, -20), Vector3.new(20, 0, 0) })
			local f, striker, other = s.men[1], s.men[2], s.men[3]
			local told
			s.arena.listener.died = function(who, _, by, what) told = { who, by, what } end
			if case == "struck" or case == "long ago" then
				f.wronged = { by = striker, at = s.arena.clock - (if case == "struck" then 2 else 4) }
			end
			local spec = table.clone(pit) :: any
			if case ~= "nobody" then spec.by = other end
			s.arena:harm(f, spec)
			s.run(DT)
			expect.truthy(told, case); expect.equal(told[1], f); expect.equal(told[3], "Pit")
			local want = if case == "struck" then striker elseif case == "nobody" then nil else other
			expect.equal(told[2], want, case)
			expect.equal(s.by[1], if want then want.id else 0, `{case}: the voxels as well`)
			s.done()
		end
	end)

	t.test("dangers: they push away from their middle and stagger, with nobody behind them", function()
		local s = stage({ Vector3.new(1.2, 0, 0) })
		local f = s.men[1]
		local shove = table.clone(SPIKE); shove.shove, shove.stagger, shove.maxCells = 20, 0.4, 5
		s.arena:strike(spikes(Vector3.zero, 0.5, { profile = shove }))
		local staggered = false
		s.run(0.6, function() staggered = staggered or (f.machine.action ~= nil and f.machine.action.kind == "Stagger") end)
		local at = f.character.now.frame.Position
		expect.truthy(at.X > 2.5 and math.abs(at.Z) < 1, `pushed to {at}`); expect.truthy(staggered)
		expect.truthy(s.lost[f] <= 5, "and no more voxels than its data says")
		s.done()
	end)

	t.test("dangers: a press flattens a man, tells whom it met, can be ended early, and leaves what lies about alone", function()
		local s = stage({ Vector3.zero, Vector3.new(12, 0, 0) })
		local met = {}
		local function press(x: number)
			return { what = "Press", profile = PRESS, time = 0.6, boxes = { { size = Vector3.new(5, 1, 5), offset = CFrame.new() } },
				at = function(at: number): CFrame return CFrame.new(x, 8 - 12 * at, 0) end,
				met = function(f, voxels) table.insert(met, { f, voxels }) end }
		end
		s.arena:strike(press(0))
		s.run(0.8)
		expect.equal(s.men[1].status.alive, false, "under it"); expect.equal(s.men[2].status.alive, true, "beside it")
		expect.truthy(#met >= 1); expect.equal(met[1][1], s.men[1]); expect.truthy(met[1][2] > 100, tostring(met[1][2]))
		local loose = 0
		for _, piece in s.arena.world.structures do loose += if piece.isFragment then piece.grid.count else 0 end
		s.arena:strike(press(0))
		s.run(0.8)
		local still = 0
		for _, piece in s.arena.world.structures do still += if piece.isFragment then piece.grid.count else 0 end
		expect.equal(still, loose, "what lies there already")
		local stop = s.arena:strike(press(12))
		s.run(0.1)
		stop()
		s.run(0.8)
		expect.equal(s.lost[s.men[2]], 0, "ended before it came down"); expect.equal(#s.arena.dangers, 0)
		s.done()
		return `{met[1][2]} voxels`
	end)

	t.test("dangers: what stays in a body for long takes it piece by piece, a stone is spent on each of them by itself", function()
		local s = stage({ Vector3.zero })
		local first
		local step = 0
		s.arena:strike({ what = "Saw", profile = PRESS, time = 2, boxes = { { size = Vector3.new(4, 0.4, 3), offset = CFrame.new() } },
			at = function(at: number): CFrame return CFrame.new(0, 7 - 3 * at, 0) end })
		s.run(1.5, function() step += 1; if not first and #s.reports > 0 then first = step end end)
		expect.truthy(first and first * DT < 1, `seen after {first} steps`); expect.truthy(#s.reports >= 2, `{#s.reports} pieces`)
		s.done()

		s = stage({ Vector3.new(-1.3, 0, 0), Vector3.new(1.3, 0, 0) })
		s.arena:strike({ what = "Stone", profile = STONE, time = 0.5, boxes = { { size = Vector3.new(5, 1.5, 2.5), offset = CFrame.new() } },
			at = function(at: number): CFrame return CFrame.new(0, 9 - 20 * at, 0) end })
		s.run(0.8)
		local a, b = s.lost[s.men[1]], s.lost[s.men[2]]
		expect.truthy(a > 30 and b > 30, `{a} and {b} voxels`); expect.equal(#s.reports, 2)
		s.done()
		return `{a} and {b} voxels by the stone`
	end)

	t.test("dangers: the same at every frame rate", function()
		local seen = {}
		for _, rate in { 30, 60, 144 } do
			local s = stage({ Vector3.zero })
			s.arena:strike(spikes(Vector3.zero, 0.5))
			for _ = 1, math.ceil(0.7 * rate) do s.arena:step(1 / rate) end
			table.insert(seen, s.lost[s.men[1]])
			s.done()
		end
		for _, n in seen do expect.truthy(math.abs(n - seen[1]) <= 0.15 * seen[1], table.concat(seen, ", ")) end
		return table.concat(seen, ", ")
	end)
end
