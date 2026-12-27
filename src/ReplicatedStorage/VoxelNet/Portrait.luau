--!strict
-- Small pictures of skins and weapons for the shop's cards, worked out from the same data the bodies are built of: what a
-- viewer in front sees, on a coarse grid, as as few plain rectangles as cover it. Nothing has to be drawn or uploaded for a new skin.

local Core = script.Parent.Parent.VoxelCore
local Dress = require(Core.Dress)
local VoxelGrid = require(Core.VoxelGrid)
local WeaponModel = require(Core.WeaponModel)

export type Rect = { x: number, y: number, w: number, h: number, color: Color3 } -- in cells, from the upper left
export type Picture = { wide: number, high: number, rects: { Rect } }
type Box = { size: Vector3, back: CFrame, color: Color3, near: Vector3, far: Vector3 } -- back: from the view into the box

local Portrait = {}

local BUST = 0.44 -- of a body's height: from there up it is shown
local ABOVE, BESIDE = 5, 1 -- cells around it, for hats and shoulders
local DEEP = 0.16 -- how much darker the hindmost cells are
local GRAIN = 0.14 -- studs of a weapon in one cell

-- Rectangles over cells of one colour: as far to the right as it goes, then as far down.
local function merged(cells: { Color3 | false }, wide: number, high: number): Picture
	local rects: { Rect } = {}
	for y = 0, high - 1 do
		for x = 0, wide - 1 do
			local color = cells[y * wide + x + 1]
			if not color then
				continue
			end
			local w, h = 1, 1
			while x + w < wide and cells[y * wide + x + w + 1] == color do
				w += 1
			end
			local whole = true
			while whole and y + h < high do
				for i = 0, w - 1 do
					whole = whole and cells[(y + h) * wide + x + i + 1] == color
				end
				h += if whole then 1 else 0
			end
			for i = 0, h - 1 do
				for k = 0, w - 1 do
					cells[(y + i) * wide + x + k + 1] = false
				end
			end
			table.insert(rects, { x = x, y = y, w = w, h = h, color = color })
		end
	end
	return { wide = wide, high = high, rects = rects }
end

-- view: from the world of the boxes to that of the picture: x to the right, y down, z away from the viewer.
local function boxOf(size: { number }, at: CFrame, color: { number }, view: CFrame): Box
	local s, frame = Vector3.new(size[1], size[2], size[3]), view * at
	local x, y, z = frame.XVector * s.X, frame.YVector * s.Y, frame.ZVector * s.Z
	local half = (x:Abs() + y:Abs() + z:Abs()) / 2
	return { size = s, back = frame:Inverse(), color = Color3.fromRGB(color[1], color[2], color[3]), near = frame.Position - half, far = frame.Position + half }
end

-- How far away the box is where one looks along z through x, y; nil: one looks past it.
local function depth(box: Box, x: number, y: number): number?
	if x < box.near.X or x > box.far.X or y < box.near.Y or y > box.far.Y then
		return nil
	end
	local from, way, half = box.back * Vector3.new(x, y, 0), box.back:VectorToWorldSpace(Vector3.zAxis), box.size / 2
	local low: number, high: number = -math.huge, math.huge
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		local f: number, w: number, h: number = from:Dot(axis), way:Dot(axis), half:Dot(axis)
		if math.abs(w) < 1e-6 then
			if math.abs(f) > h then
				return nil
			end
		else
			local a, b = (-h - f) / w, (h - f) / w
			low = math.max(low, math.min(a, b))
			high = math.min(high, math.max(a, b))
		end
	end
	if low > high then
		return nil
	end
	return low
end

type Cells = { Color3 | false }
-- Puts the boxes before or behind what the cells show already. s: how large a cell is.
local function put(boxes: { Box }, cells: Cells, far: { number }, wide: number, high: number, s: number)
	for _, box in boxes do
		for y = math.max(0, math.floor(box.near.Y / s)), math.min(high - 1, math.floor(box.far.Y / s)) do
			for x = math.max(0, math.floor(box.near.X / s)), math.min(wide - 1, math.floor(box.far.X / s)) do
				local z = depth(box, (x + 0.5) * s, (y + 0.5) * s)
				local cell = y * wide + x + 1
				if z and z < far[cell] then
					cells[cell], far[cell] = box.color, z
				end
			end
		end
	end
end

-- Head and shoulders of a body in its paint, with what hangs on it.
function Portrait.body(grid: VoxelGrid.VoxelGrid, ornaments: { Dress.Ornament }?): Picture
	local s, sx = grid.voxelSize, grid.sx
	local floor = math.floor(grid.sy * BUST)
	local wide, high = sx + 2 * BESIDE, grid.sy - floor + ABOVE
	local cells: Cells, far: { number } = table.create(wide * high, false), table.create(wide * high, math.huge)
	-- it looks along -Z, so its right hand is on the left
	for _, idx in grid:occupied() do
		local at = grid:center(idx)
		local x, y, z = math.floor(at.X / s), math.floor(at.Y / s), at.Z
		local cell = (grid.sy + ABOVE - 1 - y) * wide + (sx - 1 - x + BESIDE) + 1
		if y >= floor and z < far[cell] then
			local look = assert(grid.look, "a body without paint")
			local color = look.palette[buffer.readu8(grid.paint, idx)].color
			local behind = math.floor(z / (grid.sz * s) * 4) / 3 -- in few steps: else hardly two cells would be of one colour
			cells[cell], far[cell] = color:Lerp(Color3.new(), DEEP * math.clamp(behind, 0, 1)), z
		end
	end
	local view = CFrame.fromMatrix(Vector3.new((sx + BESIDE) * s, (grid.sy + ABOVE) * s, 0), -Vector3.xAxis, -Vector3.yAxis, Vector3.zAxis)
	local boxes: { Box } = {}
	for i, ornament in ornaments or {} :: { Dress.Ornament } do
		boxes[i] = boxOf(ornament.spec.size, ornament.offset, ornament.spec.color, view)
	end
	put(boxes, cells, far, wide, high, s)
	return merged(cells, wide, high)
end

-- A weapon from its flat side, its point to the right; nil: it has no model.
function Portrait.weapon(id: string, look: string?): Picture?
	local parts = WeaponModel.specs(id, look)
	if not parts then
		return nil
	end
	-- -Z runs along it, +X leads the swing: the point to the right, the edge that strikes up
	local view = CFrame.fromMatrix(Vector3.zero, -Vector3.yAxis, Vector3.zAxis, -Vector3.xAxis)
	local function boxesIn(space: CFrame): ({ Box }, Vector3)
		local boxes: { Box }, corner = {}, { near = Vector3.one * math.huge, far = Vector3.one * -math.huge }
		for i, spec in parts do
			local box = boxOf(spec.size, (CFrame.new :: any)(table.unpack(spec.cf)), spec.color, space)
			boxes[i], corner.near, corner.far = box, corner.near:Min(box.near), corner.far:Max(box.far)
		end
		return boxes, if space == view then corner.near else corner.far
	end
	local _, near = boxesIn(view)
	local boxes, size = boxesIn(CFrame.new(-near.X, -near.Y, 0) * view)
	local wide, high = math.ceil(size.X / GRAIN), math.ceil(size.Y / GRAIN)
	local cells: Cells = table.create(wide * high, false)
	put(boxes, cells, table.create(wide * high, math.huge), wide, high, GRAIN)
	return merged(cells, wide, high)
end

return Portrait
