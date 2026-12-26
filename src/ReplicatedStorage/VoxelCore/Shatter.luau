--!strict
--!native
--!optimize 2
-- Where a body breaks when something bursts it. Pure: reads the grid, changes nothing, and the same grid, cell and number
-- always give the same chunks.
--
-- The body is taken as small blocks of BLOCK cells a side, each only as far as it hangs together inside itself. Some blocks
-- spread over the body are the hearts of the chunks: close together near the blow, far apart away from it. From all of them
-- the chunks grow block by block at the same speed until they meet, so each one hangs together by itself. Blocks, because
-- every step in a broken face costs a part: chunks grown voxel by voxel need twice as many.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Connectivity = require(script.Parent.Connectivity)

local BLOCK = 4
local NEAR = 0.15 -- share of the body's size: the lower, the smaller the chunks next to the blow against the others

type Block = { cells: { number }, x: number, y: number, z: number, gap: number, ease: number, chunk: number }

local Shatter = {}

-- The occupied cells in at most `pieces` connected chunks, labelled as Connectivity.label does. at: the cell that was struck.
function Shatter.chunks(grid: VoxelGrid.VoxelGrid, at: number, pieces: number): Connectivity.Labels
	local state, region, offsets = grid.state, grid.region, grid.offsets
	local px, py, pxy = grid.px, grid.py, grid.px * grid.py
	local ax, ay, az = at % px, (at // px) % py, at // pxy
	local soft = (NEAR * math.sqrt(grid.sx ^ 2 + grid.sy ^ 2 + grid.sz ^ 2)) ^ 2
	local all = grid:occupied()

	local blockOf = buffer.create(grid.cells * 2)
	local blocks: { Block } = {}
	for _, seed in all do
		if buffer.readu16(blockOf, seed * 2) > 0 then
			continue
		end
		local id = #blocks + 1
		local bx, by, bz = (seed % px - 1) // BLOCK, ((seed // px) % py - 1) // BLOCK, (seed // pxy - 1) // BLOCK
		local cells = { seed }
		buffer.writeu16(blockOf, seed * 2, id)
		local head, sx, sy, sz = 1, 0, 0, 0
		while head <= #cells do
			local idx = cells[head]
			head += 1
			sx += idx % px; sy += (idx // px) % py; sz += idx // pxy
			for i = 1, 6 do
				local n = idx + offsets[i]
				if buffer.readu8(state, n) == 1 and buffer.readu16(blockOf, n * 2) == 0
					and (n % px - 1) // BLOCK == bx and ((n // px) % py - 1) // BLOCK == by and (n // pxy - 1) // BLOCK == bz then
					buffer.writeu16(blockOf, n * 2, id)
					table.insert(cells, n)
				end
			end
		end
		local x, y, z = sx / #cells, sy / #cells, sz / #cells
		blocks[id] = {
			cells = cells, x = x, y = y, z = z, gap = math.huge, chunk = 0,
			ease = 1 / (soft + (x - ax) ^ 2 + (y - ay) ^ 2 + (z - az) ^ 2),
		}
	end

	local chunks: { { Block } } = {}
	local heart = blocks[buffer.readu16(blockOf, at * 2)]
	while #chunks < math.min(pieces, #blocks) do
		table.insert(chunks, { heart })
		heart.chunk = #chunks
		local best, most = heart, 0
		for _, b in blocks do
			b.gap = math.min(b.gap, (b.x - heart.x) ^ 2 + (b.y - heart.y) ^ 2 + (b.z - heart.z) ^ 2)
			if b.chunk == 0 and b.gap * b.ease > most then
				best, most = b, b.gap * b.ease
			end
		end
		if best == heart then
			break
		end
		heart = best
	end

	local from, growing = table.create(#chunks, 1), true -- first block of the outermost layer
	while growing do -- one layer of every chunk at a time
		growing = false
		for label, chunk in chunks do
			local last = #chunk
			for k = from[label], last do
				for _, idx in chunk[k].cells do
					for i = 1, 6 do
						local id = buffer.readu16(blockOf, (idx + offsets[i]) * 2)
						if id > 0 and blocks[id].chunk == 0 then
							blocks[id].chunk = label
							table.insert(chunk, blocks[id])
							growing = true
						end
					end
				end
			end
			from[label] = last + 1
		end
	end
	for _, b in blocks do -- what no heart can reach (a grid in several parts) goes with the first: the number stays bounded
		if b.chunk == 0 then
			b.chunk = 1
			table.insert(chunks[1], b)
		end
	end

	local labels = buffer.create(grid.cells * 2)
	local components: { Connectivity.Component } = {}
	for label, chunk in chunks do
		local cells: { number }, regions = {}, table.create(VoxelGrid.RegionCount, 0)
		local grounded = false
		for _, b in chunk do
			for _, idx in b.cells do
				table.insert(cells, idx)
				buffer.writeu16(labels, idx * 2, label)
				local r = buffer.readu8(region, idx)
				if r > 0 then
					regions[r] = (regions[r] or 0) + 1
				end
				grounded = grounded or (idx // px) % py == 1
			end
		end
		components[label] = { label = label, count = #cells, cells = cells, regions = regions, grounded = grounded }
	end
	return { labels = labels, components = components }
end

return Shatter
