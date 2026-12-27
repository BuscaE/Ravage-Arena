--!strict
--!native
-- May this configuration be played? Every fault has the name of its rule and says what and where, for whoever draws. No fault: it is
-- fair, everybody gets everywhere, and there is always somewhere to go. Pure.
--
-- Bodies are measured by three: a man, the largest that is asked for as one that goes round barricades, and the same as one that
-- goes through them.

local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Footprint = require(script.Parent.Footprint)
local Grid = require(script.Parent.Grid)
local Schema = require(script.Parent.Schema)
local ArenaLook = require(script.Parent.Parent.ArenaLook)
local kinds = script.Parent.Parent.Hazards.Kinds

export type Fault = { rule: string, what: string }
export type Options = {
	like: Grid.Grid?, -- of another choice of the same layout, if there is one: what can be walked on is not reckoned again (Grid.new)
	kind: ((name: string) -> { when: string, rolled: boolean? }?)?, -- instead of the files in Hazards/Kinds
	breathe: (() -> ())?, -- called now and then during the work, for whoever wants to spread it over frames
}
-- A box standing on its lower face, as everything here is compared.
type Block = { x: number, z: number, ax: number, az: number, hx: number, hz: number, low: number, high: number }

local Check = {}

local MAN: Grid.Body = { radius = 1.1, heavy = false }
local ROUND = 2.6 -- radius of the largest that goes round barricades (the Stalker)
local BIG, TALL, SMALL = 2, 17, 7 -- radius from which a body counts as a monster; studs of height for one, and for a man
local FRONT = 5 -- studs before an entrance that belong to it
local STAND = 2 -- studs round a start place
local LEVEL = 0.5 -- studs that things may lie into each other before they touch
local SAFE = 0.6 -- share of the ground that stays safe with everything active
local ROLL = 6 -- studs to a safe spot
local BESIDE = 1 -- studs from a danger from which on a place is safe
local NEXT, TURN = 6, 0.1 -- traps nearer to each other than so many studs begin so much of a round apart
local ARM = 8 -- studs that a monster strikes beyond the place it stands on
local BLADE: Grid.Body = { radius = 0.5, heavy = false } -- what has to have a free way for that
local POCKET = 3 -- cells; fewer than that are a corner and no ground
local HALL = 12 -- cells that make a place of their own to a large body
local STARTS, APART, FAR, DUEL = 8, 3, 12, 12 -- how many; studs from each other, from an open entrance, of two duellists
local MIRROR = 0.5 -- studs, for what stands on both sides

local function block(at: CFrame, size: Vector3): Block
	local r = at.RightVector
	local long = math.sqrt(r.X * r.X + r.Z * r.Z)
	return {
		x = at.X, z = at.Z, ax = r.X / long, az = r.Z / long, hx = size.X / 2, hz = size.Z / 2, low = at.Y, high = at.Y + size.Y,
	}
end

local function corners(b: Block): { { number } }
	local out = {}
	for _, s in { { 1, 1 }, { 1, -1 }, { -1, -1 }, { -1, 1 } } do
		local u, v = b.hx * s[1], b.hz * s[2]
		table.insert(out, { b.x + b.ax * u - b.az * v, b.z + b.az * u + b.ax * v })
	end
	return out
end

-- Studs from a point to a block, seen from above.
local function beside(b: Block, x: number, z: number): number
	local dx, dz = x - b.x, z - b.z
	local u, v = math.max(0, math.abs(dx * b.ax + dz * b.az) - b.hx), math.max(0, math.abs(dz * b.ax - dx * b.az) - b.hz)
	return math.sqrt(u * u + v * v)
end

-- Studs between two blocks, seen from above; 0: they touch.
local function between(a: Block, b: Block): number
	local mine, theirs = corners(a), corners(b)
	local split = false
	for _, axis in { { a.ax, a.az }, { -a.az, a.ax }, { b.ax, b.az }, { -b.az, b.ax } } do
		local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
		for i = 1, 4 do
			local p, q = mine[i][1] * axis[1] + mine[i][2] * axis[2], theirs[i][1] * axis[1] + theirs[i][2] * axis[2]
			a0 = math.min(a0, p)
			a1 = math.max(a1, p)
			b0 = math.min(b0, q)
			b1 = math.max(b1, q)
		end
		split = split or a1 < b0 or b1 < a0
	end
	if not split then
		return 0
	end
	local least = math.huge
	for i = 1, 4 do
		least = math.min(least, beside(b, mine[i][1], mine[i][2]), beside(a, theirs[i][1], theirs[i][2]))
	end
	return least
end

local function touch(a: Block, b: Block): boolean
	return a.low < b.high - LEVEL and b.low < a.high - LEVEL and between(a, b) == 0
end

local function smaller(b: Block): Block
	local c = table.clone(b)
	c.hx = math.max(0.1, b.hx - LEVEL / 2)
	c.hz = math.max(0.1, b.hz - LEVEL / 2)
	return c
end

local function place(at: CFrame | Vector3): string
	return string.format("%.1f, %.1f, %.1f", at.X, at.Y, at.Z)
end

-- The boxes of a piece as blocks. Boxes that lean are taken as wide as they are.
local function footprint(piece: string, at: CFrame): { Block }
	local out = {}
	for _, b in Footprint.of(piece) do
		local whole = at * b.at
		local r, u, l = whole.RightVector * b.size.X / 2, whole.UpVector * b.size.Y / 2, whole.LookVector * b.size.Z / 2
		local up = math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y)
		local level = block(whole, b.size)
		if whole.UpVector.Y < 0.99 then
			local function along(x: number, z: number): number
				return math.abs(r.X * x + r.Z * z) + math.abs(u.X * x + u.Z * z) + math.abs(l.X * x + l.Z * z)
			end
			level.hx = along(level.ax, level.az)
			level.hz = along(-level.az, level.ax)
		end
		level.low = whole.Y - up
		level.high = whole.Y + up
		table.insert(out, level)
	end
	return out
end

local function kindOf(name: string): { when: string, rolled: boolean? }?
	local file = kinds:FindFirstChild(name)
	return if file then (require :: any)(file) else nil
end

-- Does one of these things stand where the danger strikes? For whoever draws, so that less is thrown away; of one that can go several ways
-- only `faults` can tell.
function Check.covers(obstacles: { Schema.Obstacle }, trap: Schema.Trap): boolean
	local areas = HazardMotion.areas(trap.kind, trap.size)
	if #areas ~= 1 then
		return false
	end
	local danger = smaller(block(trap.at * areas[1].at, areas[1].size))
	for _, item in obstacles do
		if item.id == nil or item.id ~= trap.of then
			for _, b in footprint(item.piece, item.at) do
				if b.high - item.at.Y > Grid.UP and touch(danger, b) then
					return true
				end
			end
		end
	end
	return false
end

type Danger = { trap: Schema.Trap, struck: boolean, rolled: boolean, ways: { { at: CFrame, size: Vector3 } } }

function Check.faults(c: Schema.Configuration, wish: Schema.Wish, options: Options?): { Fault }
	local o: Options = options or {}
	local out: { Fault } = {}
	local function fault(rule: string, what: string)
		table.insert(out, { rule = rule, what = what })
	end

	-- Names -----------------------------------------------------------------------------------------------------------
	local function known(piece: string?)
		if piece and not Footprint.exists(piece) then
			fault("Names", `there is no piece {piece}`)
		end
	end
	for _, item in c.items do
		known(item.piece)
	end
	local owned: { [string]: Schema.Obstacle } = {}
	for _, item in c.obstacles do
		known(item.piece)
		if item.id then
			if owned[item.id] then
				fault("Names", `two obstacles are called {item.id}`)
			end
			owned[item.id] = item
		end
	end
	local doors: { [string]: boolean } = {}
	for _, list in { c.entrances, c.closed } do
		for _, e in list do
			known(e.piece)
			known(e.room)
			if doors[e.id] then
				fault("Names", `two entrances are called {e.id}`)
			end
			doors[e.id] = true
		end
	end
	for _, slab in c.ground or {} do
		if slab.look and not (ArenaLook :: any)[slab.look] then
			fault("Names", `there is no look {slab.look}`)
		end
	end
	local dangers: { Danger } = {}
	local traps: { [string]: boolean } = {}
	for _, trap in c.traps do
		if traps[trap.id] then
			fault("Names", `two traps are called {trap.id}`)
		end
		traps[trap.id] = true
		if trap.of and not owned[trap.of] then
			fault("Names", `{trap.id} belongs to {trap.of}, which is not there`)
		end
		local kind = (o.kind or kindOf)(trap.kind)
		if not kind then
			fault("Names", `there is no danger {trap.kind}`)
			continue
		end
		local ways = {}
		for i, area in HazardMotion.areas(trap.kind, trap.size) do
			ways[i] = { at = trap.at * area.at, size = area.size }
		end
		table.insert(dangers, { trap = trap, struck = kind.when == "Struck", rolled = kind.rolled == true, ways = ways })
	end
	if out[1] then
		return out -- nothing else can be said of what does not exist
	end

	-- What lies on what ----------------------------------------------------------------------------------------------
	type Thing = { block: Block, what: string, of: string? }
	local things: { Thing } = {}
	for _, item in c.obstacles do
		for _, b in footprint(item.piece, item.at) do
			local floor = item.at.Y
			if b.high - floor > Grid.UP then -- over what is lower one simply walks
				table.insert(things, { block = b, what = `the {item.piece} at {place(item.at)}`, of = item.id })
			end
		end
	end
	for _, list in { c.entrances, c.closed } do
		for _, e in list do
			local open = list == c.entrances
			local deep = if open then FRONT else 0 -- before a shut one there may be something
			table.insert(things, {
				block = block(e.at * CFrame.new(0, 0, (e.behind.Z - deep) / 2), Vector3.new(e.width, e.height, e.behind.Z + deep)), what = `the entrance {e.id}`, of = nil,
			})
		end
	end
	local people: { Thing } = {}
	local function stands(at: CFrame, what: string)
		table.insert(people, { block = block(at, Vector3.new(2 * STAND, SMALL, 2 * STAND)), what = `{what} at {place(at)}`, of = nil })
	end
	for i, at in c.starts do
		stands(at, `start {i}`)
	end
	if wish.duel then
		for i, at in c.duel or {} do
			stands(at, `duel place {i}`)
		end
	end
	local taken: { { Block } } = {} -- the places where each danger surely harms
	for i, d in dangers do
		taken[i] = if #d.ways == 1 then { smaller(block(d.ways[1].at, d.ways[1].size)) } else {}
	end
	local free: { { number } } = {} -- of a danger that can go several ways, those it can go
	for i, d in dangers do
		local own = d.trap.of
		local function meets(b: Block): string?
			for _, list in { things, people } do
				for _, thing in list do
					if (own == nil or thing.of ~= own) and touch(b, thing.block) then
						return thing.what
					end
				end
			end
			for k, blocks in taken do
				for _, other in blocks do
					if k ~= i and touch(b, other) then
						return dangers[k].trap.id
					end
				end
			end
			return nil
		end
		free[i] = {}
		if #d.ways == 1 then
			local b = taken[i][1]
			local what = meets(b)
			if what then
				fault("Overlap", `{d.trap.id} at {place(d.trap.at)} lies on {what}`)
			end
			free[i][1] = 1
			continue
		end
		local blocked = {}
		for k, way in d.ways do
			local what = meets(smaller(block(way.at, way.size)))
			if what then
				table.insert(blocked, `{k} meets {what}`)
			else
				table.insert(free[i], k)
			end
		end
		local bend = false -- two that are not opposite: one of them is away from whoever strikes it
		for _, k in free[i] do
			for _, m in free[i] do
				bend = bend or (k ~= m and (k - m) % #d.ways ~= #d.ways / 2)
			end
		end
		if not bend then
			fault("Heading", `{d.trap.id} at {place(d.trap.at)} can fall only {#free[i]} ways: {table.concat(blocked, "; ")}`)
		end
	end
	for i, d in dangers do
		for k = i + 1, #dangers do
			local e = dangers[k]
			if d.struck or e.struck or #d.ways > 1 or #e.ways > 1 then
				continue -- they do not go by the clock
			end
			local gap = between(block(d.ways[1].at, d.ways[1].size), block(e.ways[1].at, e.ways[1].size))
			local off = math.abs((d.trap.turn or 0) - (e.trap.turn or 0)) % 1
			if gap < NEXT and math.min(off, 1 - off) < TURN then
				fault("Turn", string.format("%s and %s are %.1f studs apart and strike at the same time", d.trap.id, e.trap.id, gap))
			end
		end
	end

	-- Ground ----------------------------------------------------------------------------------------------------------
	local breathe = o.breathe or function() end
	local grid = Grid.new(c, breathe, o.like)
	local bodies = { MAN }
	local largest: Grid.Body = { radius = math.max(wish.largest, MAN.radius), heavy = wish.largest >= BIG }
	if wish.largest >= BIG then
		table.insert(bodies, { radius = math.min(wish.largest, ROUND), heavy = false })
		table.insert(bodies, largest)
	end

	-- Entrances. What is behind them has no cells; so whoever comes begins before the threshold.
	local function fits(e: Schema.Entrance, body: Grid.Body): string?
		local wide, high = 2 * body.radius, if body.radius >= BIG and body.heavy then TALL else SMALL
		if e.width < wide + 1 or e.height < high then
			return "is too small"
		end
		for _, w in e.waiting do
			local p = w.at.Position
			if (w.large or body.radius < BIG) and math.abs(p.X) + body.radius <= e.behind.X / 2 and p.Z - body.radius >= 0 and p.Z + body.radius <= e.behind.Z and e.behind.Y >= high then
				return nil
			end
		end
		return "has no place for it to wait"
	end
	local mouths: { { number } } = {} -- for each body, where it comes in
	for i, body in bodies do
		mouths[i] = {}
		local reasons = {}
		for _, e in c.entrances do
			local why = fits(e, body)
			if not why then
				local n = grid:nearest(e.at * Vector3.new(0, 0, -body.radius - 2), body, FRONT)
				if n then
					table.insert(mouths[i], n)
				else
					why = "has no room before it"
				end
			end
			if why then
				table.insert(reasons, `{e.id} {why}`)
				if i == 1 then
					fault("Entrance", `{e.id} {why}, for a man`)
				end
			end
		end
		if not mouths[i][1] and i > 1 then
			fault("Entrance", string.format("nobody of radius %.1f gets in: %s", body.radius, table.concat(reasons, ", ")))
		end
	end
	if not c.entrances[1] and not wish.duel then
		fault("Entrance", "none opens")
	end
	if wish.duel and not mouths[1][1] and c.duel then
		mouths[1][1] = grid:nearest(c.duel[1].Position, MAN, ROLL) :: any
	end
	if not mouths[1][1] then
		return out
	end

	-- Groups of cells that belong together, of those for which `of` holds.
	local function groups(of: (n: number) -> boolean, least: number, tell: (n: number, count: number) -> ())
		breathe()
		local seen: { [number]: boolean } = {}
		for n = 1, grid.count do
			if seen[n] or not of(n) then
				continue
			end
			local queue = { n }
			seen[n] = true
			local i = 1
			while queue[i] do
				local base = (queue[i] - 1) * 8
				for turn = 1, 8 do
					for _, m in { grid.to[base + turn], grid.from[base + turn] } do
						if m ~= 0 and not seen[m] and of(m) then
							seen[m] = true
							table.insert(queue, m)
						end
					end
				end
				i += 1
			end
			if #queue >= least then
				tell(n, #queue)
			end
		end
	end
	local function spot(n: number): Vector3
		return Vector3.new(grid.x[n], grid.y[n], grid.z[n])
	end
	local function where(n: number): string
		return place(spot(n))
	end

	local first = { mouths[1][1] }
	local walked, count = grid:reach(first, MAN)
	local returns = grid:reach(first, MAN, true)
	groups(function(n)
		return grid:free(n, MAN) and not walked[n]
	end, POCKET, function(n, cells)
		fault("Reach", `nobody gets to the ground round {where(n)} ({cells} cells)`)
	end)
	groups(function(n)
		return walked[n] and not returns[n]
	end, 1, function(n, cells)
		fault("Reach", `nobody gets away from the ground round {where(n)} ({cells} cells)`)
	end)
	for i, body in bodies do
		if i == 1 or not mouths[i][1] then
			continue
		end
		local name = string.format("a body of radius %.1f%s", body.radius, if body.heavy then " that goes through barricades" else "")
		local there, back = grid:reach({ mouths[i][1] }, body), grid:reach({ mouths[i][1] }, body, true)
		groups(function(n)
			return grid:free(n, body) and not (there[n] and back[n])
		end, HALL, function(n, cells)
			fault("Narrow", `{name} does not get to the ground round {where(n)} and back ({cells} cells)`)
		end)
		if body ~= largest then
			continue
		end
		-- Wherever a man can stand, it has to come near enough to strike.
		local far = math.ceil(ARM / Grid.CELL)
		groups(function(n)
			if not walked[n] or there[n] then
				return false
			end
			local cell = grid.cell[n] - 1
			local column, row = cell % grid.columns, cell // grid.columns
			for k = math.max(0, row - far), math.min(grid.rows - 1, row + far) do
				for q = math.max(0, column - far), math.min(grid.columns - 1, column + far) do
					for _, m in grid.stack[k * grid.columns + q + 1] do
						if there[m] and (grid.x[m] - grid.x[n]) ^ 2 + (grid.z[m] - grid.z[n]) ^ 2 <= ARM * ARM then
							local up = math.abs(grid.y[m] - grid.y[n]) -- onto a platform it strikes over the edge
							if up <= ARM and (up > Grid.UP or grid:straight(spot(m), spot(n), BLADE)) then
								return false
							end
						end
					end
				end
			end
			return true
		end, POCKET, function(n, cells)
			fault("Refuge", `{name} never gets at who stands round {where(n)} ({cells} cells)`)
		end)
	end

	-- Danger ----------------------------------------------------------------------------------------------------------
	if c.danger > wish.danger + 1e-6 then
		fault("Danger", `{c.danger} where {wish.danger} is wished`)
	end
	local clock: { [number]: boolean } = {} -- cells that are dangerous when all that goes by itself is active
	for _, d in dangers do
		if not d.struck and not d.rolled then
			for _, way in d.ways do
				for _, n in grid:inside(way.at, way.size, BESIDE) do
					clock[n] = true
				end
			end
		end
	end
	local harmed = 0
	for n in clock do
		if walked[n] then
			harmed += 1
		end
	end
	if harmed > count * (1 - SAFE) then
		fault("Safe", string.format("only %.0f %% of the ground is safe with everything active", 100 * (1 - harmed / count)))
	end
	local step = math.ceil(ROLL / Grid.CELL)
	for i, d in dangers do
		if d.rolled then
			continue
		end
		for _, k in free[i] do
			breathe()
			local way = d.ways[k]
			local also: { [number]: boolean } = {} -- what falls once lies there beside all the rest
			if d.struck then
				for _, n in grid:inside(way.at, way.size, BESIDE) do
					also[n] = true
				end
			end
			for _, n in grid:inside(way.at, way.size) do
				if not walked[n] then
					continue
				end
				local cell = grid.cell[n] - 1
				local column, row = cell % grid.columns, cell // grid.columns
				local safe = false
				for r = math.max(0, row - step), math.min(grid.rows - 1, row + step) do
					for q = math.max(0, column - step), math.min(grid.columns - 1, column + step) do
						for _, m in grid.stack[r * grid.columns + q + 1] do
							safe = safe
								or walked[m] and not clock[m] and not also[m]
									and (grid.x[m] - grid.x[n]) ^ 2 + (grid.z[m] - grid.z[n]) ^ 2 <= ROLL * ROLL
									and math.abs(grid.y[m] - grid.y[n]) <= Grid.DOWN
						end
					end
				end
				if not safe then
					fault("Escape", `no safe spot within {ROLL} studs of {where(n)} in {d.trap.id}`)
					break
				end
			end
		end
	end

	-- Players ---------------------------------------------------------------------------------------------------------
	local function good(at: CFrame, what: string)
		local n = grid:under(at.Position)
		if not n or math.abs(grid.y[n] - at.Y) > LEVEL + Grid.UP then
			fault("Start", `{what} at {place(at)} is not on the ground`)
		elseif not walked[n] then
			fault("Start", `{what} at {place(at)} is in something, or cut off`)
		end
		for _, e in c.entrances do
			local gap = beside(block(e.at, Vector3.new(e.width, e.height, 0.2)), at.X, at.Z)
			if gap < FAR then
				fault("Start", string.format("%s is %.1f studs from the entrance %s", what, gap, e.id))
			end
		end
	end
	if #c.starts < STARTS then
		fault("Start", `{#c.starts} starts, {STARTS} are needed`)
	end
	for i, at in c.starts do
		good(at, `start {i}`)
		for k = i + 1, #c.starts do
			local gap = (c.starts[k].Position - at.Position).Magnitude
			if gap < APART then
				fault("Start", string.format("starts %d and %d are %.1f studs apart", i, k, gap))
			end
		end
	end
	if wish.duel then
		local two = c.duel
		local half = CFrame.Angles(0, math.pi, 0)
		if not two or #two ~= 2 then
			fault("Duel", "there are no two places")
			return out
		end
		for i, at in two do
			good(at, `duel place {i}`)
		end
		local other = half * two[1]
		if (other.Position - two[2].Position).Magnitude > MIRROR or other.LookVector:Dot(two[2].LookVector) < 0.99 then
			fault("Duel", "the places are not the same turned about")
		elseif (two[1].Position - two[2].Position).Magnitude < DUEL then
			fault("Duel", "the places are too near to each other")
		end
		local function mirrored(list: { any }, name: (any) -> string)
			for _, a in list do
				local want, found = (half * a.at).Position, false
				for _, b in list do
					found = found or (name(b) == name(a) and (b.at.Position - want).Magnitude <= MIRROR)
				end
				if not found then
					fault("Duel", `the {name(a)} at {place(a.at)} has nothing like it on the other side`)
				end
			end
		end
		mirrored(c.obstacles, function(a)
			return a.piece
		end)
		mirrored(c.traps, function(a)
			return a.kind
		end)
	end
	return out
end

return Check
