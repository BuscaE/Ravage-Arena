--!strict
--!native
--!optimize 2
-- Which boxes cover a set of cells: each as long as it can be along x, then y, then z, over cells with the same key. Pure;
-- VoxelView makes parts of them, Rubble counts them beforehand.

local VoxelGrid = require(script.Parent.VoxelGrid)

export type Box = { idx: number, sx: number, sy: number, sz: number, count: number } -- idx: its lowest corner

local Boxes = {}

-- What boxes may merge over: palette entry and crack for a painted body, else the region. Up to 9 bits.
function Boxes.look(grid: VoxelGrid.VoxelGrid, idx: number): number
	local look = grid.look
	if not look then
		return buffer.readu8(grid.region, idx)
	end
	local mark = buffer.readu8(grid.mark, idx)
	return (if mark % 2 == 1 then look.flesh else buffer.readu8(grid.paint, idx)) + (if mark >= 2 then 256 else 0)
end

-- look + 512 * bone + 2^17 * plate, never 0. Boxes never span two bones, nor a plate and what it lies on: their cut surfaces
-- look the same, but a plate can fall off.
function Boxes.key(grid: VoxelGrid.VoxelGrid, idx: number): number
	local region = buffer.readu8(grid.region, idx)
	return Boxes.look(grid, idx) + 512 * buffer.readu8(grid.bone, idx) + (if region >= VoxelGrid.PLATE then 131072 * region else 0)
end

-- The size of the box that starts at a cell. todo: u32 keys, 0 where there is nothing or it is covered already.
function Boxes.grow(todo: buffer, px: number, pxy: number, idx: number, key: number): (number, number, number)
	local sx, sy, sz = 1, 1, 1
	while buffer.readu32(todo, (idx + sx) * 4) == key do
		sx += 1
	end
	local grow = true
	while grow do
		for i = 0, sx - 1 do
			if buffer.readu32(todo, (idx + i + px * sy) * 4) ~= key then grow = false; break end
		end
		if grow then sy += 1 end
	end
	grow = true
	while grow do
		for j = 0, sy - 1 do
			for i = 0, sx - 1 do
				if buffer.readu32(todo, (idx + i + px * j + pxy * sz) * 4) ~= key then grow = false; break end
			end
			if not grow then break end
		end
		if grow then sz += 1 end
	end
	return sx, sy, sz
end

-- list: every cell that has a key, ascending. keys is left as it is.
function Boxes.all(grid: VoxelGrid.VoxelGrid, keys: buffer, list: { number }): { Box }
	local todo = buffer.create(buffer.len(keys))
	buffer.copy(todo, 0, keys)
	local px, pxy = grid.px, grid.px * grid.py
	local out: { Box } = {}
	for _, idx in list do
		local key = buffer.readu32(todo, idx * 4)
		if key == 0 then
			continue
		end
		local sx, sy, sz = Boxes.grow(todo, px, pxy, idx, key)
		for k = 0, sz - 1 do
			for j = 0, sy - 1 do
				for i = 0, sx - 1 do
					buffer.writeu32(todo, (idx + i + px * j + pxy * k) * 4, 0)
				end
			end
		end
		table.insert(out, { idx = idx, sx = sx, sy = sy, sz = sz, count = sx * sy * sz })
	end
	return out
end

function Boxes.each(grid: VoxelGrid.VoxelGrid, box: Box, visit: (idx: number) -> ())
	local px, pxy = grid.px, grid.px * grid.py
	for k = 0, box.sz - 1 do
		for j = 0, box.sy - 1 do
			for i = 0, box.sx - 1 do
				visit(box.idx + i + px * j + pxy * k)
			end
		end
	end
end

return Boxes
