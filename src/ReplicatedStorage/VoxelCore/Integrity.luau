--!strict
--!native
--!optimize 2
-- What a damaged body can still do, derived from its voxels alone. Pure: no Instances, no anatomy of its own.
--
-- A link joins two places of a body (hand and chest, chest and pelvis). Its strength is the smallest number of voxels
-- that would have to be removed to separate them (minimum vertex cut, by augmenting paths). That is the thinnest
-- cross-section of whatever material is left, at any height and in any shape. A link weaker than its share of the
-- undamaged strength breaks right there: weakCells() returns those voxels and connectivity then sees a real separation.
-- Voxels that a blunt blow left WEAK carry nothing: they still hang together, but a link must do without them. So do the
-- voxels of armour plates, which only lie on a body.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Connectivity = require(script.Parent.Connectivity)
local Work = require(script.Parent.Work)

-- Cells at resolution 1, max exclusive; with `bone`, only the cells that bone carries.
export type CellBox = { min: Vector3, max: Vector3, bone: number? }
export type Kind = "Vital" | "Arm" | "Leg" | "Plate" | "Other" -- Plate: below its share, what is left of it falls off
export type Link = { from: CellBox, to: CellBox, keep: number } -- keep: fraction of the intact strength
export type Part = {
	name: string, kind: Kind,
	region: number, keep: number, -- fraction of the region's voxels that must remain
	tip: CellBox?, tipKeep: number?, -- working end (hand, foot)
	link: Link?,
	cause: string?, -- Vital: reported when its loss kills
	-- Flesh that also has to hang together by itself: what counts is its largest piece, which must be `keep` of all of it. Two halves
	-- that only the neck or a helmet holds together are two halves. split: the cause of death then.
	whole: CellBox?, split: string?,
}
export type Plan = {
	parts: { Part },
	legsToWalk: number, -- working legs needed for normal movement; fewer = hop
	legsToLive: number,
	gaits: { [number]: Gait }?, -- by the number of working legs, for a body that does not hop
	holds: boolean?, -- what it cannot live without holds the first light cut (Integrity.holds)
}
-- Limp: slower. Crawl: it drags itself. Kneel: it cannot leave its place.
export type Gait = "Normal" | "Hop" | "Limp" | "Crawl" | "Kneel"
type Bound = {
	part: Part, total: number, tip: { number }, from: { number }, to: { number }, need: number, whole: { number },
	-- For a body that holds light cuts: what the part hangs on in the end, the strength of the undamaged way there, and as many separate
	-- paths. The head hangs on the hips: a slanted cut leaves it on one half of the chest, and the other half on the hips.
	stem: { number }, intact: number, all: { { number } },
}
-- Separate paths through a link, each from a cell of its one end to a cell of the other. While all of them are there, it is as strong
-- as they are many; when some are cut, only for those another way has to be found. Never changed once made: bodies share them.
export type Proof = { paths: { { number } }, apart: boolean? } -- apart: nothing joins the two ends any more, and nothing will again
export type Proofs = { [Bound]: Proof }
-- What Integrity.holds has found out about a body so far. hurt: a way that is no longer whole, and no voxel grows back. paths: through
-- what is left of it, to go on from.
type Way = { hurt: boolean?, paths: { { number } } }
export type Ways = { [Bound]: Way }
-- A plan applied to one grid. proofs and thin (see Connectivity.thin) are those of the undamaged grid; each structure keeps
-- its own copy.
export type Body = {
	plan: Plan, bound: { Bound }, proofs: Proofs, thin: { [number]: { number } },
	guarded: { [number]: boolean }, -- regions with flesh that has to hang together by itself (Part.whole)
}
export type Status = {
	revision: number,
	alive: boolean, cause: string?,
	limbs: { [string]: boolean }, -- every part by name, plates excepted: does it still work
	plates: { [string]: boolean }, -- armour plates and shields by name: is it still on
	arms: number, legs: number,
	locomotion: Gait | "Dead",
	canKick: boolean,
	integrity: { [string]: number }, -- fraction of each region that remains
}

local Integrity = {}

local WEAK, PLATE = VoxelGrid.WEAK, VoxelGrid.PLATE
local LATER = 2 -- steps that a search for ways through a link goes on after the first it has found

local function cellsIn(grid: VoxelGrid.VoxelGrid, box: CellBox, scale: number): { number }
	local a, b = box.min * scale, box.max * scale
	local list: { number } = {}
	for z = a.Z, b.Z - 1 do
		for y = a.Y, b.Y - 1 do
			for x = a.X, b.X - 1 do
				local idx = grid:index(x, y, z)
				if grid:isOccupied(idx) and buffer.readu8(grid.region, idx) < PLATE and (not box.bone or buffer.readu8(grid.bone, idx) == box.bone) then
					table.insert(list, idx)
				end
			end
		end
	end
	return list
end

-- Minimum number of bearing cells that separate two sets, counted up to limit. The sets themselves are anchors: only
-- cells between them count. Below limit the second result is one such set of cells, the one nearest to `from`.
-- Every cell may carry one path. States of the search: 2*cell = entering it, 2*cell+1 = leaving it.
-- Third result: the paths. known: paths found before; those that still bear are kept, and the search goes on from there. The outcome
-- does not depend on them.
function Integrity.strength(grid: VoxelGrid.VoxelGrid, from: { number }, to: { number }, limit: number, known: { { number } }?): (number, { number }?, { { number } })
	local state, mark, region, cells = grid.state, grid.mark, grid.region, grid.cells
	local offsets = grid.offsets
	local target = buffer.create(cells)
	for _, idx in to do
		buffer.writeu8(target, idx, buffer.readu8(state, idx) == 1 and 1 or 0)
	end
	local used, before = buffer.create(cells), buffer.create(cells * 4) -- before: previous cell on the path
	local lasts: { number }, ends: { number } = {}, {} -- of every path: its last cell, and the one of the far end it leads to
	local flow = 0
	for _, path in known or {} :: { { number } } do
		if flow >= limit then
			break
		end
		local n = #path
		local bears = buffer.readu8(state, path[1]) == 1 and buffer.readu8(target, path[n]) == 1
		for i = 2, n - 1 do
			bears = bears and buffer.readu8(state, path[i]) == 1 and buffer.readu8(mark, path[i]) < WEAK
		end
		if bears then
			for i = 2, n - 1 do
				buffer.writeu8(used, path[i], 1)
				buffer.writeu32(before, path[i] * 4, path[i - 1])
			end
			table.insert(lasts, path[n - 1])
			table.insert(ends, path[n])
			flow += 1
		end
	end
	local parent = buffer.create(cells * 8) -- state + 1 that reached a state; 2^32-1 = start
	local START = 4294967295
	local queue = table.create(256, 0)
	local taken = buffer.create(cells) -- the last search in which a new path went through a cell (mod 255, plus 1)
	local round = 0
	local cut: { number }? = nil
	while flow < limit do
		buffer.fill(parent, 0, 0)
		round = round % 255 + 1
		local tail = 0
		for _, idx in from do
			if buffer.readu8(state, idx) == 1 then
				tail += 1
				queue[tail] = idx * 2 + 1
				buffer.writeu32(parent, (idx * 2 + 1) * 4, START)
			end
		end
		-- One search takes every path it comes upon that shares no cell with the others, until it is LATER steps past the first.
		local reached: { number } = {} -- states next to the far end from which it was entered, and the cell entered
		local head, last, late = 1, tail, 0
		while head <= tail do
			if head > last then
				last = tail
				if #reached > 0 then
					late += 1
					if late > LATER then
						break
					end
				end
			end
			local s = queue[head]
			head += 1
			local idx = s // 2
			if s % 2 == 0 then
				-- In a cell that carries a path: push that path back to where it came from.
				local q = buffer.readu32(before, idx * 4) * 2 + 1
				if buffer.readu32(parent, q * 4) == 0 then
					buffer.writeu32(parent, q * 4, s + 1)
					tail += 1
					queue[tail] = q
				end
				continue
			end
			if buffer.readu8(used, idx) == 1 and buffer.readu32(parent, (s - 1) * 4) == 0 then
				buffer.writeu32(parent, (s - 1) * 4, s + 1)
				tail += 1
				queue[tail] = s - 1
			end
			for i = 1, 6 do
				local n = idx + offsets[i]
				if buffer.readu8(state, n) ~= 1 or buffer.readu32(parent, n * 8) ~= 0 then
					continue
				elseif buffer.readu8(target, n) == 1 then
					local at, free = s, true
					while free do -- does the way here cross a path of this search?
						local p = buffer.readu32(parent, at * 4)
						if p == START then
							break
						end
						free = buffer.readu8(taken, at // 2) ~= round
						at = p - 1
					end
					if free then
						at = s
						while true do
							local p = buffer.readu32(parent, at * 4)
							if p == START then
								break
							end
							buffer.writeu8(taken, at // 2, round)
							at = p - 1
						end
						table.insert(reached, s)
						table.insert(reached, n)
					end
					break
				elseif buffer.readu8(mark, n) >= WEAK or buffer.readu8(region, n) >= PLATE then
					continue
				end
				buffer.writeu32(parent, n * 8, s + 1)
				if buffer.readu8(used, n) == 1 then
					tail += 1
					queue[tail] = n * 2
				elseif buffer.readu32(parent, n * 8 + 4) == 0 then -- through a free cell in one go
					buffer.writeu32(parent, n * 8 + 4, n * 2 + 1)
					tail += 1
					queue[tail] = n * 2 + 1
				end
			end
			if flow + #reached // 2 >= limit then
				break
			end
		end
		Work.searches += 1
		Work.flow += head
		if #reached == 0 then
			local list: { number } = {}
			for i = 1, tail do
				local s = queue[i]
				if s % 2 == 0 and buffer.readu32(parent, (s + 1) * 4) == 0 then
					table.insert(list, s // 2)
				end
			end
			table.sort(list)
			cut = list
			break
		end
		-- Apply every path from its end to its start. Later paths may take over the last cells before an end, never free them.
		for i = 1, #reached, 2 do
			local s = reached[i]
			table.insert(lasts, s // 2)
			table.insert(ends, reached[i + 1])
			while true do
				local p = buffer.readu32(parent, s * 4)
				if p == START then
					break
				end
				local idx = s // 2
				local q = p - 1
				if s % 2 == 1 and q == s - 1 then
					buffer.writeu8(used, idx, 1)
				elseif s % 2 == 0 and q == s + 1 then
					buffer.writeu8(used, idx, 0)
				elseif s % 2 == 0 then
					buffer.writeu32(before, idx * 4, q // 2)
				end
				s = q
			end
			flow += 1
		end
	end
	local paths: { { number } } = {}
	for i = 1, flow do
		local path = { ends[i] }
		local idx = lasts[i]
		while buffer.readu8(used, idx) == 1 do
			table.insert(path, idx)
			idx = buffer.readu32(before, idx * 4)
		end
		table.insert(path, idx)
		for k = 1, #path // 2 do
			path[k], path[#path + 1 - k] = path[#path + 1 - k], path[k]
		end
		paths[i] = path
	end
	return flow, cut, paths
end

local function neighbours(grid: VoxelGrid.VoxelGrid, cells: { number }): number
	local n = 0
	for _, idx in cells do
		for _, off in grid.offsets do
			n += if grid:isOccupied(idx + off) then 1 else 0
		end
	end
	return n
end

-- Prepares a plan for an undamaged grid.
function Integrity.bind(plan: Plan, grid: VoxelGrid.VoxelGrid, resolution: number): Body
	local totals: { [number]: number } = {}
	for _, idx in grid:occupied() do
		local r = buffer.readu8(grid.region, idx)
		totals[r] = (totals[r] or 0) + 1
	end
	local bound: { Bound }, proofs: Proofs, guarded: { [number]: boolean } = {}, {}, {}
	for _, part in plan.parts do
		local link = part.link
		local from = if link then cellsIn(grid, link.from, resolution) else {}
		local to = if link then cellsIn(grid, link.to, resolution) else {}
		local intact = if link then (Integrity.strength(grid, from, to, #from + #to + 1)) else 0
		assert(not link or (intact > 0 and intact <= #from + #to), `{part.name}: link ends must be connected and must not touch`)
		local entry: Bound = {
			part = part, total = totals[part.region] or 0,
			tip = if part.tip then cellsIn(grid, part.tip, resolution) else {},
			whole = if part.whole then cellsIn(grid, part.whole, resolution) else {},
			from = from, to = to, need = if link then math.max(1, math.ceil(link.keep * intact - 1e-6)) else 0,
			stem = to, intact = 0, all = {},
		}
		guarded[part.region] = guarded[part.region] or (part.kind == "Vital" and #entry.whole > 0)
		table.insert(bound, entry)
		local _, _, paths = Integrity.strength(grid, from, to, entry.need)
		proofs[entry] = { paths = paths }
	end
	for _, b in if plan.holds then bound else {} do
		if b.part.link and (b.part.kind == "Vital" or b.part.kind == "Leg") then
			for _, below in bound do -- vital ones that hang on one another: down to the last
				if below.part.kind == "Vital" and below ~= b and #below.from == #b.stem and below.from[1] == b.stem[1] then
					b.stem = below.to
				end
			end
			local whole, _, all = Integrity.strength(grid, b.from, b.stem, #b.from + #b.stem + 1)
			b.intact, b.all = whole, all
		end
	end
	Connectivity.weakest(grid, Connectivity.label(grid), math.huge) -- finds the ways around the thin spots
	return { plan = plan, bound = bound, proofs = proofs, thin = table.clone(Connectivity.thin(grid)), guarded = guarded }
end

local function remaining(grid: VoxelGrid.VoxelGrid, list: { number }): number
	local n = 0
	for _, idx in list do
		n += if buffer.readu8(grid.state, idx) == 1 then 1 else 0
	end
	return n
end

local function stillBears(grid: VoxelGrid.VoxelGrid, proof: Proof): boolean
	local state, mark = grid.state, grid.mark
	for _, path in proof.paths do
		for _, idx in path do
			if buffer.readu8(state, idx) ~= 1 or buffer.readu8(mark, idx) >= WEAK then
				return false
			end
		end
	end
	return true
end

-- Cells that bear nothing but would still join the two ends of a link once the cells of `cut` are gone.
local function bridging(grid: VoxelGrid.VoxelGrid, b: Bound, cut: { number }): { number }
	local state, mark, region, offsets = grid.state, grid.mark, grid.region, grid.offsets
	local gone = buffer.create(grid.cells)
	for _, idx in cut do
		buffer.writeu8(gone, idx, 1)
	end
	-- Everything the near end holds on to by bearing cells, and the others around that.
	local border: { number } = {}
	local queue: { number } = {}
	for _, idx in b.from do
		if buffer.readu8(state, idx) == 1 then
			buffer.writeu8(gone, idx, 1)
			table.insert(queue, idx)
		end
	end
	local head = 1
	while head <= #queue do
		local idx = queue[head]
		head += 1
		for _, off in offsets do
			local n = idx + off
			if buffer.readu8(state, n) == 1 and buffer.readu8(gone, n) == 0 then
				buffer.writeu8(gone, n, 1)
				table.insert(if buffer.readu8(mark, n) >= WEAK or buffer.readu8(region, n) >= PLATE then border else queue, n)
			end
		end
	end
	Work.flow += #queue
	if #border == 0 then
		return border
	end
	-- Of those, the ones that the far end also touches. From each the rest is followed only until it is known where that belongs.
	local side = buffer.create(grid.cells) -- 0: not known, 1: hangs on to the far end, 2: does not, 3: being followed
	for _, idx in b.to do
		if buffer.readu8(state, idx) == 1 then
			buffer.writeu8(side, idx, 1)
		end
	end
	local function hangs(first: number): boolean
		table.clear(queue)
		queue[1] = first
		buffer.writeu8(side, first, 3)
		local at, far = 1, false
		while at <= #queue and not far do
			local idx = queue[at]
			at += 1
			for i = 1, 6 do
				local n = idx + offsets[i]
				local known = buffer.readu8(side, n)
				if known == 1 and buffer.readu8(gone, n) == 0 then
					far = true
					break
				elseif known == 0 and buffer.readu8(state, n) == 1 and buffer.readu8(gone, n) == 0 then
					buffer.writeu8(side, n, 3)
					table.insert(queue, n)
				end
			end
		end
		for _, idx in queue do
			buffer.writeu8(side, idx, if far then 1 else 2)
		end
		Work.flow += #queue
		return far
	end
	local list: { number } = {}
	for _, idx in border do
		for i = 1, 6 do
			local n = idx + offsets[i]
			local known = buffer.readu8(side, n)
			if known == 1 or (known == 0 and buffer.readu8(state, n) == 1 and buffer.readu8(gone, n) == 0 and hangs(n)) then
				table.insert(list, idx)
				break
			end
		end
	end
	return list
end

-- What is left of the flesh that has to hang together, in pieces, the largest first. nil while nothing of it is missing.
-- gone: cells (1) to do without, as if they had been cut already.
local function piecesOf(grid: VoxelGrid.VoxelGrid, b: Bound, gone: buffer?): { { number } }?
	if not gone and remaining(grid, b.whole) == #b.whole then
		return nil
	end
	local open = buffer.create(grid.cells)
	for _, idx in b.whole do
		buffer.writeu8(open, idx, if buffer.readu8(grid.state, idx) == 1 and not (gone and buffer.readu8(gone, idx) == 1) then 1 else 0)
	end
	local pieces: { { number } } = {}
	for _, first in b.whole do
		if buffer.readu8(open, first) == 1 then
			local piece, head = { first }, 1
			buffer.writeu8(open, first, 0)
			while head <= #piece do
				local idx = piece[head]
				head += 1
				for _, off in grid.offsets do
					if buffer.readu8(open, idx + off) == 1 then
						buffer.writeu8(open, idx + off, 0)
						table.insert(piece, idx + off)
					end
				end
			end
			table.insert(pieces, piece)
		end
	end
	table.sort(pieces, function(x: { number }, y: { number }): boolean
		return #x > #y or (#x == #y and x[1] < y[1])
	end)
	return pieces
end

-- In how many pieces too small to live on, if enough of them is left together; else nil.
local function cloven(grid: VoxelGrid.VoxelGrid, b: Bound): { { number } }?
	local pieces = if #b.whole > 0 then piecesOf(grid, b) else nil
	if not pieces or #pieces < 2 or #pieces[1] >= b.part.keep * #b.whole then
		return nil
	end
	local left = 0
	for _, piece in pieces do
		left += #piece
	end
	return if left >= b.part.keep * #b.whole then pieces else nil
end

local SOUND = 0.95 -- of such flesh that must be there for it to count as unhurt
local SPARED = 0.25 -- of a cut through it that is left standing when it holds the blade

local function middle(grid: VoxelGrid.VoxelGrid, cells: { number }): Vector3
	local sum = Vector3.zero
	for _, idx in cells do
		sum += Vector3.new(grid:coords(idx))
	end
	return sum / #cells
end

local HALF = 0.5 -- of a link that is left standing when it holds a light cut
local WHOLE = 0.75 -- of a link that must stand for it to count as unhurt
local DEEP = 0.6 -- at most so much of it is left when it has held one

-- Does that share of a link, and of the foot at its end, stand in this grid? More than the link needs in any case.
local function stands(grid: VoxelGrid.VoxelGrid, b: Bound, share: number, ways: Ways): boolean
	if remaining(grid, b.tip) < #b.tip * math.max(b.part.tipKeep or 0, share) then
		return false
	end
	local way = ways[b]
	local most = math.max(b.need, math.ceil(share * b.intact - 1e-6))
	local known, whole = if way then way.paths else b.all, 0
	for _, path in known do
		local bears = true
		for n, idx in path do
			if buffer.readu8(grid.state, idx) ~= 1 or (n > 1 and n < #path and buffer.readu8(grid.mark, idx) >= WEAK) then
				bears = false
				break
			end
		end
		whole += if bears then 1 else 0
	end
	if whole >= most then
		return true
	end
	local flow, _, paths = Integrity.strength(grid, b.from, b.stem, most, known)
	if flow >= most and way then
		way.paths = paths
	end
	return flow >= most
end

-- Nothing yet has gone deep into it: neither into what holds it nor into the flesh that has to hang together. Neck and skull are one
-- wound: who has been cut in the one is not spared once more in the other.
local function unhurt(grid: VoxelGrid.VoxelGrid, b: Bound, ways: Ways): boolean
	local way: Way = ways[b] or { paths = b.all }
	ways[b] = way
	way.hurt = way.hurt or remaining(grid, b.whole) < SOUND * #b.whole or not stands(grid, b, WHOLE, ways)
	return not way.hurt
end

-- Bone that is still whole holds a blade once. met: the cells it cuts, in the order of its way. The number of the one at which it would
-- have made two pieces of something vital that lie side by side: it goes no further, and leaves a cleft. nil: it goes on, also when it
-- takes the top off, one piece above the other. light: a cut that a body of that kind holds (Integrity.holds): then too, unless its neck
-- has held one already.
function Integrity.sticks(body: Body, grid: VoxelGrid.VoxelGrid, met: { number }, light: Ways?): number?
	for _, b in body.bound do
		if b.part.kind ~= "Vital" or #b.whole == 0 or remaining(grid, b.whole) < SOUND * #b.whole or (light and not unhurt(grid, b, light)) then
			continue
		end
		local function parted(count: number): boolean
			local gone = buffer.create(grid.cells)
			for i = 1, count do
				buffer.writeu8(gone, met[i], 1)
			end
			local pieces = piecesOf(grid, b, gone)
			if not pieces or #pieces < 2 or #pieces[1] >= b.part.keep * #b.whole then
				return false
			end
			if light then
				return true
			end
			local between = middle(grid, pieces[2]) - middle(grid, pieces[1])
			return (between * Vector3.new(1, 0, 1)).Magnitude > math.abs(between.Y)
		end
		if parted(#met) then
			local low, high = 0, #met -- it holds at low and is parted at high
			while high - low > 1 do
				local between = (low + high) // 2
				if parted(between) then
					high = between
				else
					low = between
				end
			end
			-- The last of the cleft stays as it is: a bridge of one voxel would break by itself.
			local inside = buffer.create(grid.cells)
			for _, idx in b.whole do
				buffer.writeu8(inside, idx, 1)
			end
			local bone = 0
			for i = 1, high do
				bone += buffer.readu8(inside, met[i])
			end
			local spared = math.ceil(bone * SPARED)
			while high > 1 and spared > 0 do
				spared -= buffer.readu8(inside, met[high])
				high -= if spared > 0 then 1 else 0
			end
			return high
		end
	end
	return nil
end

-- A body whose links hold a light cut: neck, belly and the last leg, everything it cannot live without. met: the cells that the edge cuts,
-- in the order of its way. How many of them it cuts before it stops, with half of such a link still standing, if that was unhurt until now;
-- nil: it goes on. ways: what earlier calls have found out about this body. All of it is read from the voxels, so the next cut finds a link that is half gone, and goes through wherever it comes from.
function Integrity.holds(body: Body, grid: VoxelGrid.VoxelGrid, met: { number }, ways: Ways): number?
	local turn = buffer.create(grid.cells * 2) -- of every cell the edge cuts, the how-manieth it is
	for n, idx in met do
		buffer.writeu16(turn, idx * 2, n)
	end
	local ghost = table.clone(grid) -- the same body after so many of the cuts
	ghost.state = buffer.create(grid.cells)
	local function after(count: number): VoxelGrid.VoxelGrid
		buffer.copy(ghost.state, 0, grid.state)
		for i = 1, count do
			buffer.writeu8(ghost.state, met[i], 2)
		end
		return ghost
	end
	-- With which cell an unhurt link has less than that share left (share 0: any that carries, and less than it needs); nil: with none of
	-- them, or it was hurt before. For a share that only has to leave a deep wound, one that leaves up to DEEP is near enough.
	-- The paths known say most of it: no cell between their ends is on two of them, so as long as enough of them are there no way has to
	-- be searched. Only where they become too few it is asked what else there is, and those paths say how far it is good then.
	local function until_(b: Bound, share: number): number?
		local most = math.max(b.need, math.ceil(share * b.intact - 1e-6))
		local near = if share > 0 then math.max(most, math.floor(DEEP * b.intact)) else most
		-- So many of the cuts leave enough of these paths.
		local function good(paths: { { number } }): number
			local ends: { number } = {} -- at which turn each is cut; 0: it is broken already
			for _, path in paths do
				local at = math.huge
				for n, idx in path do
					if buffer.readu8(grid.state, idx) ~= 1 or (n > 1 and n < #path and buffer.readu8(grid.mark, idx) >= WEAK) then
						at = 0
						break
					end
					local cut = buffer.readu16(turn, idx * 2)
					at = if cut > 0 then math.min(at, cut) else at
				end
				table.insert(ends, at)
			end
			table.sort(ends, function(x: number, y: number): boolean
				return x > y
			end)
			return math.max((ends[most] or 1) - 1, 0)
		end
		-- The foot at its end counts by its voxels.
		local at = math.huge
		if #b.tip > 0 then
			local turns: { number } = {}
			for _, idx in b.tip do
				local cut = buffer.readu16(turn, idx * 2)
				if buffer.readu8(grid.state, idx) ~= 1 or cut > 0 then
					table.insert(turns, cut)
				end
			end
			table.sort(turns)
			at = turns[#b.tip - math.ceil(#b.tip * math.max(b.part.tipKeep or 0, share) - 1e-6) + 1] or math.huge
		end
		local way = ways[b]
		local paths = if way then way.paths else b.all
		local low = good(paths)
		if at > #met and low >= #met then
			return nil -- as most cuts: what they take cannot matter to this link
		elseif not (if share > 0 then unhurt(grid, b, ways) else stands(grid, b, 0, ways)) then
			return nil
		end
		paths = if ways[b] then ways[b].paths else paths
		low = math.max(low, good(paths))
		if low < #met then
			-- What stands when all of it is cut lasts to the end. Only for what is missing then another way is asked for, cut by cut.
			local left, _, lasting = Integrity.strength(after(#met), b.from, b.stem, most, paths)
			paths = lasting
			if left >= most then
				low = #met
				if ways[b] then
					ways[b].paths = lasting
				end
			end
		end
		while low < #met do
			local left, _, found = Integrity.strength(after(low + 1), b.from, b.stem, near + 1, paths)
			if left < most then
				at = math.min(at, low + 1)
				break
			elseif left <= near and share > 0 then
				at = math.min(at, low + 2)
				break
			end
			paths = found
			low = math.max(low + 1, good(paths))
		end
		return if at <= #met then math.max(at, 1) else nil
	end

	local first: number? = nil
	local spare = -body.plan.legsToLive -- legs it could do without
	local legs: { { b: Bound, at: number } } = {}
	for _, b in body.bound do
		local leg = b.part.kind == "Leg"
		if b.intact == 0 or not (leg or b.part.kind == "Vital") then
			continue
		elseif leg then
			spare += if stands(grid, b, 0, ways) then 1 else 0
		end
		if leg then
			local at = until_(b, 0)
			if at then
				table.insert(legs, { b = b, at = at })
			end
		else
			local at = until_(b, HALF)
			first = if at then math.min(first or math.huge, at) else first
		end
	end
	-- Legs go one after the other, down to the last that carries. A cut that has taken one leg does not go into the last one as well: that
	-- would use up what the last one holds while its owner, just crippled, can neither guard nor roll.
	table.sort(legs, function(x: { b: Bound, at: number }, y: { b: Bound, at: number }): boolean
		return x.at < y.at
	end)
	local taken = legs[spare]
	for _, b in if spare == 0 or taken then body.bound else {} do
		local off = false
		for n = 1, spare do
			off = off or (legs[n] ~= nil and legs[n].b == b)
		end
		if off or b.part.kind ~= "Leg" or b.intact == 0 or (taken and not unhurt(grid, b, ways)) then
			continue
		end
		local at = until_(b, HALF)
		for n = if taken then taken.at + 1 else math.huge, #met do
			if buffer.readu8(grid.region, met[n]) == b.part.region then
				at = math.min(at or math.huge, n)
				break
			end
		end
		first = if at then math.min(first or math.huge, at) else first
	end
	return first
end

-- Has a cut just divided something vital that is still all there? The cause of death, the voxels by which all pieces but the largest
-- still hold on to the rest of the flesh, which let go now, and those pieces.
function Integrity.split(body: Body, grid: VoxelGrid.VoxelGrid): (string?, { number }, { { number } })
	for _, b in body.bound do
		local pieces = if b.part.kind == "Vital" then cloven(grid, b) else nil
		if pieces then
			local inside = buffer.create(grid.cells)
			for _, idx in b.whole do
				buffer.writeu8(inside, idx, 1)
			end
			local holds: { number } = {}
			for i = 2, #pieces do
				for _, idx in pieces[i] do
					for _, off in grid.offsets do
						local n = idx + off
						if buffer.readu8(grid.state, n) == 1 and buffer.readu8(inside, n) == 0 and buffer.readu8(grid.region, n) < PLATE then
							table.insert(holds, idx)
							break
						end
					end
				end
			end
			return b.part.split or b.part.cause or b.part.name, holds, pieces
		end
	end
	return nil, {}, {}
end

-- Strength of a link up to what it needs, from its proof while that holds.
local function linkStrength(grid: VoxelGrid.VoxelGrid, b: Bound, proofs: Proofs?): (number, { number }?, { { number } }?)
	local known = proofs and proofs[b]
	if known and known.apart then
		return 0, nil, nil
	elseif known and #known.paths >= b.need and stillBears(grid, known) then
		return b.need, nil, nil
	end
	local flow, cut, paths = Integrity.strength(grid, b.from, b.to, b.need, if known then known.paths else nil)
	if proofs then
		proofs[b] = { paths = paths }
	end
	return flow, cut, paths
end

local function endWorks(grid: VoxelGrid.VoxelGrid, b: Bound): boolean
	return remaining(grid, b.tip) >= #b.tip * (b.part.tipKeep or 0)
end

-- Voxels at which overstretched links give way. Several places can be equally thin (the voxels above and below a kerf);
-- the break goes to the one with the least material around it, on a tie to the later one, because the first cut found
-- tends to reach back into the solid side. A limb whose hand or foot is gone has nothing left to lose and is left alone.
-- proofs: this structure's own, updated here; leave it out to work everything out again.
function Integrity.weakCells(body: Body, grid: VoxelGrid.VoxelGrid, proofs: Proofs?): { number }
	local cells, seen = {}, {}
	for _, b in body.bound do
		if b.need > 1 and endWorks(grid, b) then
			local flow, cut, paths = linkStrength(grid, b, proofs)
			if cut then
				local best, least, at = cut, neighbours(grid, cut), cut
				while flow > 0 do
					-- Every path goes through one cell of the cut: from there on it is a path of the rest.
					local isCut: { [number]: boolean } = {}
					for _, idx in at do
						isCut[idx] = true
					end
					local rest: { { number } } = {}
					for _, path in paths :: { { number } } do
						for i, idx in path do
							if isCut[idx] then
								table.insert(rest, table.move(path, i, #path, 1, {}))
								break
							end
						end
					end
					local f, further, ways = Integrity.strength(grid, at, b.to, flow + 1, rest)
					if f > flow or not further then
						break
					end
					at, paths = further, ways
					local n = neighbours(grid, further)
					if n <= least then
						best, least = further, n
					end
				end
				local joining = bridging(grid, b, best)
				if proofs and flow == 0 and #joining == 0 then
					proofs[b] = { paths = {}, apart = true }
				end
				for _, list in { best, joining } do
					for _, idx in list do
						if not seen[idx] then
							seen[idx] = true
							table.insert(cells, idx)
						end
					end
				end
			end
		end
	end
	table.sort(cells)
	return cells
end

-- Plates that hold on to a body with less than their share: their regions, nil when there are none. held: cells per region
-- in the piece that is the body.
function Integrity.loosePlates(body: Body, held: { [number]: number }): { [number]: boolean }?
	local loose: { [number]: boolean }? = nil
	for _, b in body.bound do
		if b.part.kind == "Plate" then
			local left = held[b.part.region] or 0
			if left > 0 and left / b.total < b.part.keep then
				local list: { [number]: boolean } = loose or {}
				list[b.part.region] = true
				loose = list
			end
		end
	end
	return loose
end

-- One verdict for the grid as it is now. Voxels only ever disappear, so nothing that stopped working works again.
-- held: cells per region, if the caller has counted them. fatal: what Integrity.split found before the pieces fell apart.
function Integrity.evaluate(body: Body, grid: VoxelGrid.VoxelGrid, proofs: Proofs?, held: { [number]: number }?, fatal: string?): Status
	local counts: { [number]: number } = held or {}
	if not held then
		for _, idx in grid:occupied() do
			local r = buffer.readu8(grid.region, idx)
			counts[r] = (counts[r] or 0) + 1
		end
	end
	local limbs, integrity, plates = {}, {}, {}
	local arms, legs = 0, 0
	local cause: string? = fatal
	for _, b in body.bound do
		local part = b.part
		local share = if b.total > 0 then (counts[part.region] or 0) / b.total else 0
		if part.kind == "Plate" then
			plates[part.name] = share >= part.keep
			continue
		end
		local works = share >= part.keep
			and endWorks(grid, b)
			and (linkStrength(grid, b, proofs)) >= b.need
		local split = works and cloven(grid, b) ~= nil
		works = works and not split
		limbs[part.name], integrity[part.name] = works, share
		if works then
			arms += if part.kind == "Arm" then 1 else 0
			legs += if part.kind == "Leg" then 1 else 0
		elseif part.kind == "Vital" and not cause then
			cause = if split then part.split or part.cause or part.name else part.cause or part.name
		end
	end
	if not cause and legs < body.plan.legsToLive then
		cause = "LegsLost"
	end
	local alive = cause == nil
	local gaits = body.plan.gaits
	local gait: Gait = if gaits and gaits[legs] then gaits[legs] elseif legs >= body.plan.legsToWalk then "Normal" else "Hop"
	return {
		revision = grid.revision, alive = alive, cause = cause, limbs = limbs, plates = plates, arms = arms, legs = legs,
		locomotion = if alive then gait else "Dead",
		canKick = alive, integrity = integrity,
	}
end

return Integrity
