--!strict
--!native
-- Where bodies can walk in a configuration: its ground in cells, how much room there is around each of them, what can be reached from
-- where, and the way there. Pure, and seen from the middle of the arena like everything in Schema.
--
-- A cell has one node for every ground in it that somebody can stand on (over and under a bridge). Up a step of 1.5 studs and down one
-- of 2.5 the legs go by themselves (Legs); anything higher is a wall, anything deeper a drop, and nobody walks closer than a stud to one.
-- A way is asked for often and by several at once who go for the same target. So it is reckoned from the target outwards, once for
-- all of them, and kept: whoever asks only reads which node is next.

local Footprint = require(script.Parent.Footprint)
local Schema = require(script.Parent.Schema)
local Within = require(script.Parent.Within)

-- radius: Kit.radius. heavy: tall, and goes through what breaks instead of round it (Kit.weight 2 or more).
export type Body = { radius: number, heavy: boolean }
type Wall = {
	x: number, z: number, ax: number, az: number, bx: number, bz: number, -- its middle and two flat axes
	hx: number, hz: number, reach: number, -- half sizes along them; radius round it all
	low: number, high: number,
	ramp: boolean, -- a strip of a slope: whoever comes up it is not held by what lies ahead
	of: number?, -- the obstacle it stands for, if that one can go
	light: boolean, -- heavy bodies do not mind it
}
type Layer = { top: number, under: number, of: number } -- height of a ground, and of its underside; which slab it is
type Flow = { goal: number, radius: number, heavy: boolean, next: { number }, dist: { number }, used: number }
type Fields = {
	columns: number, rows: number, left: number, near: number,
	count: number, x: { number }, y: { number }, z: { number }, cell: { number }, -- of each node
	stack: { { number } }, -- the nodes of a cell, highest first
	edge: { boolean }, -- too near to a drop
	to: { number }, from: { number }, -- 8 a node: whom one can step to, who can step here; 0: nobody
	walls: { Wall }, gone: { [number]: boolean }, -- obstacles that do not stand now
	room: { number }, wide: { number }, -- studs to the nearest wall, for men and for heavy bodies; ROOM at most
	cost: { number }, danger: { [string]: { nodes: { number }, cost: number } },
	shut: { [number]: number }, bars: { [string]: { number } }, -- nodes in what shuts a way now, and by how many; which nodes, by its name
	flows: { Flow }, clock: number,
}

local Grid = {}
Grid.__index = Grid
export type Grid = typeof(setmetatable({} :: Fields, Grid))

Grid.CELL = 2 -- studs. A gap has to be two studs wider than whoever is to be sure to find it
Grid.UP, Grid.DOWN = 1.5, 2.5 -- studs, as in Legs
Grid.ROOM = 8 -- studs beyond which room is room enough
local TIGHT = 0.3 -- studs of its radius that a body may lack: the cells do not lie where the gaps are
local MAN, GIANT = 7, 17 -- studs of height that have to be free above the ground
local BRINK = 0.8 -- studs all round a node that have to be ground, and not so much lower that one could not step back up
local AROUND = { { BRINK, 0 }, { -BRINK, 0 }, { 0, BRINK }, { 0, -BRINK } }
local STEEP = 0.7 -- Y of the normal of ground that can be stood on
local SLOPE = 0.8 -- rise of a ramp by which it is not taken for a wall
local STRIP = 1 -- studs of height in one strip of a ramp
local KEPT = 16 -- ways that are remembered
local SAME = 3 -- studs between two targets that are the same to whoever is still on the way
local FAR = 12 -- nodes ahead on the way that are looked at for a straight line
local STRAIGHT, SLANT, SNUG, ACTIVE = 10, 14, 6, 70 -- cost of a step, of one along a wall, of one through something dangerous
local TURNS = { { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }
local EVEN = 0.05 -- studs of rise that are no step
local BUCKETS = 128 -- more than the dearest step

local function flatAxis(v: Vector3): (number, number)
	local long = math.sqrt(v.X * v.X + v.Z * v.Z)
	return v.X / long, v.Z / long
end

-- A box as a wall: how far it reaches along two level axes, up and down.
local function wallOf(at: CFrame, size: Vector3, ramp: boolean, of: number?, light: boolean): Wall
	local r, u, l = at.RightVector * size.X / 2, at.UpVector * size.Y / 2, at.LookVector * size.Z / 2
	local lead = if math.abs(at.RightVector.Y) < 0.9 then at.RightVector else at.LookVector
	local ax, az = flatAxis(lead)
	local bx, bz = -az, ax
	local hx = math.abs(r.X * ax + r.Z * az) + math.abs(u.X * ax + u.Z * az) + math.abs(l.X * ax + l.Z * az)
	local hz = math.abs(r.X * bx + r.Z * bz) + math.abs(u.X * bx + u.Z * bz) + math.abs(l.X * bx + l.Z * bz)
	local up = math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y)
	local p = at.Position
	return {
		x = p.X, z = p.Z, ax = ax, az = az, bx = bx, bz = bz, hx = hx, hz = hz, reach = math.sqrt(hx * hx + hz * hz),
		low = p.Y - up, high = p.Y + up, ramp = ramp, of = of, light = light,
	}
end

-- What is solid in a configuration, as walls.
local function wallsOf(c: Schema.Configuration, ground: { Schema.Slab }): { Wall }
	local out: { Wall } = {}
	local function piece(name: string, at: CFrame, of: number?, light: boolean)
		for _, b in Footprint.of(name) do
			table.insert(out, wallOf(at * b.at, b.size, false, of, light))
		end
	end
	for _, item in c.items do
		piece(item.piece, item.at, nil, false)
	end
	for i, o in c.obstacles do
		piece(o.piece, o.at, i, o.breaks == true)
	end
	for _, trap in c.traps do
		-- What of a danger always stands, its posts and frames, by the same data that makes them solid. What comes and goes is told
		-- when it does (Grid.bar), and one that belongs to an obstacle is that obstacle.
		if not trap.of and Footprint.exists(trap.kind) then
			piece(trap.kind, trap.at, nil, false)
		end
	end
	for _, list in { c.entrances, c.closed } do
		for _, e in list do
			piece(e.piece, e.at, nil, false)
		end
	end
	for _, slab in ground do
		local up, size = slab.at.UpVector.Y, slab.size
		if up > 0.999 then
			table.insert(out, wallOf(slab.at * CFrame.new(0, -size.Y / 2, 0), size, false, nil, false))
			continue
		end
		-- a ramp: level strips across the way up, so that its side is a wall where it is high and none where it is low
		local alongX = math.abs(slab.at.RightVector.Y) > math.abs(slab.at.LookVector.Y)
		local long = if alongX then size.X else size.Z
		local rise = long * math.abs(if alongX then slab.at.RightVector.Y else slab.at.LookVector.Y)
		local strips = math.max(1, math.ceil(rise / STRIP))
		for i = 1, strips do
			local off = ((i - 0.5) / strips - 0.5) * long
			local at = slab.at * (if alongX then CFrame.new(off, -size.Y / 2, 0) else CFrame.new(0, -size.Y / 2, off))
			local w = wallOf(at, if alongX then Vector3.new(long / strips, size.Y, size.Z) else Vector3.new(size.X, size.Y, long / strips), true, nil, false)
			w.high = slab.at:PointToWorldSpace(if alongX then Vector3.new(off, 0, 0) else Vector3.new(0, 0, off)).Y
			table.insert(out, w)
		end
	end
	return out
end

-- Slabs in plain numbers: there are many cells, and most ask about ground that is nowhere near.
type Plain = {
	x: number, y: number, z: number, ux: number, uy: number, uz: number, rx: number, ry: number, rz: number, lx: number, ly: number, lz: number,
	hx: number, hz: number, thick: number, reach: number,
}
local function plain(ground: { Schema.Slab }): { Plain }
	local out: { Plain } = {}
	for _, slab in ground do
		local p, u, r, l, size = slab.at.Position, slab.at.UpVector, slab.at.RightVector, slab.at.LookVector, slab.size
		if u.Y >= STEEP then
			table.insert(out, {
				x = p.X, y = p.Y, z = p.Z, ux = u.X, uy = u.Y, uz = u.Z, rx = r.X, ry = r.Y, rz = r.Z, lx = l.X, ly = l.Y, lz = l.Z,
				hx = size.X / 2 + 1e-3, hz = size.Z / 2 + 1e-3, thick = size.Y / u.Y, reach = (size.X * size.X + size.Z * size.Z) / 4 + 0.1,
			})
		end
	end
	return out
end

-- The heights of the ground under a point, highest first, with the underside of what each belongs to.
local function heights(ground: { Plain }, x: number, z: number): { Layer }
	local out: { Layer } = {}
	for i, s in ground do
		local dx, dz = x - s.x, z - s.z
		if dx * dx + dz * dz > s.reach then
			continue
		end
		local dy = -(s.ux * dx + s.uz * dz) / s.uy
		if math.abs(dx * s.rx + dy * s.ry + dz * s.rz) <= s.hx and math.abs(dx * s.lx + dy * s.ly + dz * s.lz) <= s.hz then
			table.insert(out, { top = s.y + dy, under = s.y + dy - s.thick, of = i })
		end
	end
	if #out > 1 then
		table.sort(out, function(a: Layer, b: Layer): boolean
			return a.top > b.top
		end)
	end
	return out
end

-- Can one step from a node to its neighbour, wherever in the cell one crosses? The side of a ramp is a step that grows: low at one end of
-- the cell, it may be too high at the other. Asked for steps up, between two slabs: on a single one there is no side between them.
local function gentle(floors: { Plain }, self: Grid, n: number, m: number): boolean
	local dx, dz = self.x[m] - self.x[n], self.z[m] - self.z[n]
	for side = -1, 1 do
		local x, z = self.x[n] - dz / 2 * side, self.z[n] + dx / 2 * side
		local y = self.y[n]
		for i = 0, 4 do
			local top: number? = nil
			for _, h in heights(floors, x + dx * i / 4, z + dz * i / 4) do
				if h.top < y + MAN then
					top = h.top
					break
				end
			end
			if not top then
				break -- beside the ground; the brink sees to that
			elseif top > y + Grid.UP then
				if i == 0 then
					break -- a wall runs beside them; the room sees to that
				end
				return false
			end
			y = top
		end
	end
	return true
end

-- What a wall leaves of the room of every node round it.
local function press(self: Grid, w: Wall)
	local CELL, ROOM, UP = Grid.CELL, Grid.ROOM, Grid.UP
	local far = w.reach + ROOM
	local room, wide = self.room, self.wide
	for row = math.max(0, (w.z - far - self.near) // CELL), math.min(self.rows - 1, (w.z + far - self.near) // CELL) do
		for column = math.max(0, (w.x - far - self.left) // CELL), math.min(self.columns - 1, (w.x + far - self.left) // CELL) do
			for _, n in self.stack[row * self.columns + column + 1] do
				local y = self.y[n]
				if w.high <= y + UP or w.low >= y + GIANT then
					continue
				end
				local dx, dz = self.x[n] - w.x, self.z[n] - w.z
				local a, b = math.max(0, math.abs(dx * w.ax + dz * w.az) - w.hx), math.max(0, math.abs(dx * w.bx + dz * w.bz) - w.hz)
				local d = math.sqrt(a * a + b * b)
				if d >= ROOM or (w.ramp and w.high <= y + UP + d * SLOPE) then
					continue
				end
				if d < room[n] and w.low < y + MAN then
					room[n] = d
				end
				if d < wide[n] and not w.light then
					wide[n] = d
				end
			end
		end
	end
end

-- What stands on the ground.
local function stood(self: Grid, breathe: (() -> ())?): Grid
	self.room, self.wide = table.create(self.count, Grid.ROOM), table.create(self.count, Grid.ROOM)
	for i, w in self.walls do
		press(self, w)
		if breathe and i % 20 == 0 then
			breathe()
		end
	end
	return self
end

-- breathe: called now and then during the work, for whoever wants to spread it over frames. like: the grid of another choice of the same
-- layout, with the same ground: that is not reckoned again, only what stands on it.
function Grid.new(c: Schema.Configuration, breathe: (() -> ())?, like: Grid?): Grid
	local CELL = Grid.CELL
	local low, high = c.within[1], c.within[1]
	for _, corner in c.within do
		low = low:Min(corner)
		high = high:Max(corner)
	end
	local x0, z0, x1, z1 = low.X, low.Z, high.X, high.Z
	local columns, rows = math.max(1, math.ceil((x1 - x0) / CELL - 1e-6)), math.max(1, math.ceil((z1 - z0) / CELL - 1e-6))
	local ground: { Schema.Slab } = c.ground or { { at = CFrame.identity, size = Vector3.new(x1 - x0 + 60, 20, z1 - z0 + 60) } }
	for _, trap in c.traps do
		if trap.plug then -- it can be stood on while it rests
			ground = table.clone(ground)
			table.insert(ground, trap.plug)
		end
	end
	local self: Grid = setmetatable({
		columns = columns, rows = rows, left = (x0 + x1) / 2 - columns * CELL / 2, near = (z0 + z1) / 2 - rows * CELL / 2,
		count = 0, x = {}, y = {}, z = {}, cell = {}, stack = table.create(columns * rows), edge = {}, to = {}, from = {},
		walls = wallsOf(c, ground), gone = {}, room = {}, wide = {}, cost = {}, danger = {}, shut = {}, bars = {}, flows = {}, clock = 0,
	} :: Fields, Grid)

	if like then
		assert(like.columns == columns and like.rows == rows, `{c.layout} is not on the same ground`)
		self.count, self.x, self.y, self.z, self.cell, self.stack = like.count, like.x, like.y, like.z, like.cell, like.stack
		self.edge, self.to, self.from, self.cost = like.edge, like.to, like.from, table.create(like.count, 0)
		return stood(self, breathe)
	end

	local floors = plain(ground)
	local on: { number } = {} -- the slab of each node
	for row = 0, rows - 1 do
		for column = 0, columns - 1 do
			local x, z = self.left + (column + 0.5) * CELL, self.near + (row + 0.5) * CELL
			local here: { number } = {}
			self.stack[row * columns + column + 1] = here
			if not Within.has(c.within, Vector3.new(x, 0, z)) then
				continue
			end
			local lid = math.huge -- the underside of what is above
			for _, h in heights(floors, x, z) do
				if lid - h.top >= MAN then
					self.count += 1
					local n = self.count
					self.x[n], self.y[n], self.z[n], self.cell[n], self.cost[n] = x, h.top, z, row * columns + column + 1, 0
					on[n] = h.of
					table.insert(here, n)
				end
				lid = math.min(lid, h.under)
			end
		end
		if breathe then
			breathe()
		end
	end

	-- What is ground all round, and which steps lead on.
	for n = 1, self.count do
		local x, y, z = self.x[n], self.y[n], self.z[n]
		for _, off in AROUND do
			local held = false
			for _, h in heights(floors, x + off[1], z + off[2]) do
				held = held or h.top >= y - Grid.UP and h.under < y + MAN
			end
			self.edge[n] = self.edge[n] or not held
		end
		self.edge[n] = self.edge[n] == true
		if breathe and n % 200 == 0 then
			breathe()
		end
	end
	self.to, self.from = table.create(self.count * 8, 0), table.create(self.count * 8, 0)
	for n = 1, self.count do
		if breathe and n % 100 == 0 then
			breathe()
		end
		if self.edge[n] then
			continue
		end
		local cell = self.cell[n] - 1
		local column, row = cell % columns, cell // columns
		for turn, way in TURNS do
			local i, k = column + way[1], row + way[2]
			if i < 0 or k < 0 or i >= columns or k >= rows then
				continue
			end
			for _, m in self.stack[k * columns + i + 1] do
				local rise = self.y[m] - self.y[n]
				if rise <= Grid.UP and rise >= -Grid.DOWN and not self.edge[m] and (rise < EVEN or on[n] == on[m] or gentle(floors, self, n, m)) then
					self.to[(n - 1) * 8 + turn] = m
					self.from[(m - 1) * 8 + (turn + 3) % 8 + 1] = n
					break
				end
			end
		end
	end
	return stood(self, breathe)
end

-- Is there room for this body at a node, and nothing shut? Not whether anybody comes there.
function Grid.free(self: Grid, n: number, body: Body): boolean
	return not self.edge[n] and not self.shut[n] and (if body.heavy then self.wide else self.room)[n] >= body.radius - TIGHT
end

local function below(self: Grid, x: number, y: number, z: number): number?
	local column, row = math.floor((x - self.left) / Grid.CELL), math.floor((z - self.near) / Grid.CELL)
	if column < 0 or row < 0 or column >= self.columns or row >= self.rows then
		return nil
	end
	for _, n in self.stack[row * self.columns + column + 1] do
		if self.y[n] <= y + Grid.UP then
			return n
		end
	end
	return nil
end

-- The node whose ground is right under a point (or that somebody who jumps will land on), whether or not there is room; nil: a drop.
function Grid.under(self: Grid, at: Vector3): number?
	return below(self, at.X, at.Y, at.Z)
end

-- The nearest node where there is room for this body; within: studs. set: only one of these.
function Grid.nearest(self: Grid, at: Vector3, body: Body, within: number, set: { [number]: any }?): number?
	local CELL = Grid.CELL
	local x, y, z = at.X, at.Y, at.Z
	local column, row = math.floor((x - self.left) / CELL), math.floor((z - self.near) / CELL)
	local best: number?, least = nil, within * within
	for ring = 0, math.ceil(within / CELL) + 1 do
		if best and (ring - 1) * CELL * ((ring - 1) * CELL) > least then
			break
		end
		for k = math.max(0, row - ring), math.min(self.rows - 1, row + ring) do
			local whole = math.abs(k - row) == ring
			for i = column - ring, column + ring, if whole or ring == 0 then 1 else 2 * ring do
				if i < 0 or i >= self.columns then
					continue
				end
				for _, n in self.stack[k * self.columns + i + 1] do
					local dx, dz = self.x[n] - x, self.z[n] - z
					local dy = math.max(0, math.abs(self.y[n] - y) - Grid.UP) * 3 -- another floor is far away
					local d = dx * dx + dz * dz + dy * dy
					if d < least and (not set or set[n]) and self:free(n, body) then
						best, least = n, d
					end
				end
			end
		end
	end
	return best
end

local function linked(self: Grid, n: number, m: number): boolean
	local base = (n - 1) * 8
	for turn = 1, 8 do
		if self.to[base + turn] == m then
			return true
		end
	end
	return false
end

local function open(self: Grid, x0: number, y: number, z0: number, x1: number, y1: number, z1: number, body: Body): boolean
	local dx, dz = x1 - x0, z1 - z0
	local steps = math.ceil(math.sqrt(dx * dx + dz * dz))
	local room, least = if body.heavy then self.wide else self.room, body.radius - TIGHT
	local last = below(self, x0, y, z0)
	for i = 1, steps - 1 do
		local n = below(self, x0 + dx * i / steps, y, z0 + dz * i / steps)
		if n and last and n ~= last and math.abs(self.y[n] - self.y[last]) >= EVEN and not linked(self, last, n) then
			return false -- over the side of a ramp
		end
		last = n
		if not n or self.y[n] < y - Grid.DOWN or self.cost[n] > 0 or self.shut[n] or self.edge[n] or (room[n] < least and i > body.radius and i < steps - body.radius) then
			return false
		end
		y = self.y[n]
	end
	return math.abs(y1 - y) < Grid.DOWN + Grid.UP
end

-- Can this body walk straight from one point to the other? Its own place may be tighter than it likes: it stands there.
function Grid.straight(self: Grid, from: Vector3, to: Vector3, body: Body): boolean
	return open(self, from.X, from.Y, from.Z, to.X, to.Y, to.Z, body)
end

-- Every node that this body can come to from any of these; back: from which it can come to one of these.
function Grid.reach(self: Grid, starts: { number }, body: Body, back: boolean?): ({ [number]: boolean }, number)
	local steps = if back then self.from else self.to
	local seen: { [number]: boolean }, queue: { number } = {}, {}
	for _, n in starts do
		if not seen[n] and self:free(n, body) then
			seen[n] = true
			table.insert(queue, n)
		end
	end
	local i = 1
	while queue[i] do
		local base = (queue[i] - 1) * 8
		for turn = 1, 8 do
			local m = steps[base + turn]
			if m ~= 0 and not seen[m] and self:free(m, body) then
				seen[m] = true
				table.insert(queue, m)
			end
		end
		i += 1
	end
	return seen, #queue
end

-- From everywhere to one node, by the least cost: which node is next. What is shut is a wall for whoever has any other way, however long;
-- whoever has none goes up to it, and on when it opens.
local function flow(self: Grid, goal: number, body: Body): Flow
	local count, from, cost, shut = self.count, self.from, self.cost, self.shut
	local room, edge = if body.heavy then self.wide else self.room, self.edge
	local least, snug = body.radius - TIGHT, body.radius + 1
	local dist: { number }, next: { number } = table.create(count, math.huge), table.create(count, 0)
	local buckets: { { number } } = {}
	for i = 1, BUCKETS do
		buckets[i] = {}
	end
	dist[goal] = 0
	buckets[1][1] = goal
	local waiting, at = 1, 0
	local held: { number } = {} -- in what is shut, and after each the node from which one came there; read once everything else is known
	local through = false
	while waiting > 0 or #held > 0 do
		if waiting == 0 then
			for i = 1, #held, 2 do
				local m, d = held[i], at + STRAIGHT
				if dist[m] == math.huge then
					dist[m], next[m] = d, held[i + 1]
					table.insert(buckets[d % BUCKETS + 1], m)
					waiting += 1
				end
			end
			held, through = {}, true
			continue
		end
		local bucket = buckets[at % BUCKETS + 1]
		local n = table.remove(bucket)
		if not n then
			at += 1
			continue
		end
		waiting -= 1
		if dist[n] ~= at then
			continue -- a shorter way came first
		end
		local base = (n - 1) * 8
		for turn = 1, 8 do
			local m = from[base + turn]
			if m ~= 0 and room[m] >= least and not edge[m] then
				if shut[m] and not through then
					table.insert(held, m)
					table.insert(held, n)
					continue
				end
				local d = at + (if turn % 2 == 1 then STRAIGHT else SLANT) + cost[m] + (if room[m] < snug then SNUG else 0)
				if d < dist[m] then
					dist[m], next[m] = d, n
					table.insert(buckets[d % BUCKETS + 1], m)
					waiting += 1
				end
			end
		end
	end
	return { goal = goal, radius = body.radius, heavy = body.heavy, next = next, dist = dist, used = self.clock }
end

-- away: studs from whoever asks to the goal. From afar a goal beside this one is as good.
local function flowTo(self: Grid, goal: number, body: Body, away: number): Flow
	local same = math.max(SAME, away / 4)
	local oldest, last = 1, math.huge
	for i, f in self.flows do
		if f.heavy == body.heavy and f.radius == body.radius then
			local dx, dz = self.x[f.goal] - self.x[goal], self.z[f.goal] - self.z[goal]
			if dx * dx + dz * dz <= same * same and math.abs(self.y[f.goal] - self.y[goal]) <= Grid.UP then
				f.used = self.clock
				return f
			end
		end
		if f.used < last then
			oldest, last = i, f.used
		end
	end
	local made = flow(self, goal, body)
	self.flows[if #self.flows < KEPT then #self.flows + 1 else oldest] = made
	return made
end

-- Where this body has to go now to get to `to`: nil if it can go straight there, or if there is no way (second result false).
function Grid.way(self: Grid, body: Body, from: Vector3, to: Vector3): (Vector3?, boolean)
	self.clock += 1
	if self:straight(from, to, body) then
		return nil, true
	end
	local start, goal = self:nearest(from, body, Grid.ROOM), self:nearest(to, body, Grid.ROOM)
	if not start or not goal then
		return nil, false
	end
	local f = flowTo(self, goal, body, math.sqrt((self.x[goal] - self.x[start]) ^ 2 + (self.z[goal] - self.z[start]) ^ 2))
	if f.dist[start] == math.huge then
		return nil, false
	end
	local n, best = start, start
	local x, y, z = from.X, from.Y, from.Z
	for _ = 1, FAR do
		n = f.next[n]
		if n == 0 or n == nil then
			break
		elseif open(self, x, y, z, self.x[n], self.y[n], self.z[n], body) then
			best = n
		end
	end
	if best == start and f.next[start] ~= 0 and (self.x[start] - x) ^ 2 + (self.z[start] - z) ^ 2 < Grid.CELL * Grid.CELL then
		best = f.next[start]
	end
	return Vector3.new(self.x[best], self.y[best], self.z[best]), true
end

-- Studs this body has to walk from one point to the other; nil: there is no way.
function Grid.distance(self: Grid, body: Body, from: Vector3, to: Vector3): number?
	local start, goal = self:nearest(from, body, Grid.ROOM), self:nearest(to, body, Grid.ROOM)
	if not start or not goal then
		return nil
	end
	local f = flowTo(self, goal, body, 0)
	local studs, n = 0, start
	if f.dist[n] == math.huge then
		return nil
	end
	while f.next[n] ~= 0 do
		local m = f.next[n]
		studs += math.sqrt((self.x[m] - self.x[n]) ^ 2 + (self.z[m] - self.z[n]) ^ 2)
		n = m
	end
	return studs
end

-- An obstacle (its number in the configuration) has broken, or stands again.
function Grid.stand(self: Grid, obstacle: number, stands: boolean)
	if (self.gone[obstacle] == true) == not stands then
		return
	end
	self.gone[obstacle] = if stands then nil :: any else true
	table.clear(self.flows)
	local near: { Wall } = {}
	for _, w in self.walls do
		if w.of ~= obstacle then
			continue
		elseif stands then
			press(self, w)
			continue
		end
		local far = w.reach + Grid.ROOM
		for n = 1, self.count do
			if (self.x[n] - w.x) ^ 2 + (self.z[n] - w.z) ^ 2 < far * far then
				self.room[n], self.wide[n] = Grid.ROOM, Grid.ROOM
			end
		end
		for _, other in self.walls do -- those that reach there press again; what they press elsewhere is so already
			if (other.x - w.x) ^ 2 + (other.z - w.z) ^ 2 < (far + other.reach + Grid.ROOM) ^ 2 and not (other.of and self.gone[other.of]) then
				table.insert(near, other)
			end
		end
	end
	for _, w in near do
		press(self, w)
	end
end

-- The nodes in a box (at: the middle of its lower face), and those less than `more` studs beside it.
function Grid.inside(self: Grid, at: CFrame, size: Vector3, more: number?): { number }
	local out: { number } = {}
	local x, z, high = size.X / 2 + (more or 0), size.Z / 2 + (more or 0), size.Y
	local p, r, u, l = at.Position, at.RightVector, at.UpVector, at.LookVector
	local px, py, pz, rx, ry, rz, ux, uy, uz, lx, ly, lz = p.X, p.Y, p.Z, r.X, r.Y, r.Z, u.X, u.Y, u.Z, l.X, l.Y, l.Z
	local CELL, far = Grid.CELL, math.sqrt(x * x + z * z) + high
	for row = math.max(0, (pz - far - self.near) // CELL), math.min(self.rows - 1, (pz + far - self.near) // CELL) do
		for column = math.max(0, (px - far - self.left) // CELL), math.min(self.columns - 1, (px + far - self.left) // CELL) do
			for _, n in self.stack[row * self.columns + column + 1] do
				local dx, dy, dz = self.x[n] - px, self.y[n] - py, self.z[n] - pz
				local up = dx * ux + dy * uy + dz * uz
				if up <= high and up >= -Grid.DOWN and math.abs(dx * rx + dy * ry + dz * rz) <= x and math.abs(dx * lx + dy * ly + dz * lz) <= z then
					table.insert(out, n)
				end
			end
		end
	end
	return out
end

-- Something dangerous is there now, by any name; ways lead round it as long as there is a way round. areas: nil: it is over.
function Grid.mark(self: Grid, name: string, areas: { { at: CFrame, size: Vector3 } }?)
	local old = self.danger[name]
	if not old and not areas then
		return
	end
	if old then
		for _, n in old.nodes do
			self.cost[n] -= old.cost
		end
		self.danger[name] = nil
	end
	if areas then
		local nodes = {}
		for _, area in areas do
			for _, n in self:inside(area.at, area.size, 1) do
				if self.cost[n] < ACTIVE then
					self.cost[n] += ACTIVE / 2
					table.insert(nodes, n)
				end
			end
		end
		self.danger[name] = { nodes = nodes, cost = ACTIVE / 2 }
	end
	table.clear(self.flows)
end

-- Something solid stands in these boxes now, by any name (at: the middle of the lower face). nil: it is open again.
function Grid.bar(self: Grid, name: string, boxes: { { at: CFrame, size: Vector3 } }?)
	local old, shut = self.bars[name], self.shut
	if not old and not boxes then
		return
	end
	for _, n in old or {} do
		shut[n] = if shut[n] > 1 then shut[n] - 1 else nil :: any
	end
	local nodes: { number } = {}
	for _, box in boxes or {} do
		for _, n in self:inside(box.at, box.size, 1) do
			shut[n] = (shut[n] or 0) + 1
			table.insert(nodes, n)
		end
	end
	self.bars[name] = if boxes then nodes else nil :: any
	table.clear(self.flows)
end

return Grid
