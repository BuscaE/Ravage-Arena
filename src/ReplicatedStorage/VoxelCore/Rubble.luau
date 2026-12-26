--!strict
--!native
--!optimize 2
-- Keeps what a burst leaves behind within a number of parts. Every box of a chunk is a part and a weld that the engine sends
-- to everybody, and most of them are specks: more than half hold fewer than six cells.
--
-- First specks of colour are painted over: a patch takes the look of what it touches most, the smallest patches first. That
-- costs no volume. If it is not enough, the smallest boxes break off, until the number holds; every chunk keeps its largest
-- one and stays in one piece. A burst that is cheap already is left as it is.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Boxes = require(script.Parent.Boxes)

export type Outcome = {
	parts: number, -- boxes that are left
	shed: { number }, -- cells that broke off, ascending: the caller takes them away
	painted: { number }, -- cells that look different now, ascending
}

local LOOK, LABEL = 512, 2 ^ 25 -- a key is look + 512 * (bone + 256 * plate) + 2^25 * chunk
local PATCHES = { 2, 5, 12, 30, 80, 400, math.huge } -- cells: specks go before anything larger
local WORTH = 1.2 -- boxes that a painted patch saves, about; only decides when to count again

-- Cells of one look that hang together, and how many faces they share with other patches of the same chunk, bone and plate.
type Patch = { key: number, cells: { number }, size: number, touch: { [Patch]: number }, into: Patch? }

local Rubble = {}

local function patchesOf(grid: VoxelGrid.VoxelGrid, keys: buffer, all: { number }): { Patch }
	local offsets = grid.offsets
	local of: { [number]: Patch } = {}
	local patches: { Patch } = {}
	for _, seed in all do
		if of[seed] then
			continue
		end
		local key, cells, head = buffer.readu32(keys, seed * 4), { seed }, 1
		local patch: Patch = { key = key, cells = cells, size = 0, touch = {}, into = nil }
		of[seed] = patch
		while head <= #cells do
			local idx = cells[head]
			head += 1
			for i = 1, 6 do
				local n = idx + offsets[i]
				local other = buffer.readu32(keys, n * 4)
				if other == key then
					if not of[n] then
						of[n] = patch
						table.insert(cells, n)
					end
				elseif other // LOOK == key // LOOK and of[n] then -- the second of the two enters the contact for both
					local q = of[n]
					local faces = (patch.touch[q] or 0) + 1
					patch.touch[q], q.touch[patch] = faces, faces
				end
			end
		end
		patch.size = #cells
		table.insert(patches, patch)
	end
	return patches
end

-- p becomes part of q.
local function unite(p: Patch, q: Patch)
	p.into = q
	q.size += p.size
	q.touch[p] = nil
	for r, faces in p.touch do
		r.touch[p] = nil
		if r ~= q then
			local sum = (q.touch[r] or 0) + faces
			q.touch[r], r.touch[q] = sum, sum
		end
	end
	p.touch = {}
end

local function rootOf(p: Patch): Patch
	while p.into do
		p = p.into
	end
	return p
end

-- Paints patches over, the smallest first, until the boxes are few enough. Returns the boxes; `from` gets the cell whose look
-- a cell takes.
local function paintOver(grid: VoxelGrid.VoxelGrid, keys: buffer, all: { number }, before: { Boxes.Box }, budget: number, from: { [number]: number }): { Boxes.Box }
	local boxes = before
	local patches = patchesOf(grid, keys, all)
	local united = 0 -- since the last count
	local function count()
		for _, p in patches do
			if p.into then
				local root = rootOf(p)
				for _, idx in p.cells do
					buffer.writeu32(keys, idx * 4, root.key)
					from[idx] = root.cells[1]
				end
			end
		end
		boxes, united = Boxes.all(grid, keys, all), 0
	end
	for _, most in PATCHES do
		local small: { Patch } = {}
		for _, p in patches do
			if not p.into and p.size <= most and next(p.touch) then
				table.insert(small, p)
			end
		end
		table.sort(small, function(a: Patch, b: Patch): boolean
			return a.size < b.size or (a.size == b.size and a.cells[1] < b.cells[1])
		end)
		for _, p in small do
			if p.into or p.size > most then
				continue
			end
			local best: Patch?, contact = nil, 0
			for q, faces in p.touch do
				if faces > contact or (faces == contact and best and q.cells[1] < best.cells[1]) then
					best, contact = q, faces
				end
			end
			if not best then
				continue
			end
			unite(p, best)
			united += 1
			local same: { Patch } = {} -- what looks like it and touched only the patch between them
			for r in best.touch do
				if r.key == best.key then
					table.insert(same, r)
				end
			end
			for _, r in same do
				unite(r, best)
			end
			if united * WORTH >= #boxes - budget then
				count()
				if #boxes <= budget then
					return boxes
				end
			end
		end
	end
	if united > 0 then
		count()
	end
	return boxes
end

-- labels: chunk of every cell, u16, 1 to 127. all: the occupied cells, ascending. Changes paint and mark of what it paints.
function Rubble.settle(grid: VoxelGrid.VoxelGrid, labels: buffer, all: { number }, budget: number): Outcome
	local offsets = grid.offsets
	local keys = buffer.create(grid.cells * 4)
	for _, idx in all do
		buffer.writeu32(keys, idx * 4, Boxes.key(grid, idx) + LABEL * buffer.readu16(labels, idx * 2))
	end
	local boxes = Boxes.all(grid, keys, all)
	local from: { [number]: number } = {}
	if #boxes > budget and grid.look then
		boxes = paintOver(grid, keys, all, boxes, budget, from)
	end
	local painted: { number } = {}
	local paint, mark = buffer.create(#all), buffer.create(#all) -- read all before the first is written
	for i, idx in all do
		local source = from[idx] or idx
		buffer.writeu8(paint, i - 1, buffer.readu8(grid.paint, source))
		buffer.writeu8(mark, i - 1, buffer.readu8(grid.mark, source))
	end
	for i, idx in all do
		if from[idx] then
			buffer.writeu8(grid.paint, idx, buffer.readu8(paint, i - 1))
			buffer.writeu8(grid.mark, idx, buffer.readu8(mark, i - 1))
			table.insert(painted, idx)
		end
	end

	-- Break off.
	local shed: { number } = {}
	if #boxes > budget then
		local gone = buffer.create(grid.cells)
		local largest: { [number]: Boxes.Box } = {}
		for _, b in boxes do
			local label = buffer.readu16(labels, b.idx * 2)
			local top = largest[label]
			if not top or b.count > top.count then
				largest[label] = b
			end
		end
		local small: { Boxes.Box } = {}
		for _, b in boxes do
			if largest[buffer.readu16(labels, b.idx * 2)] ~= b then
				table.insert(small, b)
			end
		end
		table.sort(small, function(a: Boxes.Box, b: Boxes.Box): boolean
			return a.count < b.count or (a.count == b.count and a.idx < b.idx)
		end)
		for i = 1, math.min(#boxes - budget, #small) do
			Boxes.each(grid, small[i], function(idx: number)
				buffer.writeu8(gone, idx, 1)
			end)
		end
		-- What no longer hangs on the largest box of its chunk goes too.
		local held = buffer.create(grid.cells)
		for _, b in largest do
			local cells, head = { b.idx }, 1
			buffer.writeu8(held, b.idx, 1)
			local label = buffer.readu16(labels, b.idx * 2)
			while head <= #cells do
				local idx = cells[head]
				head += 1
				for i = 1, 6 do
					local n = idx + offsets[i]
					if buffer.readu16(labels, n * 2) == label and buffer.readu8(gone, n) == 0 and buffer.readu8(held, n) == 0 then
						buffer.writeu8(held, n, 1)
						table.insert(cells, n)
					end
				end
			end
		end
		local left: { number } = {}
		for _, idx in all do
			if buffer.readu8(held, idx) == 1 then
				table.insert(left, idx)
			else
				table.insert(shed, idx)
				buffer.writeu32(keys, idx * 4, 0)
			end
		end
		boxes = Boxes.all(grid, keys, left)
	end
	return { parts = #boxes, shed = shed, painted = painted }
end

return Rubble
