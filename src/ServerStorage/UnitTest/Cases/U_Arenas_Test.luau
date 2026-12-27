-- What may be played: where bodies can walk, every rule of Check with a configuration that breaks just that one, and what
-- Configure draws, two hundred times for every layout.
return function(t)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Check = require(Lab.Arenas.Check)
	local Configure = require(Lab.Arenas.Configure)
	local Draw = require(Lab.Arenas.Draw)
	local Footprint = require(Lab.Arenas.Footprint)
	local Grid = require(Lab.Arenas.Grid)
	local Rotation = require(Lab.Arenas.Rotation)
	local Colosseum = require(Lab.Arenas.Colosseum)
	local expect = t.expect
	local DEFINITIONS = { Colosseum, require(Lab.Arenas.Underground), require(Lab.Arenas.Nexus), require(Lab.Arenas.Wasteland) } -- every arena there is
	local SEEDS = 200
	local MAN, STALKER, GIANT = { radius = 1.1, heavy = false }, { radius = 2.6, heavy = false }, { radius = 3, heavy = true }
	local HALF = CFrame.Angles(0, math.pi, 0)
	local kinds = Lab.Hazards.Kinds
	-- Kinds that a layout names and nobody has written yet count as spikes here; one test says which they are.
	local function kind(name)
		local file = kinds:FindFirstChild(name)
		return if file then require(file) else { when = "Round" }
	end

	-- A hall 60 by 60 with a gate on either side; more: what is different.
	local function door(id, at)
		return {
			id = id, kind = "Gate", at = at, width = 15, height = 19, piece = "Gate", room = "Chamber", behind = Vector3.new(17, 20, 25),
			waiting = { { at = CFrame.new(0, 0, 14), large = true }, { at = CFrame.new(-4, 0, 12), large = false } },
		}
	end
	local function hall(more)
		local c = {
			arena = "Test", layout = "Hall", title = "Hall", seed = 1, danger = 0.5, light = "Afternoon",
			items = {}, obstacles = {}, ground = nil, traps = {}, trapSet = "Plain",
			entrances = { door("A", CFrame.new(0, 0, 30)), door("B", HALF * CFrame.new(0, 0, 30)) }, closed = {},
			starts = Draw.round({ CFrame.new(-6, 0, 6), CFrame.new(-10, 0, 1) }, 4), duel = { CFrame.new(0, 0, 8), HALF * CFrame.new(0, 0, 8) },
			within = Draw.hall(60, 60), edge = "Fence",
		}
		for key, value in more or {} do c[key] = value end
		return c
	end
	-- As ground that is too high to step on, because ground can have any size; less than 1.6 deep, nobody can stand on it.
	local function wall(x, z, wide, deep, high)
		return { at = CFrame.new(x, high or 12, z), size = Vector3.new(wide, high or 12, deep) }
	end
	local function floor(more)
		local list = { { at = CFrame.identity, size = Vector3.new(120, 4, 120) } }
		for _, slab in more or {} do table.insert(list, slab) end
		return list
	end
	local function spikes(id, x, z, more)
		local trap = { id = id, kind = "Spikes", at = CFrame.new(x, 0, z), size = Vector3.new(6, 2.6, 6), turn = 0 }
		for key, value in more or {} do trap[key] = value end
		return trap
	end
	local function rules(c, wish)
		local w = { danger = 1, entrances = 1, largest = 3 }
		for key, value in wish or {} do w[key] = value end
		local found, says = {}, {}
		for _, f in Check.faults(c, w, { kind = kind }) do
			found[f.rule] = (found[f.rule] or 0) + 1
			table.insert(says, `{f.rule}: {f.what}`)
		end
		return found, table.concat(says, "\n")
	end
	local function breaks(rule, c, wish)
		local found, says = rules(c, wish)
		expect.truthy(found[rule], `{rule} is not found; found: {says}`)
		for name in found do expect.equal(name, rule, says) end
		return says
	end
	local function passes(c, wish)
		local _, says = rules(c, wish)
		expect.equal(says, "")
	end

	-- Grid ------------------------------------------------------------------------------------------------------------
	t.test("grid: round a wall, over a ramp, not up a step; what is free, what is reached", function()
		local slope = math.atan2(5, 14)
		local g = Grid.new(hall({ ground = floor({
			wall(0, 0, 30, 2), -- across the middle
			{ at = CFrame.new(-20, 5, -20), size = Vector3.new(14, 5, 14) }, -- a platform with a ramp towards +X
			{ at = CFrame.new(-6, 2.5, -20) * CFrame.Angles(0, 0, -slope), size = Vector3.new(math.sqrt(14 * 14 + 25), 5, 10) },
		}) }))
		local from, to = Vector3.new(0, 0, 10), Vector3.new(0, 0, -8)
		expect.equal(g:straight(from, Vector3.new(20, 0, 10), MAN), true)
		expect.equal(g:straight(from, to, MAN), false)
		local at, turns, last = from, 0, nil
		for _ = 1, 200 do -- a body that goes where it is told
			local next, there = g:way(MAN, at, to)
			expect.equal(there, true)
			local goal = next or to
			if last and (goal - last).Magnitude > 0.5 then turns += 1 end
			last = goal
			local step = (goal - at) * Vector3.new(1, 0, 1)
			at += if step.Magnitude > 0.5 then step.Unit * 0.5 else step
			expect.truthy(math.abs(at.X) > 15 + 0.5 or math.abs(at.Z) > 1 + 0.5, `goes through the wall at {at}`)
			if (at - to).Magnitude < 0.6 then break end
		end
		expect.truthy((at - to).Magnitude < 0.6, `ends at {at}`)
		local studs = g:distance(MAN, from, to)
		expect.truthy(studs > 34 and studs < 46, `{studs} studs round the wall`)
		local up = g:distance(MAN, Vector3.new(-20, 0, -8), Vector3.new(-20, 5, -20))
		expect.truthy(up > 30, `{up} studs to a platform 12 away: by the ramp`)
		local reached, count = g:reach({ g:nearest(from, MAN, 4) }, MAN)
		expect.truthy(reached[g:under(Vector3.new(-20, 5, -20))], "nobody comes onto the platform")
		expect.equal(g:under(Vector3.new(-20, 5, -20)) ~= g:under(Vector3.new(-20, 0, 20)), true)
		return `{turns} turns, {studs} studs round the wall, {up} up the ramp, {count} cells`
	end)

	t.test("grid: wide bodies need wide gaps; what breaks holds those who go round, not those who go through", function()
		local function gap(wide) return Grid.new(hall({ ground = floor({ wall(-15 - wide / 2, 0, 30, 2), wall(15 + wide / 2, 0, 30, 2) }) })) end
		local from, to = Vector3.new(0, 0, 12), Vector3.new(0, 0, -12)
		expect.truthy(gap(4.5):distance(MAN, from, to)); expect.equal(gap(4.5):distance(GIANT, from, to), nil)
		expect.equal(gap(1):distance(MAN, from, to), nil); expect.truthy(gap(8):distance(GIANT, from, to))
		local shut = hall({ ground = floor({ wall(-19, 0, 28, 2), wall(19, 0, 28, 2) }), obstacles = { { piece = "Barricade", at = CFrame.identity, breaks = true } } })
		local g = Grid.new(shut)
		expect.equal(g:distance(MAN, from, to), nil); expect.equal(g:distance(STALKER, from, to), nil); expect.truthy(g:distance(GIANT, from, to))
		g:stand(1, false)
		expect.truthy(g:distance(MAN, from, to), "it is broken, and still in the way")
		local fresh = Grid.new(shut)
		g:stand(1, true)
		expect.equal(g:distance(MAN, from, to), nil)
		for n = 1, g.count do expect.near(g.room[n], fresh.room[n], 1e-6); expect.near(g.wide[n], fresh.wide[n], 1e-6) end
	end)

	t.test("grid: over and under a bridge; nobody walks along a brink; a way leads round what is active", function()
		local g = Grid.new(hall({ ground = floor({ { at = CFrame.new(0, 10, 0), size = Vector3.new(60, 2, 7.4) } }) }))
		local over, under = g:under(Vector3.new(1, 10, 1)), g:under(Vector3.new(1, 0, 1))
		expect.truthy(over and under and over ~= under); expect.near(g.y[over], 10, 1e-3); expect.near(g.y[under], 0, 1e-3)
		expect.equal(g:free(over, MAN), true); expect.equal(g:free(under, MAN), true); expect.equal(g:free(under, GIANT), false, "8 studs of headroom")
		expect.equal(g:distance(MAN, Vector3.new(1, 0, 1), Vector3.new(1, 10, 1)), nil)
		expect.equal(g:free(g:under(Vector3.new(1, 10, 3.5)), MAN), false, "on the edge")
		local plain = Grid.new(hall())
		local from, to = Vector3.new(0, 0, 14), Vector3.new(0, 0, -14)
		expect.equal(plain:way(MAN, from, to), nil)
		plain:mark("fire", { { at = CFrame.identity, size = Vector3.new(12, 3, 6) } })
		local round = plain:way(MAN, from, to)
		expect.truthy(round and math.abs(round.X) > 2, `goes by {round}`)
		plain:mark("fire", nil)
		expect.equal(plain:way(MAN, from, to), nil)
		for n = 1, plain.count do expect.equal(plain.cost[n], 0) end
	end)

	t.test("grid: knows what always stands of every danger, as the danger itself is built: a post that stops the legs is a wall on the map", function()
		local Site, Trap = require(Lab.Hazards.Site), require(Lab.Hazards.Trap)
		local ArenaPiece, Footprint = require(Lab.ArenaPiece), require(Lab.Arenas.Footprint)
		local real = {} -- of each kind one as it lies in a layout
		for _, d in DEFINITIONS do for _, layout in d.layouts do for _, set in layout.traps do for _, trap in set.of do real[trap.kind] = real[trap.kind] or trap end end end end
		local empty, folder, framed, count = Grid.new(hall()), Instance.new("Folder"), {}, 0
		folder.Parent = workspace
		for _, file in kinds:GetChildren() do
			local name, one = file.Name, real[file.Name]
			local spot = { id = "One", kind = name, at = CFrame.Angles(0, 0.4, 0), size = one and one.size or Vector3.new(9, 9, 9), of = one and one.of and "Own", set = one and one.set }
			local own = if spot.of then ArenaPiece.build(name, spot.at) else nil
			if own then own.Parent = folder end
			local site = Site.build(Trap.new(spot, require(file), CFrame.identity, 0), folder, own)
			local solid = {}
			for _, p in site.model:GetDescendants() do
				if p:IsA("BasePart") and p.CanCollide and p.CFrame.Position.Y + p.Size.Y / 2 > Grid.UP and p.CFrame.Position.Y - p.Size.Y / 2 < 7 then table.insert(solid, p) end
			end
			local grid = Grid.new(hall({ traps = { spot }, obstacles = if own then { { piece = name, at = spot.at, id = "Own" } } else {} }))
			local near = 0
			for n = 1, grid.count do
				local at = Vector3.new(grid.x[n], 0, grid.z[n])
				if at.Magnitude > 16 then continue end
				local room = empty.room[n]
				for _, p in solid do
					local q = p.CFrame:PointToObjectSpace(at)
					room = math.min(room, Vector3.new(math.max(0, math.abs(q.X) - p.Size.X / 2), 0, math.max(0, math.abs(q.Z) - p.Size.Z / 2)).Magnitude)
				end
				near += if room < empty.room[n] then 1 else 0
				expect.near(grid.room[n], room, 0.5, `{name}: room at {at}`)
			end
			expect.equal(near > 0, #solid > 0, name)
			if #solid > 0 then table.insert(framed, name) end
			count += 1
			folder:ClearAllChildren()
		end
		folder:Destroy()
		local all = table.concat(framed, " ")
		for _, name in { "Press", "Barrier", "Bulkhead", "Crusher" } do expect.truthy(string.find(all, name, 1, true), `{name} has a frame`) end
		return `{#framed} of {count} stand in the way: {table.concat(framed, ", ")}`
	end)

	t.test("grid: what is shut is no way as long as there is another, however long; else one goes up to it, and on when it opens", function()
		-- a wall across the hall with a gate in its middle and a gap at its far end
		local function split(gap) return Grid.new(hall({ ground = floor({ wall(-19, 0, 26, 2), wall(18 - gap / 2, 0, 24 - gap, 2) }) })) end
		local gate = { { at = CFrame.new(0, 0, 0), size = Vector3.new(12, 8, 1.6) } }
		local g = split(8)
		local from, to = Vector3.new(-4, 0, 14), Vector3.new(-4, 0, -14)
		for _, body in { MAN, STALKER, GIANT } do
			local open = g:distance(body, from, to)
			expect.truthy(open < 34, `{open}`)
			g:bar("gate", gate)
			local round = g:distance(body, from, to)
			expect.truthy(round > 55, `{round} studs round it`)
			local at = from -- a body that goes where it is told
			for _ = 1, 400 do
				local next, there = g:way(body, at, to); expect.equal(there, true)
				local step = ((next or to) - at) * Vector3.new(1, 0, 1)
				at += if step.Magnitude > 0.5 then step.Unit * 0.5 else step
				expect.truthy(math.abs(at.X) > 6 or math.abs(at.Z) > 0.8, `through the shut gate at {at}`)
				if (at - to).Magnitude < 0.6 then break end
			end
			expect.truthy((at - to).Magnitude < 0.6, `ends at {at}`)
			local before = g:way(body, Vector3.new(0, 0, 2.5), to) -- right before it
			expect.truthy(before and before.Z > 0, `whoever stands before it goes away from it: {before}`)
			g:bar("gate", nil)
			expect.near(g:distance(body, from, to), open, 1e-6, "as before")
		end
		-- two that shut the same place: it is open when both are
		g:bar("gate", gate); g:bar("other", gate); g:bar("gate", nil); expect.truthy(g:distance(MAN, from, to) > 55); g:bar("other", nil); expect.truthy(g:distance(MAN, from, to) < 34)
		-- no other way
		local s = split(0)
		s:bar("gate", gate)
		local next, there = s:way(MAN, Vector3.new(-16, 0, 14), to)
		expect.equal(there, true); expect.truthy(next and next.X > -16 and next.Z > 0, `up to the gate, by {next}`)
		expect.truthy(s:distance(MAN, Vector3.new(-16, 0, 14), to), "and through it when it opens")
	end)

	t.test("guide: turns a wish towards the way and keeps its length; whoever does not go there is left alone; asks seldom", function()
		local Guide = require(Lab.Arenas.Guide)
		local asked, corner = 0, Vector3.new(10, 0, 0) -- the way goes to the right, the goal is straight on
		local guide = Guide.new(function() asked += 1; return corner, true end)
		local function who(at) return { character = { now = { frame = CFrame.new(at) }, kit = { radius = 1.1, weight = 1 } } } end
		local man, goal = who(Vector3.zero), Vector3.new(0, 0, -20)
		local out = guide:turn(man, Vector3.new(0, 0, -0.6), goal, 0)
		expect.near(out.X, 0.6, 1e-5); expect.near(out.Z, 0, 1e-5)
		expect.equal(select(2, guide:turn(man, Vector3.new(0, 0, -0.6), goal, 0)), corner, "and says how far that way goes")
		expect.equal(select(2, guide:turn(man, Vector3.new(0, 0, 1), goal, 0)), nil, "whoever goes back has no next place")
		out = guide:turn(man, Vector3.new(-0.5, 0, -0.5), goal, 0) -- a step to the left on the way stays one
		expect.near(out.Magnitude, math.sqrt(0.5), 1e-5); expect.near(out.X, 0.5, 1e-5); expect.near(out.Z, -0.5, 1e-5)
		for _, wish in { Vector3.new(0, 0, 1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, -0.2), Vector3.zero } do expect.equal(guide:turn(man, wish, goal, 0), wish) end
		asked = 0
		for i = 1, 60 do guide:turn(man, Vector3.new(0, 0, -1), goal, i / 20) end
		expect.truthy(asked >= 8 and asked <= 11, `asked {asked} times in 3 seconds`)
		corner = nil
		out = guide:turn(who(Vector3.zero), Vector3.new(0, 0, -1), goal, 0)
		expect.near(out.Z, -1, 1e-6, "straight on is free")
	end)

	t.test("route: a giant sees what fits between its middle and its elbows; nobody looks beyond where they turn anyway", function()
		local Route = require(Lab.Route)
		local rays, x0, x1, z = 0, 0, 0, 0
		local function free(from, to) -- one wall along X, seen from +Z
			rays += 1
			if (from.Z - z) * (to.Z - z) > 0 then return true end
			local x = from.X + (to.X - from.X) * (from.Z - z) / (from.Z - to.Z)
			return x < x0 or x > x1
		end
		local ahead = Vector3.new(0, 0, -1)
		for _, radius in { 1.1, 1.4, 2.4, 3 } do
			for at = -0.9 * radius, 0.9 * radius, 0.1 do
				x0, x1, z = at - 0.6, at + 0.6, -5 -- a post, 1.2 wide
				local out = Route.new({ free = free, radius = radius }):turn(Vector3.zero, ahead, 20, 0.05)
				expect.truthy(math.abs(out.X) > 0.05, `radius {radius}: the post at {at} is walked into`)
			end
		end
		rays = 0; x0, x1 = 50, 50
		Route.new({ free = free, radius = 1.1 }):turn(Vector3.zero, ahead, 20, 0.05); expect.equal(rays, 3, "a man feels with three rays")
		x0, x1, z = -9, 9, -6
		expect.truthy(math.abs(Route.new({ free = free, radius = 2.4 }):turn(Vector3.zero, ahead, 20, 0.05).X) > 0.05, "a wall ahead")
		expect.equal(Route.new({ free = free, radius = 2.4 }):turn(Vector3.zero, ahead, 4, 0.05), ahead, "the way turns before it")
	end)

	-- Check -----------------------------------------------------------------------------------------------------------
	t.test("check: a plain hall is right, also with a trap, for two, and for giants", function()
		passes(hall()); passes(hall(), { duel = true }); passes(hall({ traps = { spikes("One", 18, 0) } }))
		passes(hall({ traps = { spikes("One", 18, 0), spikes("Two", -18, 0) } }), { duel = true })
	end)

	t.test("check: names", function()
		breaks("Names", hall({ items = { { piece = "Nothing", at = CFrame.identity } } }))
		breaks("Names", hall({ traps = { spikes("One", 18, 0), spikes("One", -18, 0) } }))
		breaks("Names", hall({ traps = { spikes("One", 18, 0, { of = "Nobody" }) } }))
		breaks("Names", hall({ ground = { { at = CFrame.identity, size = Vector3.new(120, 4, 120), look = "Nothing" } } }))
		local entrances = hall().entrances
		breaks("Names", hall({ entrances = { entrances[1], entrances[1] } }))
		local found = Check.faults(hall({ traps = { spikes("One", 18, 0, { kind = "Nothing" }) } }), { danger = 1, entrances = 1, largest = 1.1 })
		expect.equal(found[1] and found[1].rule, "Names", "a kind nobody has written")
	end)

	t.test("check: traps on each other, on an obstacle, before an entrance, under a start", function()
		breaks("Overlap", hall({ traps = { spikes("One", 18, 0), spikes("Two", 22, 2, { turn = 0.5 }) } }))
		breaks("Overlap", hall({ obstacles = { { piece = "Pillar", at = CFrame.new(20, 0, 3) } }, traps = { spikes("One", 18, 0) } }))
		breaks("Overlap", hall({ traps = { spikes("One", 0, 25) } }))
		breaks("Overlap", hall({ traps = { spikes("One", 6, 6) } }))
		breaks("Overlap", hall({ traps = { spikes("One", 0, 11), spikes("Two", 0, -11) } }), { duel = true })
		-- in front of a gate that stays shut there may be something, and what belongs to it may be on it
		local e = hall().entrances
		passes(hall({ entrances = { e[1] }, closed = { e[2] }, traps = { spikes("One", 0, -26) } }))
	end)

	t.test("check: a pillar that can fall only one way, or only to and fro", function()
		local function column(more)
			local c = hall({
				obstacles = { { piece = "FallingPillar", at = CFrame.new(20, 0, 0), id = "Column" } },
				traps = { { id = "Fall", kind = "FallingPillar", at = CFrame.new(20, 0, 0), size = Vector3.new(5.4, 12, 5.4), of = "Column" } },
				within = Draw.hall(80, 80), starts = Draw.round({ CFrame.new(-3, 0, 5), CFrame.new(3, 0, 5) }, 2),
				entrances = { door("A", CFrame.new(0, 0, 40)), door("B", HALF * CFrame.new(0, 0, 40)) },
			})
			table.insert(c.starts, CFrame.new(-10, 0, 0)); table.insert(c.starts, CFrame.new(-14, 0, 0))
			table.insert(c.starts, CFrame.new(-10, 0, 5)); table.insert(c.starts, CFrame.new(-10, 0, -5))
			for _, o in more do table.insert(c.obstacles, o) end
			return c
		end
		passes(column({}))
		local north, south = { piece = "Pillar", at = CFrame.new(20, 0, -12) }, { piece = "Pillar", at = CFrame.new(20, 0, 12) }
		passes(column({ north }))
		breaks("Heading", column({ north, south })) -- to and fro
	end)

	t.test("check: neighbours that strike at the same time", function()
		breaks("Turn", hall({ traps = { spikes("One", 18, 0), spikes("Two", 18, 9, { turn = 0.95 }) } }))
		passes(hall({ traps = { spikes("One", 18, 0), spikes("Two", 18, 9, { turn = 0.5 }) } }))
	end)

	t.test("check: entrances without room, and none for the largest", function()
		local e = hall().entrances
		local small = table.clone(e[2]); small.width, small.height = 6, 9
		small.waiting = { { at = CFrame.new(0, 0, 8), large = false } }
		breaks("Entrance", hall({ entrances = { small } })); passes(hall({ entrances = { small } }), { largest = 1.1 })
		local full = table.clone(e[1]); full.waiting = { { at = CFrame.new(8, 0, 14), large = true } }
		breaks("Entrance", hall({ entrances = { full } }), { largest = 1.1 })
		breaks("Entrance", hall({ entrances = { e[1] }, ground = floor({ wall(0, 29, 20, 1.4), wall(0, 27, 20, 1.4), wall(0, 25, 20, 1.4), wall(0, 23, 20, 1.4) }) }))
	end)

	t.test("check: ground nobody gets to, or nobody gets away from", function()
		breaks("Reach", hall({ ground = floor({ { at = CFrame.new(20, 5, 0), size = Vector3.new(12, 5, 12) } }) }), { largest = 1.1 })
		-- a floor with a hole 2 deep: down one goes by oneself, up nobody does
		local c = hall({ ground = {
			{ at = CFrame.new(-23, 0, 0), size = Vector3.new(74, 4, 120) }, { at = CFrame.new(43, 0, 0), size = Vector3.new(34, 4, 120) },
			{ at = CFrame.new(20, 0, 33), size = Vector3.new(12, 4, 54) }, { at = CFrame.new(20, 0, -33), size = Vector3.new(12, 4, 54) },
			{ at = CFrame.new(20, -2, 0), size = Vector3.new(12, 2, 12) },
		} })
		local says = breaks("Reach", c, { largest = 1.1 })
		expect.truthy(says:find("gets away"), says)
	end)

	t.test("check: a passage too narrow for the largest, unless there is another way; a refuge where it never gets at anybody", function()
		local function split(wide, more)
			local list = { wall(-15 - wide / 2, 12, 30, 2), wall(15 + wide / 2, 12, 30, 2) }
			for _, slab in more or {} do table.insert(list, slab) end
			local e = hall().entrances
			return hall({ ground = floor(list), entrances = { e[1] }, closed = { e[2] }, starts = Draw.round({ CFrame.new(0, 0, 9), CFrame.new(0, 0, 5) }, 4), duel = nil })
		end
		passes(split(12))
		local c = split(4.5)
		c.starts = { CFrame.new(-12, 0, 0), CFrame.new(-8, 0, 0), CFrame.new(-4, 0, 0), CFrame.new(0, 0, 0), CFrame.new(4, 0, 0), CFrame.new(8, 0, 0), CFrame.new(12, 0, 0), CFrame.new(16, 0, 0) }
		local found, says = rules(c)
		expect.truthy(found.Narrow, says); expect.truthy(found.Refuge, says) -- one follows from the other
		passes(c, { largest = 1.1 })
		-- the same wall open at its end
		local open = hall({ ground = floor({ wall(-17.25, 12, 30, 2), wall(9.25, 12, 14, 2) }) })
		open.starts = c.starts; open.duel = nil
		passes(open)
		-- a dead end five wide and eleven deep: men get in, a giant neither gets in nor reaches to its end
		breaks("Refuge", hall({ ground = floor({ wall(24.5, 3.25, 11, 1.5), wall(24.5, -3.25, 11, 1.5) }) }))
	end)

	t.test("check: more danger than wished; too little safe ground; nowhere to go", function()
		breaks("Danger", hall(), { danger = 0.4 }); passes(hall(), { danger = 0.5 })
		local strips = {} -- narrow enough that everybody gets out of them
		for i, x in { -24, -14, 14, 24 } do
			strips[i] = { id = `Strip{i}`, kind = "Spikes", at = CFrame.new(x, 0, 0), size = Vector3.new(6, 3, 48), turn = i % 2 * 0.5 }
		end
		local starts = Draw.round({ CFrame.new(-3, 0, 5), CFrame.new(-6, 0, 1) }, 4)
		breaks("Safe", hall({ traps = strips, starts = starts })); passes(hall({ traps = { strips[1], strips[2], strips[3] }, starts = starts }))
		breaks("Escape", hall({ traps = { { id = "Wide", kind = "Spikes", at = CFrame.new(20, 0, 0), size = Vector3.new(16, 3, 16) } } }))
	end)

	t.test("check: starts that are too few, in the air, in something, too near to each other or to an entrance", function()
		local good = hall().starts
		local function with(at) local list = table.clone(good); list[8] = at; return hall({ starts = list }) end
		local few = table.clone(good); few[8] = nil
		breaks("Start", hall({ starts = few }))
		breaks("Start", with(CFrame.new(20, 6, 20))); breaks("Start", with(good[1] * CFrame.new(1, 0, 0))); breaks("Start", with(CFrame.new(0, 0, 22)))
		local c = with(CFrame.new(20, 0, 0)); c.obstacles = { { piece = "Pillar", at = CFrame.new(20, 0, 0) } }
		breaks("Start", c)
	end)

	t.test("check: places of a duel that are not the same, and an arena that is not", function()
		local two = { duel = true }
		breaks("Duel", hall({ duel = { CFrame.new(0, 0, 8), HALF * CFrame.new(3, 0, 8) } }), two)
		breaks("Duel", hall({ duel = { CFrame.new(0, 0, 4), HALF * CFrame.new(0, 0, 4) } }), two)
		breaks("Duel", hall({ duel = { CFrame.new(0, 0, 8) } }), two)
		breaks("Duel", hall({ obstacles = { { piece = "Pillar", at = CFrame.new(20, 0, 0) } } }), two)
		breaks("Duel", hall({ traps = { spikes("One", 18, 0) } }), two)
	end)

	-- Configure and Rotation --------------------------------------------------------------------------------------------
	t.test("layouts: every kind of danger they name exists", function()
		local missing = {}
		for _, d in DEFINITIONS do
			for _, layout in d.layouts do
				for _, set in layout.traps do
					for _, trap in set.of do
						if not kinds:FindFirstChild(trap.kind) then missing[trap.kind] = layout.name end
					end
				end
			end
		end
		local list = {}
		for name, layout in missing do table.insert(list, `{name} ({layout})`) end
		table.sort(list)
		expect.equal(table.concat(list, ", "), "")
	end)

	t.test("layouts: as they were drawn they are right, with every group of entrances that lets the largest in", function()
		local n = 0
		for _, d in DEFINITIONS do
			for _, layout in d.layouts do
				local c = Configure.of(d, layout.name)
				local grid = Grid.new(c)
				local large = false
				for _, group in layout.entrances do
					local own = table.clone(c); own.entrances, own.closed = {}, {}
					local wide = false
					for _, e in d.entrances do
						local open = table.find(group, e.id) ~= nil
						table.insert(if open then own.entrances else own.closed, e)
						wide = wide or (open and e.width >= 7)
					end
					expect.equal(#own.entrances, #group, `{layout.name} names an entrance that is not there`)
					large = large or wide
					for _, f in Check.faults(own, { danger = 1, entrances = 1, largest = if wide then 3 else 1.1 }, { like = grid, kind = kind }) do
						error(`{layout.name}, {table.concat(group, " ")}: {f.rule}: {f.what}`)
					end
					n += 1
				end
				expect.truthy(large, `no way in for a giant in {layout.name}`)
			end
		end
		return `{n} groups`
	end)

	for _, d in DEFINITIONS do
		for _, layout in d.layouts do
			t.test(`layouts: {d.name}, {layout.name}, {SEEDS} seeds: always right, hardly ever the plain one`, function()
				local plain, drawn, sets, traps, history, thrown = 0, 0, {}, {}, {}, {}
				for seed = 1, SEEDS do
					local wish = { danger = 0.25 + seed % 4 * 0.25, entrances = 1 + seed % 3, largest = if seed % 2 == 0 then 3 else 1.1, duel = layout.duel ~= nil and seed % 5 == 0 or nil, layout = layout.name }
					local c, report = Configure.pick(d, seed, history, wish, { kind = kind })
					history = Rotation.note(history, c)
					plain += if report.plain then 1 else 0
					drawn += report.attempts
					sets[c.trapSet] = true
					local ids = {}
					for _, trap in c.traps do table.insert(ids, trap.id) end
					table.sort(ids); traps[table.concat(ids, " ")] = true
					for _, f in report.faults do thrown[f.rule] = (thrown[f.rule] or 0) + 1 end
					if not report.plain then expect.truthy(c.danger <= wish.danger + 1e-6) end
					-- and on a ground of its own, not on the one that Configure keeps
					for _, f in if seed % 10 == 0 then Check.faults(c, wish, { kind = kind }) else {} do error(`{layout.name}, seed {seed}: {f.rule}: {f.what}`) end
				end
				local count, kindsOf, rules = 0, 0, ""
				for _ in traps do count += 1 end
				for _ in sets do kindsOf += 1 end
				for rule, n in thrown do rules ..= ` {rule} {n}` end
				expect.truthy(plain <= SEEDS / 100, `the plain set {plain} times:{rules}`)
				return string.format("plain %d, drawn %.2f times, %d sets, %d choices of traps%s", plain, drawn / SEEDS, kindsOf, count, if rules ~= "" then "; thrown away for" .. rules else "")
			end)
		end
	end

	t.test("configure: the same seed gives the same; the last layout does not come again; what was used lately comes last", function()
		local wish = { danger = 0.8, entrances = 2, largest = 3 }
		local history, seen, before = {}, {}, nil
		for seed = 1, 40 do
			local a, b = Configure.pick(Colosseum, seed, history, wish, { kind = kind }), Configure.pick(Colosseum, seed, history, wish, { kind = kind })
			expect.equal(a.layout, b.layout); expect.equal(a.trapSet, b.trapSet); expect.equal(#a.traps, #b.traps); expect.equal(#a.entrances, #b.entrances)
			for i, trap in a.traps do expect.equal(b.traps[i].id, trap.id) end
			for i, e in a.entrances do expect.equal(b.entrances[i].id, e.id) end
			expect.truthy(a.layout ~= before, `{a.layout} twice`)
			before = a.layout; seen[a.layout] = (seen[a.layout] or 0) + 1
			history = Rotation.note(history, a)
			expect.truthy(#history <= 40)
			expect.truthy(#a.entrances >= 2 and #a.entrances + #a.closed == #Colosseum.entrances)
		end
		local least = math.huge
		for _, layout in Colosseum.layouts do least = math.min(least, seen[layout.name] or 0) end
		expect.truthy(least >= 6, `a layout came only {least} times in 40`)
		return `the rarest layout {least} times in 40`
	end)

	t.test("plots: two to four sets each, that name nothing a trap could need, and all of them come", function()
		local plots, layouts = 0, 0
		for _, d in DEFINITIONS do
			for _, layout in d.layouts do
				local names, all, seen, history, wayOf = {}, {}, {}, {}, {}
				for _, plot in layout.plots or {} do
					plots += 1; wayOf[plot.name] = plot.sides
					expect.truthy(#plot.of >= 2 and #plot.of <= 4 and not names[plot.name], `{layout.name}: {plot.name}`); names[plot.name] = true
					for _, props in plot.of do
						expect.truthy(not all[`{plot.name}={props.name}`], props.name); all[`{plot.name}={props.name}`] = props
						local breaks = false
						for _, item in props.of do breaks = breaks or item.breaks == true end
						expect.truthy(not props.closes or breaks, `{props.name}: what closes a way can be broken`)
						for _, item in props.of do expect.equal(item.id, nil, "a trap is only at home on what is always there") end
						expect.truthy(not props.mirror or #props.of > 0, `{props.name}: nothing looks the same in a mirror`)
					end
				end
				if not layout.plots then continue end
				layouts += 1
				local duel = layout.duel ~= nil
				for seed = 1, 40 do
					local wish = { danger = seed % 4 / 4, entrances = 1, largest = if seed % 2 == 0 then 3 else 1.1, layout = layout.name, duel = duel and seed % 4 == 0 or nil }
					local c, report = Configure.pick(d, seed, history, wish, { kind = kind })
					expect.equal(report.plain, false)
					for i, o in layout.obstacles do expect.equal(c.obstacles[i], o, "what is always there") end
					-- no room comes out bare, and nobody is shut in
					local closed, free, times = nil, {}, {}
					for _, name in c.props do
						local plot, side, set = name:match("^(%a+)(%d+)=(%a+)")
						times[`{plot}={set}`] = (times[`{plot}={set}`] or 0) + 1
						if all[`{plot}={set}`].closes then
							if not wayOf[plot] then side = plot end -- the sides are not alike: in one place only
							expect.truthy(not closed or closed == side, table.concat(c.props, " ")); closed = side
						end
						if #all[`{plot}={set}`].of == 0 and not all[`{plot}={set}`].ground then
							-- it counts if something else could have stood there without a trap striking it
							local could = false
							for _, one in layout.plots do
								for _, props in if one.name == plot then one.of else {} do
									local there, struck = {}, #props.of == 0 or props.closes
									for i, item in props.of do there[i] = { piece = item.piece, at = CFrame.Angles(0, (tonumber(side) - 1) * 2 * math.pi / (one.sides or 1), 0) * one.at * item.at } end
									for _, trap in c.traps do struck = struck or Check.covers(there, trap) end
									could = could or not struck
								end
							end
							free[plot] = (free[plot] or 0) + if could then 1 else 0
						end
					end
					local bare, places = 0, 0
					for _, plot in layout.plots do
						bare += free[plot.name] or 0; places += if plot.of[1].ground then 0 else plot.sides or 1
						expect.truthy((free[plot.name] or 0) <= math.max((plot.sides or 1) / 2, 1), table.concat(c.props, " "))
						expect.truthy((times[`{plot.name}={plot.of[1].name}`] or 0) >= (plot.keeps or 0), table.concat(c.props, " "))
						for _, props in plot.of do expect.truthy((times[`{plot.name}={props.name}`] or 0) <= (props.most or 99), table.concat(c.props, " ")) end
					end
					expect.truthy(bare <= places / 2, table.concat(c.props, " "))
					local before = history[#history]
					expect.truthy(not before or Configure.differs(layout, c.props, before.props), `{layout.name}: nothing large differs: {table.concat(c.props, " ")}`)
					for i, name in c.props do
						seen[(name:gsub("%d+=", "="):gsub("%*", ""))] = true
						local last = history[#history]
						if wish.duel then
							local plot, side = name:match("^(%a+)(%d+)")
							local across = (tonumber(side) - 1 + (wayOf[plot] or 0) / 2) % (wayOf[plot] or 1) + 1
							expect.truthy(table.find(c.props, `{plot}{across}{name:match("=.*")}`), `{name} is not opposite itself`)
						end
						local plain = all[(name:gsub("%d+=", "="):gsub("%*", ""))]
						if last and not wish.duel and not plain.ground then all.places = (all.places or 0) + 1; all.changed = (all.changed or 0) + if name ~= last.props[i] then 1 else 0 end
					end
					history = Rotation.note(history, c)
				end
				for _, plot in layout.plots do for _, props in plot.of do expect.truthy(seen[`{plot.name}={props.name}`], `{layout.name}: {plot.name} is never {props.name}`) end end
				expect.truthy(all.changed / all.places > 0.8, `{layout.name}: only {all.changed} of {all.places} places are not as they were`)
			end
		end
		expect.truthy(layouts > 0)
		return `{plots} plots in {layouts} layouts`
	end)

	t.test("plots: of the holes of the Grid none, one or two are shut, others every time, for two those that lie opposite; a lid is ground without an edge", function()
		local d, layout = nil, nil
		for _, one in DEFINITIONS do for _, l in one.layouts do if l.name == "TheGrid" then d, layout = one, l end end end
		local times, history, bones = { [0] = 0, 0, 0 }, {}, #layout.ground
		for seed = 1, 40 do
			local duel = seed % 5 == 0 or nil
			local c = Configure.pick(d, seed, history, { danger = seed % 4 / 4, entrances = 1, largest = 3, layout = "TheGrid", duel = duel }, { kind = kind })
			local shut, pattern = {}, ""
			for _, name in c.props do
				local side, set = name:match("^Hole(%d)=(%a+)")
				if side then shut[tonumber(side)] = set == "Shut"; pattern ..= name end
			end
			local n = 0
			for side = 1, 4 do n += if shut[side] then 1 else 0 end
			times[n] += 1
			expect.truthy(n <= 2, pattern); expect.truthy(pattern ~= history.last, "other ones than the time before"); history.last = pattern
			expect.truthy(not duel or (shut[1] == shut[3] and shut[2] == shut[4]), pattern)
			expect.equal(#c.ground, bones + 2 * n); expect.equal(#c.items, #d.items + #layout.items + n)
			if seed <= 8 then
				local grid = Grid.new(c)
				for side = 1, 4 do
					local at = CFrame.Angles(0, (side - 1) * math.pi / 2, 0) * CFrame.new(11.5, 0, 11.5)
					local edges, here = 0, grid:inside(at * CFrame.new(0, -2, 0), Vector3.new(5, 6, 13))
					for _, node in here do edges += if grid.edge[node] then 1 else 0 end
					if shut[side] then expect.truthy(#here >= 9 and edges == 0, `{pattern}: {#here} cells on the lid {side}, {edges} at an edge`) else expect.equal(#here, 0) end
				end
			end
			local last = history.last
			history = Rotation.note(history, c); history.last = last
		end
		expect.truthy(times[0] >= 3 and times[1] >= 8 and times[2] >= 8, `{times[0]} {times[1]} {times[2]}`)
		return `none {times[0]}, one {times[1]}, two {times[2]} times`
	end)

	t.test("plots: whatever is drawn, no two things stand in each other", function()
		local Footprint = require(Lab.Arenas.Footprint)
		local pairs_, wrong = 0, {}
		-- how far two boxes that stand upright lie into each other
		local function into(a, b)
			local least = math.min((a.at.Y + a.size.Y / 2) - (b.at.Y - b.size.Y / 2), (b.at.Y + b.size.Y / 2) - (a.at.Y - a.size.Y / 2))
			local away = b.at.Position - a.at.Position
			for _, axis in { a.at.RightVector, a.at.LookVector, b.at.RightVector, b.at.LookVector } do
				local function half(c) return math.abs(c.at.RightVector:Dot(axis)) * c.size.X / 2 + math.abs(c.at.LookVector:Dot(axis)) * c.size.Z / 2 end
				least = math.min(least, half(a) + half(b) - math.abs(away:Dot(axis)))
			end
			return least
		end
		for _, d in DEFINITIONS do
			for _, layout in d.layouts do
				local groups = {} -- what may stand there: plot and side, name, its boxes
				local function add(place, name, list, turn)
					local boxes = {}
					for _, item in list do for _, b in Footprint.of(item.piece) do table.insert(boxes, { at = turn * item.at * b.at, size = b.size }) end end
					table.insert(groups, { place = place, name = name, boxes = boxes })
				end
				for _, plot in layout.plots or {} do
					for side = 1, plot.sides or 1 do
						local turn = CFrame.Angles(0, (side - 1) * 2 * math.pi / (plot.sides or 1), 0) * plot.at
						for _, props in plot.of do
							add(plot.name .. side, props.name, props.of, turn)
							if props.mirror then
								local other = {}
								for i, item in props.of do local _, yaw = item.at:ToOrientation(); other[i] = { piece = item.piece, at = CFrame.new(-item.at.X, item.at.Y, item.at.Z) * CFrame.Angles(0, -yaw, 0) } end
								add(plot.name .. side, props.name .. "*", other, turn)
							end
						end
					end
				end
				if #groups > 0 then for _, item in layout.obstacles do add(item, item.piece, { item }, CFrame.identity) end end
				for i, a in groups do
					for k = i + 1, #groups do
						local b = groups[k]
						if a.place == b.place or (type(a.place) ~= "string" and type(b.place) ~= "string") then continue end
						pairs_ += 1
						for _, p in a.boxes do for _, q in b.boxes do
							local deep = into(p, q)
							if deep >= 0.5 then table.insert(wrong, string.format("%s: %s=%s lies %.1f studs in %s%s", layout.name, a.place, a.name, deep, if type(b.place) == "string" then b.place .. "=" else "", b.name)) end
						end end
					end
				end
			end
		end
		expect.equal(table.concat(wrong, "\n"), "")
		return `{pairs_} pairs`
	end)

	t.test("plots: where one can fall, nothing that comes and goes stands within 5 studs of an edge", function()
		local Footprint = require(Lab.Arenas.Footprint)
		local n, nearest = 0, math.huge
		for _, d in DEFINITIONS do
			for _, layout in if d.edge == "Drop" then d.layouts else {} do
				local ground = layout.ground or d.ground
				local function stands(p)
					for _, slab in ground do
						local q = slab.at:PointToObjectSpace(p)
						if math.abs(q.X) <= slab.size.X / 2 and math.abs(q.Z) <= slab.size.Z / 2 then return true end
					end
					return false
				end
				for _, plot in layout.plots or {} do
					for _, props in plot.of do
						for _, item in props.of do
							for _, box in Footprint.of(item.piece) do
								local at = plot.at * item.at * box.at
								for i = 0, 31 do -- how far out from each corner and side of it there is ground, in every direction
									local way = Vector3.new(math.sin(i * math.pi / 16), 0, math.cos(i * math.pi / 16))
									for _, corner in { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 }, { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } } do
										local from = (at * CFrame.new(corner[1] * box.size.X / 2, 0, corner[2] * box.size.Z / 2)).Position
										for far = 0.5, 8, 0.5 do
											if not stands(from * Vector3.new(1, 0, 1) + way * far) then nearest = math.min(nearest, far); expect.truthy(far > 5, `{layout.name}: {plot.name}={props.name} stands {far} studs from an edge`); break end
										end
									end
								end
								n += 1
							end
						end
					end
				end
			end
		end
		return `{n} boxes, the nearest {nearest} studs`
	end)

	t.test("plots: as in a mirror, and on the other side turned round the middle; where a trap strikes nothing is put", function()
		local d, layout = table.clone(Colosseum), table.clone(Colosseum.layouts[1])
		local bed = spikes("Bed", 0, 0, { at = CFrame.new(20, 0, 10) })
		layout.obstacles, layout.items, layout.traps = {}, {}, { { name = "Plain", of = { bed }, least = 1, most = 1, danger = 0.1 } }
		layout.plots = { { name = "Spot", at = CFrame.new(20, 0, 10), sides = 2, of = {
			{ name = "Wall", of = { { piece = "BarrierBlock", at = CFrame.new(3, 0, 1) * CFrame.Angles(0, math.rad(30), 0) } }, mirror = true },
			{ name = "Free", of = {} },
		} } }
		d.layouts = { layout }
		local plain, seen = Configure.of(d), {}
		expect.equal(#plain.obstacles, 2); expect.equal(table.concat(plain.props, " "), "Spot1=Wall Spot2=Wall")
		expect.truthy((plain.obstacles[1].at.Position - Vector3.new(23, 0, 11)).Magnitude < 1e-3 and (plain.obstacles[2].at.Position + Vector3.new(23, 0, 11)).Magnitude < 1e-3)
		for seed = 1, 30 do
			local c = Configure.pick(d, seed, {}, { danger = 1, entrances = 1, largest = 1.1 }, { kind = kind })
			seen[c.props[1]] = true; seen[c.props[2]] = true
			if c.props[2] == "Spot2=Wall*" then
				local at = c.obstacles[#c.obstacles].at
				expect.truthy((at.Position - Vector3.new(-17, 0, -11)).Magnitude < 1e-3, `{at.Position}`)
				local _, yaw = (HALF * at):ToOrientation()
				expect.truthy(math.abs(math.deg(yaw) + 30) < 0.01, `{math.deg(yaw)}`)
			end
		end
		expect.truthy(seen["Spot1=Free"] and not seen["Spot1=Wall"] and not seen["Spot1=Wall*"], "the bed lies there")
		expect.truthy(not seen["Spot2=Free"] and seen["Spot2=Wall"] and seen["Spot2=Wall*"], "one side is free already")
	end)

	t.test("configure: nothing can be drawn: the layout as it was made by hand", function()
		local d = table.clone(Colosseum)
		local layout = table.clone(Colosseum.layouts[2])
		layout.name = "Broken"
		local far = spikes("Mid", 0, 0, { size = Vector3.new(40, 3, 40) })
		layout.traps = { layout.traps[1], { name = "Bad", of = { far }, least = 1, most = 1, danger = 0.9 } }
		d.layouts = { layout }
		local plain = 0
		for seed = 1, 6 do
			local c, report = Configure.pick(d, seed, {}, { danger = 1, entrances = 1, largest = 3 }, { kind = kind })
			expect.equal(c.trapSet, "Plain")
			if report.plain then plain += 1; expect.equal(report.attempts, 20) end
			expect.truthy(#report.faults > 0 or report.attempts == 1)
		end
		-- not even that one: no traps
		layout.traps = { { name = "Plain", of = { far }, least = 1, most = 1, danger = 0.1 } }
		local c, report = Configure.pick(d, 1, {}, { danger = 1, entrances = 1, largest = 3 }, { kind = kind })
		expect.equal(report.plain, true); expect.equal(#c.traps, 0)
	end)

	t.test("configure: no danger wished: no traps, and what closes their pits is ground", function()
		for _, d in DEFINITIONS do
			for _, layout in d.layouts do
				local wish = { danger = 0, entrances = 2, largest = 1.1, layout = layout.name, duel = layout.duel ~= nil or nil }
				local c, report = Configure.pick(d, 3, {}, wish, { kind = kind })
				expect.equal(#c.traps, if layout.traps[1].danger == 0 then #layout.traps[1].of else 0, layout.name); expect.equal(report.plain, false); expect.equal(c.danger, 0)
				local plugs, seen = 0, {}
				for _, set in layout.traps do for _, trap in set.of do if trap.plug and not seen[trap.id] then seen[trap.id] = true; plugs += 1 end end end
				expect.equal(#(c.ground or {}), #(layout.ground or d.ground or {}) + plugs)
				for _, f in Check.faults(c, wish, { kind = kind }) do error(`{layout.name}: {f.rule}: {f.what}`) end
			end
		end
	end)

	t.test("configure: a set without traps is only for those who wish for less than any trap", function()
		local seen = {}
		for _, case in { { 0.1, false }, { 0.2, true }, { 0.4, true }, { 1, true } } do
			for seed = 1, 40 do
				local c, report = Configure.pick(Colosseum, seed, {}, { danger = case[1], entrances = 1, largest = 1.1, layout = "OldRing" }, { kind = kind })
				expect.equal(#c.traps > 0, case[2], `danger {case[1]}, seed {seed}: {c.trapSet}`); expect.equal(report.plain, false)
				seen[c.trapSet] = true
			end
		end
		expect.truthy(seen["Plain"] and seen["Teeth in the Ways"] and seen["Old Iron"])
	end)

	t.test("configure: what it does in one go is short", function()
		if not t.here then return "see Studio" end
		local last, longest, all = os.clock(), 0, 0
		local start = last
		local function breathe() local now = os.clock(); longest = math.max(longest, now - last); last = now; all += 1 end
		for _, layout in Colosseum.layouts do Configure.pick(table.clone(Colosseum), 5, {}, { danger = 1, entrances = 1, largest = 3, layout = layout.name }, { kind = kind, breathe = breathe }) end
		breathe()
		return string.format("%d pieces, the longest %.0f of %.0f ms", all, longest * 1000, (last - start) * 1000)
	end)

	t.test("rotation: never the same arena twice, all of them in turn, the same seed the same", function()
		local list = {}
		for i, name in { "A", "B", "C", "D" } do list[i] = { name = name } end
		local history, count = {}, {}
		for seed = 1, 200 do
			local d = Rotation.next(list, seed, history)
			expect.equal(Rotation.next(list, seed, history).name, d.name)
			local last = history[#history]
			expect.truthy(not last or last.arena ~= d.name, "twice")
			count[d.name] = (count[d.name] or 0) + 1
			history = Rotation.note(history, { arena = d.name, layout = "", trapSet = "", entrances = {}, props = {} })
		end
		for _, d in list do expect.truthy(count[d.name] >= 40, `{d.name} {count[d.name]} times in 200`) end
		expect.equal(Rotation.next({ list[1] }, 1, history).name, "A")
		expect.equal(Rotation.due(5), true); expect.equal(Rotation.due(0), false); expect.equal(Rotation.due(6), false); expect.equal(Rotation.due(6, 3), true)
	end)

	-- What is seen is mostly not solid, so that nothing stops a giant from walking with their head through a beam: found here by the map they
	-- walk by and the pieces as they are built. It counts what gets within a good stud of their middle line, above their knees;
	-- posts are walked round, and what only brushes an elbow does nobody harm.
	t.test("room: wherever a giant walks nothing hangs in their way, in every layout, with every danger and every set that can be drawn", function()
		local ArenaPiece, Core = require(Lab.ArenaPiece), game:GetService("ReplicatedStorage").VoxelCore
		local Arena, Kit, World = require(Lab.Arena), require(Core.Kit), require(Lab.World)
		local KNEES, MIDDLE = 2, { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

		local giants, says = {}, {}
		for _, file in Core.Kits:GetChildren() do
			local kit = Kit.get(file.Name)
			if (kit.radius or 1) < 2 then continue end
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false })
			local f, z, tall = arena:spawn({ kit = kit, frame = CFrame.identity }), 0, 0
			f.character.drive = function(dt) z -= 6 * dt; return CFrame.new(0, 0, z), 0 end
			for i = 1, 150 do
				arena:step(1 / 60)
				if i % 10 == 0 then
					for k, idx in f.character.structure.grid:occupied() do if k % 3 == 0 then tall = math.max(tall, World.cellPosition(f.character.structure, idx).Y) end end
				end
			end
			arena:clear(); folder:Destroy()
			table.insert(giants, { name = file.Name, tall = tall, body = { radius = kit.radius, heavy = (kit.weight or 1) >= 3 } })
			table.insert(says, string.format("%s %.1f high", file.Name, tall))
		end
		expect.truthy(#giants >= 3, "giants")

		local pieces = {} -- of each the parts that are seen, as they are at rest, and as they are when it is open
		local function add(list, name, at, open)
			local data = ArenaPiece.data(name)
			if not pieces[name] then
				local own = {}
				for _, spec in data.parts do
					if not spec.hidden then table.insert(own, { name = spec.name, group = spec.group, at = CFrame.new(table.unpack(spec.cf)), half = Vector3.new(spec.size[1], spec.size[2], spec.size[3]) / 2 }) end
				end
				pieces[name] = own
			end
			for _, p in pieces[name] do
				local move = open and p.group and data.moves and data.moves[p.group]
				local by = if move and move.by then CFrame.new(move.by[1], move.by[2], move.by[3]) else CFrame.identity
				table.insert(list, { name = `{name}.{p.name}`, at = at * by * p.at, half = p.half })
			end
		end
		local function seenOf(c)
			local list = {}
			for _, item in c.items do add(list, item.piece, item.at) end
			for _, o in c.obstacles do add(list, o.piece, o.at) end
			for _, e in c.entrances do add(list, e.piece, e.at, true) end
			for _, e in c.closed do add(list, e.piece, e.at) end
			for _, trap in c.traps do if not trap.of and Footprint.exists(trap.kind) then add(list, trap.kind, trap.at) end end
			return list
		end
		-- Adds to `met` what they meet: its name -> the lowest and the highest point of it, and at how many places.
		local function walk(c, list, met, where)
			local grid = Grid.new(c)
			local fx, fz = grid.x[1] % 1, grid.z[1] % 1
			local over = {} -- a column of the arena, a stud wide -> what is in it: from, to, name
			for _, p in list do
				local at, half = p.at, p.half
				local r, u, l = at.RightVector, at.UpVector, at.LookVector
				local wide, deep = math.abs(r.X) * half.X + math.abs(u.X) * half.Y + math.abs(l.X) * half.Z, math.abs(r.Z) * half.X + math.abs(u.Z) * half.Y + math.abs(l.Z) * half.Z
				local high = math.abs(r.Y) * half.X + math.abs(u.Y) * half.Y + math.abs(l.Y) * half.Z
				if at.Y + high < KNEES - 30 or high < 0.05 then continue end
				local up = at:VectorToObjectSpace(Vector3.yAxis)
				for x = math.floor(at.X - wide - fx), math.ceil(at.X + wide - fx) do
					for z = math.floor(at.Z - deep - fz), math.ceil(at.Z + deep - fz) do
						local o = at:PointToObjectSpace(Vector3.new(x + fx, 0, z + fz))
						local from, to = -1e9, 1e9
						for _, a in { { o.X, up.X, half.X }, { o.Y, up.Y, half.Y }, { o.Z, up.Z, half.Z } } do
							local h = math.max(a[3], 0.5) -- no bar is so thin that it falls between two columns
							if math.abs(a[2]) < 1e-6 then
								if math.abs(a[1]) > h then from = 1e9 end
							else
								local one, other = (-a[3] - a[1]) / a[2], (a[3] - a[1]) / a[2]
								from, to = math.max(from, math.min(one, other)), math.min(to, math.max(one, other))
							end
						end
						if from < to then
							local key = x * 10000 + z
							over[key] = over[key] or {}
							table.insert(over[key], { from, to, p.name })
						end
					end
				end
			end
			local walked = 0
			for _, giant in giants do
				local starts = {}
				for _, at in c.starts do table.insert(starts, grid:nearest(at.Position, giant.body, 12)) end
				local reached, count = grid:reach(starts, giant.body)
				walked += count
				for n in reached do
					for _, off in MIDDLE do
						for _, o in over[(math.round(grid.x[n] - fx) + off[1]) * 10000 + math.round(grid.z[n] - fz) + off[2]] or {} do
							if o[1] < grid.y[n] + giant.tall and o[2] > grid.y[n] + KNEES then
								local key = `{where}: {giant.name} through {o[3]}`
								local m = met[key] or { low = math.huge, high = -math.huge, count = 0 }
								met[key] = m
								m.low, m.high, m.count = math.min(m.low, o[1] - grid.y[n]), math.max(m.high, o[2] - grid.y[n]), m.count + 1
							end
						end
					end
				end
			end
			return walked
		end
		local function told(met)
			local rows = {}
			for key, m in met do table.insert(rows, string.format("%s, %.1f to %.1f high, %d times", key, m.low, m.high, m.count)) end
			table.sort(rows)
			return table.concat(rows, "\n")
		end

		-- that it finds what there is: a beam over an empty hall, at three heights
		for _, case in { { 4, 3 }, { 9, 2 }, { 13, 1 }, { 18, 0 } } do
			local met, count = {}, 0
			walk(hall(), { { name = "Beam", at = CFrame.new(0, case[1] + 0.5, 0) * CFrame.Angles(0, 0.4, 0), half = Vector3.new(6, 0.5, 0.2) } }, met, "Hall")
			for _ in met do count += 1 end
			expect.equal(count, case[2], `a beam at {case[1]}: {told(met)}`)
		end

		local met, drawn, walked, alone, known = {}, 0, 0, 0, {}
		for _, d in DEFINITIONS do
			for _, layout in d.layouts do
				local missing, sets, history = 0, {}, {}
				for _, plot in layout.plots or {} do for _, props in plot.of do sets[`{plot.name}={props.name}`] = true; missing += 1 end end
				local seed = 0
				repeat
					seed += 1
					local c
					if seed == 1 then
						c = table.clone(Configure.of(d, layout.name))
						local all, had = {}, {}
						for _, set in layout.traps do for _, trap in set.of do if not had[trap.id] then had[trap.id] = true; known[trap.kind] = true; table.insert(all, trap) end end end
						c.traps = all
					else
						c = Configure.pick(d, seed, history, { danger = seed % 3 / 2, entrances = 1, largest = 3, layout = layout.name }, { kind = kind })
						history = Rotation.note(history, c)
					end
					for _, name in c.props do
						local key = name:gsub("%d+=", "="):gsub("%*", "")
						if sets[key] then sets[key] = nil; missing -= 1 end
					end
					drawn += 1; walked += walk(c, seenOf(c), met, layout.name)
				until missing == 0 and seed >= 3 or seed >= 40
				expect.equal(missing, 0, `{layout.name}: sets that never came`)
			end
		end
		-- and what no layout has yet
		for _, file in kinds:GetChildren() do
			if not known[file.Name] and Footprint.exists(file.Name) then
				alone += 1
				local c = hall({ traps = { { id = "One", kind = file.Name, at = CFrame.identity, size = Vector3.new(9, 9, 9) } } })
				walk(c, seenOf(c), met, "alone")
			end
		end
		expect.equal(told(met), "")
		return `{table.concat(says, ", ")}; {drawn} configurations, {walked} places, {alone} kinds of danger that no layout has`
	end)
end
