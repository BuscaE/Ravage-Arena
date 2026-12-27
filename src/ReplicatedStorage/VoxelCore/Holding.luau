--!strict
--!native
--!optimize 2
-- How much of a way through a body still stands while an edge cuts into it, cell by cell. The measure is that of Integrity.strength: how
-- many paths there are from one end to the other of which no two share a cell. But that asks once, and this follows a cut: it keeps the
-- paths, looks for another way only when one of them is cut and too few are left, and only in the flesh of the two ends, for no way from
-- the head to the hips gains anything in an arm. So a light cut costs a few searches instead of dozens. Pure.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Work = require(script.Parent.Work)

type Grid = VoxelGrid.VoxelGrid
export type Path = { number } -- cells from the one end to the other, the first and the last in the ends themselves
export type Way = {
	place: buffer, -- of every cell: 0 no part of it, 1 between the ends, 2 at its beginning, 3 at its end
	far: buffer, -- how many steps every cell is from the end: a search goes there straight if it can
	rim: { number }, -- the cells at the beginning from which a way leads on
	paths: { Path }, -- as many as the undamaged way has room for
}

local WEAK, PLATE = VoxelGrid.WEAK, VoxelGrid.PLATE
local BETWEEN, FIRST, LAST = 1, 2, 3
local NEVER = 65535

local Holding = {}

-- What a search writes on, one for each size of grid. State of the search: 2*cell = coming to a cell that carries a path, 2*cell+1 =
-- leaving a cell.
type Slate = { used: buffer, next: buffer, before: buffer, seen: buffer, parent: buffer, stack: { number }, round: number }
local slates: { [number]: Slate } = {}

local function slateOf(cells: number): Slate
	local s = slates[cells]
	if not s then
		s = {
			used = buffer.create(cells), next = buffer.create(cells * 4), before = buffer.create(cells * 4),
			seen = buffer.create(cells * 8), parent = buffer.create(cells * 8), stack = table.create(256, 0), round = 0,
		}
		slates[cells] = s
	end
	buffer.fill(s.used, 0, 0)
	return s
end

local function lay(s: Slate, path: Path)
	for i = 2, #path - 1 do
		local idx = path[i]
		buffer.writeu8(s.used, idx, 1)
		buffer.writeu32(s.before, idx * 4, path[i - 1])
		buffer.writeu32(s.next, idx * 4, path[i + 1])
	end
end

-- Takes away the path that goes through this cell. false: it was none, only a ring that leading paths another way has left behind.
local function lift(s: Slate, way: Way, cell: number): boolean
	buffer.writeu8(s.used, cell, 0)
	for _, list in { s.before, s.next } do
		local idx = buffer.readu32(list, cell * 4)
		while buffer.readu8(way.place, idx) == BETWEEN do
			if buffer.readu8(s.used, idx) == 0 then
				return false
			end
			buffer.writeu8(s.used, idx, 0)
			idx = buffer.readu32(list, idx * 4)
		end
	end
	return true
end

-- One more path beside those laid, which may be led another way for it. turn: of every cell the edge cuts, the how-manieth it is (0:
-- none); those up to `gone` are cut already.
local function search(s: Slate, way: Way, grid: Grid, turn: buffer?, gone: number): boolean
	local state, mark, offsets = grid.state, grid.mark, grid.offsets
	local place, far = way.place, way.far
	local used, seen, parent, stack = s.used, s.seen, s.parent, s.stack
	s.round += 1
	local round, top, looked = s.round, 0, 0
	for _, idx in way.rim do
		local cut = if turn then buffer.readu16(turn, idx * 2) else 0
		if buffer.readu8(state, idx) == 1 and (cut == 0 or cut > gone) then
			top += 1
			stack[top] = idx * 2 + 1
		end
	end
	Work.searches += 1
	while top > 0 do
		local at = stack[top]
		top -= 1
		looked += 1
		local idx = at // 2
		if at % 2 == 0 then -- it carries a path: push that one back to where it came from
			local p = buffer.readu32(s.before, idx * 4)
			if buffer.readu8(place, p) == BETWEEN and buffer.readu32(seen, p * 8 + 4) ~= round then
				buffer.writeu32(seen, p * 8 + 4, round)
				buffer.writeu32(parent, p * 8 + 4, at)
				top += 1
				stack[top] = p * 2 + 1
			end
			continue
		end
		if buffer.readu8(place, idx) == BETWEEN and buffer.readu8(used, idx) == 1 and buffer.readu32(seen, idx * 8) ~= round then
			buffer.writeu32(seen, idx * 8, round)
			buffer.writeu32(parent, idx * 8, at)
			top += 1
			stack[top] = idx * 2
		end
		local here, n1, n2, n3 = buffer.readu16(far, idx * 2), -1, -1, -1 -- those nearer to the end come last, so they are looked at first
		for i = 1, 6 do
			local n = idx + offsets[i]
			local kind = buffer.readu8(place, n)
			if kind == 0 or kind == FIRST or buffer.readu8(state, n) ~= 1 then
				continue
			end
			local cut = if turn then buffer.readu16(turn, n * 2) else 0
			if cut > 0 and cut <= gone then
				continue
			elseif kind == LAST then
				-- Found: lay it from its beginning, and let go of the cells that it has taken out of another path.
				Work.flow += looked
				local steps: { number } = { at }
				while buffer.readu8(place, steps[#steps] // 2) ~= FIRST do
					table.insert(steps, buffer.readu32(parent, steps[#steps] * 4))
				end
				for k = #steps, 1, -1 do
					local from, to = steps[k], if k > 1 then steps[k - 1] else n * 2
					local a, b = from // 2, to // 2
					if from % 2 == 0 then
						continue
					elseif a == b then
						buffer.writeu8(used, a, 0)
						continue
					end
					if buffer.readu8(place, a) == BETWEEN then
						buffer.writeu32(s.next, a * 4, b)
					end
					if k > 1 then
						buffer.writeu32(s.before, b * 4, a)
						buffer.writeu8(used, b, 1)
					end
				end
				return true
			elseif buffer.readu8(mark, n) >= WEAK then
				continue
			end
			local to = n * 2 + (if buffer.readu8(used, n) == 1 then 0 else 1)
			if buffer.readu32(seen, to * 4) == round then
				continue
			end
			buffer.writeu32(seen, to * 4, round)
			buffer.writeu32(parent, to * 4, at)
			if buffer.readu16(far, n * 2) < here then
				if n1 < 0 then n1 = to elseif n2 < 0 then n2 = to else n3 = to end
			else
				top += 1
				stack[top] = to
			end
		end
		if n1 >= 0 then
			top += 1
			stack[top] = n1
		end
		if n2 >= 0 then
			top += 1
			stack[top] = n2
		end
		if n3 >= 0 then
			top += 1
			stack[top] = n3
		end
	end
	Work.flow += looked
	return false
end

-- The paths as they lie now.
local function read(s: Slate, way: Way, offsets: { number }): { Path }
	local list: { Path } = {}
	for _, idx in way.rim do
		for i = 1, 6 do
			local n = idx + offsets[i]
			if buffer.readu8(way.place, n) == BETWEEN and buffer.readu8(s.used, n) == 1 and buffer.readu32(s.before, n * 4) == idx then
				local path: Path = { idx }
				while buffer.readu8(way.place, n) == BETWEEN do
					table.insert(path, n)
					n = buffer.readu32(s.next, n * 4)
				end
				table.insert(path, n)
				table.insert(list, path)
			end
		end
	end
	return list
end

-- With which cut such a path breaks; 0: it is broken without any, NEVER: with none.
local function breaks(grid: Grid, path: Path, turn: buffer?): number
	local at = NEVER
	for n, idx in path do
		if buffer.readu8(grid.state, idx) ~= 1 or (n > 1 and n < #path and buffer.readu8(grid.mark, idx) >= WEAK) then
			return 0
		end
		local cut = if turn then buffer.readu16(turn, idx * 2) else 0
		at = if cut > 0 then math.min(at, cut) else at
	end
	return at
end

-- The way between two sets of cells of an undamaged body.
function Holding.new(grid: Grid, from: { number }, to: { number }): Way
	local place, far = buffer.create(grid.cells), buffer.create(grid.cells * 2)
	local regions: { [number]: boolean } = {}
	for _, list in { from, to } do
		for _, idx in list do
			regions[buffer.readu8(grid.region, idx)] = true
		end
	end
	for _, idx in grid:occupied() do
		local region = buffer.readu8(grid.region, idx)
		buffer.writeu8(place, idx, if region < PLATE and regions[region] then BETWEEN else 0)
		buffer.writeu16(far, idx * 2, NEVER)
	end
	for _, idx in from do
		buffer.writeu8(place, idx, FIRST)
	end
	local queue = table.clone(to)
	for _, idx in to do
		buffer.writeu8(place, idx, LAST)
		buffer.writeu16(far, idx * 2, 0)
	end
	local head = 1
	while head <= #queue do
		local idx = queue[head]
		head += 1
		for _, off in grid.offsets do
			local n = idx + off
			if buffer.readu8(place, n) == BETWEEN and buffer.readu16(far, n * 2) == NEVER then
				buffer.writeu16(far, n * 2, buffer.readu16(far, idx * 2) + 1)
				table.insert(queue, n)
			end
		end
	end
	local rim: { number } = {}
	for _, idx in from do
		for _, off in grid.offsets do
			local kind = buffer.readu8(place, idx + off)
			if kind == BETWEEN then
				table.insert(rim, idx)
				break
			end
		end
	end
	local way: Way = { place = place, far = far, rim = rim, paths = {} }
	local s = slateOf(grid.cells)
	while search(s, way, grid, nil, 0) do
	end
	way.paths = read(s, way, grid.offsets)
	return way
end

-- Are there still `want` paths? known: paths found before, to go on from. Also returns what there is to go on from next time.
function Holding.stands(way: Way, grid: Grid, known: { Path }, want: number): (boolean, { Path })
	local bear: { Path } = {}
	for _, path in known do
		if breaks(grid, path, nil) > 0 then
			table.insert(bear, path)
		end
	end
	if #bear >= want then
		return true, known
	end
	local s, flow = slateOf(grid.cells), #bear
	for _, path in bear do
		lay(s, path)
	end
	while flow < want and search(s, way, grid, nil, 0) do
		flow += 1
	end
	return flow >= want, read(s, way, grid.offsets)
end

-- An edge cuts the cells `met` one after the other; turn: the how-manieth of them each cell is, 0 for the others. With which one there are
-- fewer than `want` paths left, when there are that many before; nil: with none of them. Also what to go on from next time.
function Holding.falls(way: Way, grid: Grid, known: { Path }, met: { number }, turn: buffer, want: number): (number?, { Path })
	local lasting: { Path } = {} -- no cut touches them
	for _, path in known do
		if breaks(grid, path, turn) == NEVER then
			table.insert(lasting, path)
		end
	end
	if #lasting >= want then
		return nil, known
	end
	local s, flow = slateOf(grid.cells), #lasting
	for _, path in lasting do
		lay(s, path)
	end
	while flow < want and search(s, way, grid, turn, #met) do
		flow += 1
	end
	if flow >= want then
		return nil, read(s, way, grid.offsets)
	end
	-- Too few in the end. So the cuts one by one, with ways that are still there for a while.
	local gone = 0
	while true do
		while flow < want do
			if not search(s, way, grid, turn, gone) then
				return math.max(gone, 1), known
			end
			flow += 1
		end
		repeat
			gone += 1
		until gone > #met or buffer.readu8(s.used, met[gone]) == 1 or buffer.readu8(way.place, met[gone]) >= FIRST
		if gone > #met then
			return nil, known
		elseif buffer.readu8(s.used, met[gone]) == 1 then
			flow -= if lift(s, way, met[gone]) then 1 else 0
		else -- a cell of the ends: every path that begins or ends there
			for _, off in grid.offsets do
				local n = met[gone] + off
				if buffer.readu8(way.place, n) == BETWEEN and buffer.readu8(s.used, n) == 1
					and (buffer.readu32(s.before, n * 4) == met[gone] or buffer.readu32(s.next, n * 4) == met[gone]) then
					flow -= if lift(s, way, n) then 1 else 0
				end
			end
		end
	end
end

return Holding
