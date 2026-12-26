--!strict
--!native
--!optimize 2
-- Canonical voxel state. Knows nothing about Instances, meshes or physics.
--
-- Cell (x,y,z), zero-based, occupies [x,x+1) * voxelSize on each axis from the grid's minimum corner.
-- Storage is dense and padded by one empty cell per side, so neighbour lookups need no bounds checks.
-- idx = (x+1) + px*((y+1) + py*(z+1)).
-- voxelId() is the voxel's identity in the ORIGINAL model and survives extraction into fragments.
--
-- The grid always describes the REST pose. Each cell also stores the index of the bone that carries it (0 = none).
-- Animation moves bones, never cells, so adjacency and connectivity are independent of the pose.

local VoxelGrid = {}
VoxelGrid.__index = VoxelGrid

VoxelGrid.EMPTY = 0
VoxelGrid.OCCUPIED = 1
VoxelGrid.REMOVED = 2 -- destroyed
VoxelGrid.DETACHED = 3 -- moved into a fragment grid

-- How a cell that is still there has suffered. For drawing and for the strength of links; it never decides occupancy.
VoxelGrid.WOUND = 1 -- a neighbour was removed: this is a cut surface
VoxelGrid.CRACKED = 2 -- a blow took some of its durability
VoxelGrid.WEAK = 4 -- half of its own toughness or more: it holds on, but bears nothing (always together with CRACKED)

VoxelGrid.FLESH = 100 -- toughness of a voxel whose paint names none
VoxelGrid.ARMOR = 130 -- whatever is tougher than this is armour: no blade takes it at once

VoxelGrid.Region = { Head = 1, Torso = 2, LeftArm = 3, RightArm = 4, LeftLeg = 5, RightLeg = 6 }
VoxelGrid.RegionCount = 6
VoxelGrid.PLATE = 16 -- regions from here on are armour plates and shields: they lie on a body and are none of its flesh

type Fields = {
	sx: number, sy: number, sz: number,
	px: number, py: number,
	cells: number,
	voxelSize: number,
	ox: number, oy: number, oz: number,
	state: buffer, region: buffer, durability: buffer, bone: buffer,
	paint: buffer, mark: buffer, -- palette entry, and WOUND or CRACKED bits
	tough: buffer, -- durability of the cell when sound: armour takes more than flesh
	hardest: number, -- the greatest toughness in the grid when it was filled
	look: Look?, -- nil: coloured by region, and wounds are not marked
	offsets: { number },
	count: number,
	revision: number,
}
-- Colours of a body: shared by a body and everything cut from it. flesh = the entry that cut surfaces show.
export type Look = { palette: { { color: Color3, material: Enum.Material, plate: string? } }, flesh: number }
export type VoxelGrid = typeof(setmetatable({} :: Fields, VoxelGrid))
-- Rest-pose cell bounds (inclusive) of everything one bone carries.
export type BoneBounds = { bone: number, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number }

function VoxelGrid.new(sx: number, sy: number, sz: number, voxelSize: number, ox: number?, oy: number?, oz: number?): VoxelGrid
	assert(sx >= 1 and sy >= 1 and sz >= 1 and voxelSize > 0, "invalid grid dimensions")
	local px, py = sx + 2, sy + 2
	local cells = px * py * (sz + 2)
	return setmetatable({
		sx = sx, sy = sy, sz = sz, px = px, py = py, cells = cells, voxelSize = voxelSize,
		ox = ox or 0, oy = oy or 0, oz = oz or 0,
		state = buffer.create(cells),
		region = buffer.create(cells),
		durability = buffer.create(cells),
		bone = buffer.create(cells),
		paint = buffer.create(cells),
		mark = buffer.create(cells),
		tough = buffer.create(cells),
		hardest = 0,
		look = nil,
		offsets = { 1, -1, px, -px, px * py, -px * py },
		count = 0,
		revision = 0,
	} :: Fields, VoxelGrid)
end

function VoxelGrid.inBounds(self: VoxelGrid, x: number, y: number, z: number): boolean
	return x >= 0 and y >= 0 and z >= 0 and x < self.sx and y < self.sy and z < self.sz
end

function VoxelGrid.index(self: VoxelGrid, x: number, y: number, z: number): number
	assert(self:inBounds(x, y, z), "voxel coordinate out of bounds")
	return (x + 1) + self.px * ((y + 1) + self.py * (z + 1))
end

function VoxelGrid.coords(self: VoxelGrid, idx: number): (number, number, number)
	local px, py = self.px, self.py
	return idx % px - 1, (idx // px) % py - 1, idx // (px * py) - 1
end

-- Identity in the original model: x + 1024*y + 1048576*z, in original coordinates.
function VoxelGrid.voxelId(self: VoxelGrid, idx: number): number
	local x, y, z = self:coords(idx)
	return (x + self.ox) + 1024 * (y + self.oy) + 1048576 * (z + self.oz)
end

function VoxelGrid.fill(self: VoxelGrid, x: number, y: number, z: number, region: number, durability: number, bone: number?, paint: number?)
	local idx = self:index(x, y, z)
	if buffer.readu8(self.state, idx) ~= 1 then
		self.count += 1
	end
	buffer.writeu8(self.state, idx, 1)
	buffer.writeu8(self.region, idx, region)
	buffer.writeu8(self.durability, idx, durability)
	buffer.writeu8(self.bone, idx, bone or 0)
	buffer.writeu8(self.paint, idx, paint or 0)
	buffer.writeu8(self.tough, idx, durability)
	self.hardest = math.max(self.hardest, durability)
end

function VoxelGrid.isOccupied(self: VoxelGrid, idx: number): boolean
	return buffer.readu8(self.state, idx) == 1
end

-- Whether a voxel is there and would still be there after that much damage.
function VoxelGrid.endures(self: VoxelGrid, idx: number, amount: number): boolean
	return buffer.readu8(self.state, idx) == 1 and buffer.readu8(self.durability, idx) > amount
end

function VoxelGrid.armored(self: VoxelGrid, idx: number): boolean
	return buffer.readu8(self.tough, idx) > VoxelGrid.ARMOR
end

-- Name of the plate that a cell belongs to; nil for flesh.
function VoxelGrid.plateAt(self: VoxelGrid, idx: number): string?
	local look = self.look
	return if look and buffer.readu8(self.region, idx) >= VoxelGrid.PLATE then look.palette[buffer.readu8(self.paint, idx)].plate else nil
end

-- Applies damage once. Returns true only when this call destroyed the voxel.
function VoxelGrid.damage(self: VoxelGrid, idx: number, amount: number): boolean
	if buffer.readu8(self.state, idx) ~= 1 then
		return false
	end
	local left = buffer.readu8(self.durability, idx) - amount
	if left > 0 then
		buffer.writeu8(self.durability, idx, left)
		local wound = buffer.readu8(self.mark, idx) % 2
		buffer.writeu8(self.mark, idx, wound + VoxelGrid.CRACKED + (if left <= buffer.readu8(self.tough, idx) / 2 then VoxelGrid.WEAK else 0))
		return false
	end
	buffer.writeu8(self.durability, idx, 0)
	buffer.writeu8(self.state, idx, 2)
	self.count -= 1
	return true
end

-- Cells that belonged to the model and are no longer there, ascending.
function VoxelGrid.gone(self: VoxelGrid): { number }
	local list: { number } = {}
	for idx = 0, self.cells - 1 do
		if buffer.readu8(self.state, idx) > 1 then
			table.insert(list, idx)
		end
	end
	return list
end

-- Marks the cells next to removed ones as cut surface. Returns those that were not marked before.
function VoxelGrid.markWounds(self: VoxelGrid, removed: { number }): { number }
	local fresh: { number } = {}
	if not self.look then
		return fresh
	end
	local state, mark = self.state, self.mark
	for _, idx in removed do
		for _, off in self.offsets do
			local n = idx + off
			local m = buffer.readu8(mark, n)
			if buffer.readu8(state, n) == 1 and m % 2 == 0 then
				buffer.writeu8(mark, n, m + 1)
				table.insert(fresh, n)
			end
		end
	end
	return fresh
end

-- Centre of a cell in studs, relative to the grid's minimum corner.
function VoxelGrid.center(self: VoxelGrid, idx: number): Vector3
	local x, y, z = self:coords(idx)
	return Vector3.new(x + 0.5, y + 0.5, z + 0.5) * self.voxelSize
end

function VoxelGrid.occupied(self: VoxelGrid): { number }
	local list: { number } = {}
	local state = self.state
	for idx = 0, self.cells - 1 do
		if buffer.readu8(state, idx) == 1 then
			table.insert(list, idx)
		end
	end
	return list
end

-- fleshOnly: without armour plates.
function VoxelGrid.boneBounds(self: VoxelGrid, fleshOnly: boolean?): { BoneBounds }
	local byBone: { [number]: BoneBounds } = {}
	local list: { BoneBounds } = {}
	for _, idx in self:occupied() do
		if fleshOnly and buffer.readu8(self.region, idx) >= VoxelGrid.PLATE then
			continue
		end
		local bone = buffer.readu8(self.bone, idx)
		local x, y, z = self:coords(idx)
		local b = byBone[bone]
		if b then
			b.x0 = math.min(b.x0, x); b.y0 = math.min(b.y0, y); b.z0 = math.min(b.z0, z)
			b.x1 = math.max(b.x1, x); b.y1 = math.max(b.y1, y); b.z1 = math.max(b.z1, z)
		else
			b = { bone = bone, x0 = x, y0 = y, z0 = z, x1 = x, y1 = y, z1 = z }
			byBone[bone] = b
			table.insert(list, b)
		end
	end
	return list
end

-- Moves the given occupied cells into a new tightly cropped grid. Returns it with the crop offset in cells.
function VoxelGrid.extract(self: VoxelGrid, list: { number }): (VoxelGrid, number, number, number)
	local x0, y0, z0 = math.huge, math.huge, math.huge
	local x1, y1, z1 = -1, -1, -1
	for _, idx in list do
		local x, y, z = self:coords(idx)
		x0 = math.min(x0, x); y0 = math.min(y0, y); z0 = math.min(z0, z)
		x1 = math.max(x1, x); y1 = math.max(y1, y); z1 = math.max(z1, z)
	end
	local out = VoxelGrid.new(x1 - x0 + 1, y1 - y0 + 1, z1 - z0 + 1, self.voxelSize, self.ox + x0, self.oy + y0, self.oz + z0)
	for _, idx in list do
		assert(buffer.readu8(self.state, idx) == 1, "extract: cell is not occupied")
		local x, y, z = self:coords(idx)
		out:fill(x - x0, y - y0, z - z0, buffer.readu8(self.region, idx), buffer.readu8(self.durability, idx), buffer.readu8(self.bone, idx), buffer.readu8(self.paint, idx))
		local to = out:index(x - x0, y - y0, z - z0)
		buffer.writeu8(out.mark, to, buffer.readu8(self.mark, idx))
		buffer.writeu8(out.tough, to, buffer.readu8(self.tough, idx))
		buffer.writeu8(self.state, idx, 3)
	end
	self.count -= #list
	out.look, out.hardest = self.look, self.hardest
	return out, x0, y0, z0
end

return VoxelGrid
