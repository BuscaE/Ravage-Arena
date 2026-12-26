--!strict
--!native
--!optimize 2
-- Where a body breaks when something bursts it. Pure: reads the grid, changes nothing, and the same grid, cell and number
-- always give the same chunks.
--
-- Cells spread over the body are the hearts of the chunks: close together near the blow, far apart away from it. From all of
-- them the chunks grow through the material at the same speed until they meet, so each one hangs together by itself.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Connectivity = require(script.Parent.Connectivity)

local NEAR = 0.15 -- share of the body's size: the lower, the smaller the chunks next to the blow against the others

local Shatter = {}

-- The occupied cells in at most `pieces` connected chunks, labelled as Connectivity.label does. at: the cell that was struck.
function Shatter.chunks(grid: VoxelGrid.VoxelGrid, at: number, pieces: number): Connectivity.Labels
	local all = grid:occupied()
	local px, py = grid.px, grid.py
	local labels = buffer.create(grid.cells * 2)
	local n = #all
	local want = math.min(pieces, n)
	local ax, ay, az = at % px, (at // px) % py, at // (px * py)
	local soft = (NEAR * math.sqrt(grid.sx ^ 2 + grid.sy ^ 2 + grid.sz ^ 2)) ^ 2
	local gap, ease = table.create(n, math.huge), table.create(n, 0) -- distance to the nearest heart; allowance for being far off
	local components: { Connectivity.Component } = {}
	local heart = at
	while #components < want do
		local label = #components + 1
		buffer.writeu16(labels, heart * 2, label)
		table.insert(components, { label = label, count = 1, cells = { heart }, regions = table.create(VoxelGrid.RegionCount, 0), grounded = false })
		local hx, hy, hz = heart % px, (heart // px) % py, heart // (px * py)
		local best, most = heart, 0
		for i, idx in all do
			local row = idx // px
			local x, y, z = idx - row * px, row % py, row // py
			if label == 1 then
				ease[i] = 1 / (soft + (x - ax) ^ 2 + (y - ay) ^ 2 + (z - az) ^ 2)
			end
			local d = (x - hx) ^ 2 + (y - hy) ^ 2 + (z - hz) ^ 2
			if d < gap[i] then
				gap[i] = d
			else
				d = gap[i]
			end
			local worth = d * ease[i]
			if worth > most then
				best, most = idx, worth
			end
		end
		if most == 0 then
			break
		end
		heart = best
	end

	local state, region, offsets = grid.state, grid.region, grid.offsets
	local from = table.create(#components, 1) -- first cell of the outermost layer
	local growing = true
	while growing do -- one layer of every chunk at a time
		growing = false
		for _, c in components do
			local cells, tail = c.cells, c.count
			for k = from[c.label], tail do
				local idx = cells[k]
				for i = 1, 6 do
					local m = idx + offsets[i]
					if buffer.readu8(state, m) == 1 and buffer.readu16(labels, m * 2) == 0 then
						buffer.writeu16(labels, m * 2, c.label)
						c.count += 1
						cells[c.count] = m
						growing = true
					end
				end
			end
			from[c.label] = tail + 1
		end
	end
	-- What no heart can reach (a grid in several parts) goes with the first chunk: the number stays bounded.
	for _, idx in all do
		if buffer.readu16(labels, idx * 2) == 0 then
			local c = components[1]
			buffer.writeu16(labels, idx * 2, c.label)
			c.count += 1
			c.cells[c.count] = idx
		end
	end
	for _, c in components do
		for _, idx in c.cells do
			local r = buffer.readu8(region, idx)
			if r > 0 then
				c.regions[r] = (c.regions[r] or 0) + 1
			end
			c.grounded = c.grounded or (idx // px) % py == 1
		end
	end
	return { labels = labels, components = components }
end

return Shatter
