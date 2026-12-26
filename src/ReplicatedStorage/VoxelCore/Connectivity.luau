--!strict
--!native
--!optimize 2
-- Structural connectivity over occupied cells. Adjacency is face-only (6-neighbour) everywhere.
-- Always a full-grid pass: this is the correctness baseline.

local VoxelGrid = require(script.Parent.VoxelGrid)

export type Component = {
	label: number,
	count: number,
	cells: { number }, -- cells[1] is the lowest index, a deterministic representative
	regions: { number }, -- voxel count per region, diagnostic and root selection only
	grounded: boolean, -- contains a voxel in the grid's bottom layer
}
export type Labels = { labels: buffer, components: { Component } }

local Connectivity = {}

-- apart: regions that have let go of the rest. Their cells still hold on to each other, but to nothing else.
function Connectivity.label(grid: VoxelGrid.VoxelGrid, apart: { [number]: boolean }?): Labels
	local state, region = grid.state, grid.region
	local labels = buffer.create(grid.cells * 2)
	local components: { Component } = {}
	local offsets = grid.offsets
	local px, py = grid.px, grid.py

	for seed = 0, grid.cells - 1 do
		if buffer.readu8(state, seed) == 1 and buffer.readu16(labels, seed * 2) == 0 then
			local label = #components + 1
			assert(label <= 65535, "too many components")
			local cells = { seed }
			local regions = table.create(VoxelGrid.RegionCount, 0)
			local grounded = false
			local own = if apart then buffer.readu8(region, seed) else 0
			local loose = apart ~= nil and apart[own] == true
			buffer.writeu16(labels, seed * 2, label)
			local head, tail = 1, 1
			while head <= tail do
				local idx = cells[head]
				head += 1
				local r = buffer.readu8(region, idx)
				if r > 0 then
					regions[r] = (regions[r] or 0) + 1 -- creatures may define more regions than the humanoid's six
				end
				if (idx // px) % py == 1 then
					grounded = true
				end
				for i = 1, 6 do
					local n = idx + offsets[i]
					if buffer.readu8(state, n) == 1 and buffer.readu16(labels, n * 2) == 0 then
						if apart then
							local other = buffer.readu8(region, n)
							if other ~= own and (loose or apart[other]) then
								continue
							end
						end
						buffer.writeu16(labels, n * 2, label)
						tail += 1
						cells[tail] = n
					end
				end
			end
			table.insert(components, { label = label, count = tail, cells = cells, regions = regions, grounded = grounded })
		end
	end
	return { labels = labels, components = components }
end

-- Which component stays "the body": most voxels of the core region, then size, then lowest index. Without a core region:
-- size only. This picks who keeps the body's identity; it does not decide what separates.
function Connectivity.body(components: { Component }, core: number?): Component?
	local best = components[1]
	for _, c in components do
		local a, b = if core then c.regions[core] or 0 else 0, if core then best.regions[core] or 0 else 0
		if a > b or (a == b and c.count > best.count) then
			best = c
		end
	end
	return best
end

-- Finds single voxels whose loss would split a component (articulation points, Tarjan, iterative).
-- load = voxels on every side except the largest, i.e. what that voxel is holding.
-- Returns the voxel that should break (nil if none holds more than limit) and the highest load found.
-- The voxels where a bridge meets solid material are articulation points too, and carry slightly more load,
-- so the break is placed at the thinnest overloaded voxel (fewest neighbours), not the most loaded one.
-- labels: needed when components lie against each other, see `apart`.
function Connectivity.worstBridge(grid: VoxelGrid.VoxelGrid, component: Component, limit: number, labels: buffer?): (number?, number)
	local total = component.count
	if total < 3 then
		return nil, 0
	end
	local state = grid.state
	local own = component.label
	local offsets = grid.offsets
	local bytes = grid.cells * 4
	local disc, low, size = buffer.create(bytes), buffer.create(bytes), buffer.create(bytes)
	local cutSum, cutMax = buffer.create(bytes), buffer.create(bytes)
	local nextDir = buffer.create(grid.cells)
	local start = component.cells[1]
	local stack = { start }
	local sp, clock = 1, 1
	buffer.writeu32(disc, start * 4, 1)
	buffer.writeu32(low, start * 4, 1)
	buffer.writeu32(size, start * 4, 1)

	while sp > 0 do
		local v = stack[sp]
		local dir = buffer.readu8(nextDir, v)
		if dir < 6 then
			buffer.writeu8(nextDir, v, dir + 1)
			local w = v + offsets[dir + 1]
			if buffer.readu8(state, w) == 1 and (not labels or buffer.readu16(labels, w * 2) == own) then
				local dw = buffer.readu32(disc, w * 4)
				if dw == 0 then
					clock += 1
					buffer.writeu32(disc, w * 4, clock)
					buffer.writeu32(low, w * 4, clock)
					buffer.writeu32(size, w * 4, 1)
					sp += 1
					stack[sp] = w
				elseif (sp == 1 or w ~= stack[sp - 1]) and dw < buffer.readu32(low, v * 4) then
					buffer.writeu32(low, v * 4, dw)
				end
			end
		else
			sp -= 1
			if sp > 0 then
				local p = stack[sp]
				local lv, sv = buffer.readu32(low, v * 4), buffer.readu32(size, v * 4)
				if lv < buffer.readu32(low, p * 4) then
					buffer.writeu32(low, p * 4, lv)
				end
				buffer.writeu32(size, p * 4, buffer.readu32(size, p * 4) + sv)
				if lv >= buffer.readu32(disc, p * 4) then
					buffer.writeu32(cutSum, p * 4, buffer.readu32(cutSum, p * 4) + sv)
					if sv > buffer.readu32(cutMax, p * 4) then
						buffer.writeu32(cutMax, p * 4, sv)
					end
				end
			end
		end
	end

	local best: number? = nil
	local bestLoad, bestNeighbours, maxLoad = 0, 7, 0
	for _, idx in component.cells do
		local cut = buffer.readu32(cutSum, idx * 4)
		if cut > 0 then
			local rest = total - 1 - cut
			local load = total - 1 - math.max(rest, buffer.readu32(cutMax, idx * 4))
			maxLoad = math.max(maxLoad, load)
			if load > limit then
				local n = 0
				for i = 1, 6 do
					local w = idx + offsets[i]
					n += if buffer.readu8(state, w) == 1 and (not labels or buffer.readu16(labels, w * 2) == own) then 1 else 0
				end
				if n < bestNeighbours or (n == bestNeighbours and (load > bestLoad or (load == bestLoad and idx < best :: number))) then
					best, bestLoad, bestNeighbours = idx, load, n
				end
			end
		end
	end
	return best, maxLoad
end

return Connectivity
