--!strict
--!native
--!optimize 2
-- Structural connectivity over occupied cells. Adjacency is face-only (6-neighbour) everywhere.
-- Always a full-grid pass: this is the correctness baseline.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Work = require(script.Parent.Work)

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
	local region = grid.region
	local labels = buffer.create(grid.cells * 2)
	local components: { Component } = {}
	local offsets = grid.offsets
	local o1, o2, o3, o4, o5, o6 = table.unpack(offsets)
	local px, py, last = grid.px, grid.py, grid.cells - 1
	local left = grid.count -- without a label yet
	local todo = buffer.create(grid.cells) -- 1: occupied and without a label yet
	buffer.copy(todo, 0, grid.state)

	for seed = 0, last do
		if left == 0 then
			break
		elseif seed % 4 == 0 and seed + 3 <= last and buffer.readu32(todo, seed) == 0 then
			continue -- four cells of air
		end
		if buffer.readu8(todo, seed) == 1 then
			local label = #components + 1
			assert(label <= 65535, "too many components")
			local cells = { seed }
			local regions = table.create(VoxelGrid.RegionCount, 0)
			local grounded = false
			local own = if apart then buffer.readu8(region, seed) else 0
			local loose = apart ~= nil and apart[own] == true
			buffer.writeu8(todo, seed, 0)
			local head, tail = 1, 1
			while head <= tail do
				local idx = cells[head]
				head += 1
				buffer.writeu16(labels, idx * 2, label)
				local r = buffer.readu8(region, idx)
				if r > 0 then
					regions[r] = (regions[r] or 0) + 1 -- creatures may define more regions than the humanoid's six
				end
				if not grounded and (idx // px) % py == 1 then
					grounded = true
				end
				if apart then
					for i = 1, 6 do
						local n = idx + offsets[i]
						if buffer.readu8(todo, n) == 1 then
							local other = buffer.readu8(region, n)
							if other ~= own and (loose or apart[other]) then
								continue
							end
							buffer.writeu8(todo, n, 0)
							tail += 1
							cells[tail] = n
						end
					end
					continue
				end
				-- Written out, because every cut goes through here with the whole body.
				if buffer.readu8(todo, idx + o1) == 1 then
					buffer.writeu8(todo, idx + o1, 0)
					tail += 1
					cells[tail] = idx + o1
				end
				if buffer.readu8(todo, idx + o2) == 1 then
					buffer.writeu8(todo, idx + o2, 0)
					tail += 1
					cells[tail] = idx + o2
				end
				if buffer.readu8(todo, idx + o3) == 1 then
					buffer.writeu8(todo, idx + o3, 0)
					tail += 1
					cells[tail] = idx + o3
				end
				if buffer.readu8(todo, idx + o4) == 1 then
					buffer.writeu8(todo, idx + o4, 0)
					tail += 1
					cells[tail] = idx + o4
				end
				if buffer.readu8(todo, idx + o5) == 1 then
					buffer.writeu8(todo, idx + o5, 0)
					tail += 1
					cells[tail] = idx + o5
				end
				if buffer.readu8(todo, idx + o6) == 1 then
					buffer.writeu8(todo, idx + o6, 0)
					tail += 1
					cells[tail] = idx + o6
				end
			end
			Work.label += tail
			left -= tail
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

-- The same as worstBridge, by looking at every voxel of the component (articulation points, Tarjan, iterative). For
-- bodies that are mostly thin bridges, and the measure for worstBridge in the tests.
function Connectivity.worstBridgeInFull(grid: VoxelGrid.VoxelGrid, component: Component, limit: number, labels: buffer?): (number?, number)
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

-- Which faces of a voxel hold on to each other around it, by the voxels next to its edges: a bit mask of the faces that
-- hang together with the first one, and the mask of all faces with a neighbour. Equal: nothing can part here.
local function around(inside: buffer, v: number, offsets: { number }): (number, number)
	local faces = 0
	for i = 1, 6 do
		if buffer.readu8(inside, v + offsets[i]) == 1 then
			faces += bit32.lshift(1, i - 1)
		end
	end
	if faces == 0 then
		return 0, 0
	end
	local joined = bit32.band(faces, -faces)
	local todo = joined
	while todo ~= 0 and joined ~= faces do
		local i = bit32.countrz(todo) + 1
		todo = bit32.band(todo, todo - 1)
		local axis = (i - 1) // 2
		for k = 1, 6 do
			local bit = bit32.lshift(1, k - 1)
			if (k - 1) // 2 ~= axis and bit32.band(faces, bit) ~= 0 and bit32.band(joined, bit) == 0
				and buffer.readu8(inside, v + offsets[i] + offsets[k]) == 1 then
				joined += bit
				todo += bit
			end
		end
	end
	return joined, faces
end

-- Finds single voxels whose loss would split a component.
-- load = voxels on every side except the largest, i.e. what that voxel is holding.
-- Returns the voxel that should break (nil if none holds more than limit) and the highest load found.
-- The voxels where a bridge meets solid material are such voxels too, and carry slightly more load,
-- so the break is placed at the thinnest overloaded voxel (fewest neighbours), not the most loaded one.
-- labels: needed when components lie against each other, see `apart`.
--
-- Nearly every voxel is ruled out by its surroundings. From the sides of the others the material is followed outwards in
-- turns, until the sides meet (it holds nothing) or all but one have come to an end (that is what it holds).
-- only: the voxels of the component that thin() names, if the caller has them. For those the way on which the sides met is
-- kept in the grid: as long as all of it is there, nothing has to be searched.
-- state: the grid's, less what is about to leave it.
function Connectivity.worstBridge(grid: VoxelGrid.VoxelGrid, component: Component, limit: number, labels: buffer?, only: { number }?, state: buffer?): (number?, number)
	local total, offsets = component.count, grid.offsets
	if total < 3 then
		return nil, 0
	end
	local inside = state or grid.state
	if labels then
		inside = buffer.create(grid.cells)
		for _, idx in component.cells do
			buffer.writeu8(inside, idx, 1)
		end
	end
	local seen: buffer? = nil -- 8 * round + side
	local round, work = 0, 0
	local best: number? = nil
	local bestLoad, bestNeighbours, maxLoad = 0, 7, 0
	local ways = if only then grid.thin else nil
	for _, v in only or component.cells do
		local way = if ways then ways[v] else nil
		if way and #way > 0 then
			local open = true
			for _, idx in way do
				if buffer.readu8(inside, idx) ~= 1 then
					open = false
					break
				end
			end
			if open then
				continue
			end
		end
		local joined, faces = around(inside, v, offsets)
		if joined == faces then
			continue
		end
		local marks = seen or buffer.create(grid.cells * 4)
		seen = marks
		round += 1
		local base = round * 8
		buffer.writeu32(marks, v * 4, base + 7)
		-- One side per face to begin with; `owner` says which of them have met.
		local queues: { { number } }, heads: { number }, owner: { number } = {}, {}, {}
		local before: { { number } } = {} -- where in its queue the cell is from which this one was reached; 0 = start
		local detour: { number } = {}
		for i = 1, 6 do
			if bit32.band(faces, bit32.lshift(1, i - 1)) ~= 0 then
				local side = #queues + 1
				queues[side], heads[side], owner[side], before[side] = { v + offsets[i] }, 1, side, { 0 }
				buffer.writeu32(marks, (v + offsets[i]) * 4, base + side - 1)
			end
		end
		local sides, open = #queues, #queues -- not yet met, and of those the ones that go on
		while sides > 1 and open > 1 do
			for side, queue in queues do
				local head = heads[side]
				local idx = queue[head]
				if not idx then
					continue
				end
				heads[side] = head + 1
				work += 1
				for i = 1, 6 do
					local n = idx + offsets[i]
					if buffer.readu8(inside, n) == 1 then
						local mark = buffer.readu32(marks, n * 4)
						if mark < base then
							buffer.writeu32(marks, n * 4, base + side - 1)
							table.insert(queue, n)
							table.insert(before[side], head)
						elseif mark < base + 7 then
							local met = mark - base + 1
							local a, b = owner[side], owner[met]
							if a ~= b then
								if ways then
									local at = head
									while at > 0 do
										table.insert(detour, queue[at])
										at = before[side][at]
									end
									at = table.find(queues[met], n) :: number
									while at > 0 do
										table.insert(detour, queues[met][at])
										at = before[met][at]
									end
								end
								for other, o in owner do
									owner[other] = if o == b then a else o
								end
								sides -= 1
							end
						end
					end
				end
			end
			if work > 4 * total then
				return Connectivity.worstBridgeInFull(grid, component, limit, labels)
			end
			open = 0
			local counted = 0
			for side, queue in queues do
				local bit = bit32.lshift(1, owner[side])
				if queue[heads[side]] and bit32.band(counted, bit) == 0 then
					counted += bit
					open += 1
				end
			end
		end
		if sides == 1 then
			if ways then
				ways[v] = detour
			end
			continue
		end
		-- All sides but one are known whole; the last one has the rest.
		local size: { number }, goesOn: number? = table.create(6, 0), nil
		for side, queue in queues do
			size[owner[side]] += #queue
			goesOn = if queue[heads[side]] then owner[side] else goesOn
		end
		local largest, sum = 0, 0
		for side, n in size do
			if side ~= goesOn then
				sum += n
				largest = math.max(largest, n)
			end
		end
		local load = total - 1 - math.max(largest, total - 1 - sum)
		maxLoad = math.max(maxLoad, load)
		if load > limit then
			local n = 0
			for i = 1, 6 do
				n += bit32.band(bit32.rshift(faces, i - 1), 1)
			end
			if n < bestNeighbours or (n == bestNeighbours and (load > bestLoad or (load == bestLoad and v < best :: number))) then
				best, bestLoad, bestNeighbours = v, load, n
			end
		end
	end
	Work.bridge += work + #(only or component.cells)
	return best, maxLoad
end

-- Cells whose neighbours do not hold on to each other around them: the only ones that can be a bridge. The grid keeps the
-- answer, and after a cut only the surroundings of the cells that went are looked at again.
-- without: cells that are about to leave the grid and count as gone already; state: the grid's, less those.
function Connectivity.thin(grid: VoxelGrid.VoxelGrid, without: { number }?, less: buffer?): { [number]: { number } }
	local state, offsets = less or grid.state, grid.offsets
	local known = grid.thin
	if not known then
		local list: { [number]: { number } } = {}
		for _, idx in grid:occupied() do
			local joined, faces = around(state, idx, offsets)
			if joined ~= faces then
				list[idx] = {}
			end
		end
		grid.thin = list
		table.clear(grid.changed)
		return list
	end
	if without then
		table.move(without, 1, #without, #grid.changed + 1, grid.changed)
	end
	if #grid.changed > 0 then
		local px, pz = offsets[3], offsets[5]
		local near = {
			1, -1, px, -px, pz, -pz, 1 + px, 1 - px, -1 + px, -1 - px, 1 + pz, 1 - pz, -1 + pz, -1 - pz, px + pz, px - pz, -px + pz, -px - pz,
		}
		local seen: { [number]: boolean } = {}
		for _, idx in grid.changed do
			known[idx] = nil
			for _, off in near do
				local n = idx + off
				if buffer.readu8(state, n) == 1 and not seen[n] then
					seen[n] = true
					local joined, faces = around(state, n, offsets)
					known[n] = if joined ~= faces then {} else nil :: any
				end
			end
		end
		table.clear(grid.changed)
	end
	return known
end

-- worstBridge over all components: the voxel that should break in the one that hangs by the thinnest thread, and its load.
-- apart: regions that have let go of the rest (see label) and leave the grid with this cut. They lie against the others, and are looked
-- at voxel by voxel; for the body it is as if they were gone.
function Connectivity.weakest(grid: VoxelGrid.VoxelGrid, found: Labels, limit: number, apart: { [number]: boolean }?): (number?, number)
	local worst: number?, worstLoad = nil, 0
	local thin: { [number]: { number } } = {}
	local loose: { [number]: boolean }, state: buffer? = {}, nil
	do
		local going: { number }? = nil
		if apart then
			local less, list = buffer.create(grid.cells), {}
			buffer.copy(less, 0, grid.state)
			for _, c in found.components do
				if apart[buffer.readu8(grid.region, c.cells[1])] then
					loose[c.label] = true
					for _, idx in c.cells do
						buffer.writeu8(less, idx, 0)
						table.insert(list, idx)
					end
				end
			end
			state, going = less, list
		end
		for idx in Connectivity.thin(grid, going, state) do
			local label = buffer.readu16(found.labels, idx * 2)
			local list = thin[label]
			if list then
				table.insert(list, idx)
			else
				thin[label] = { idx }
			end
		end
	end
	for _, c in found.components do
		local only = thin[c.label]
		if loose[c.label] or only then
			local idx, load = Connectivity.worstBridge(grid, c, limit, if loose[c.label] then found.labels else nil, only, state)
			if load > worstLoad then
				worst, worstLoad = idx, load
			end
		end
	end
	return worst, worstLoad
end

return Connectivity
