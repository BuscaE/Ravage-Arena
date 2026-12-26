--!strict
--!native
--!optimize 2
-- Visual + collision representation derived from a VoxelGrid. Never read back as voxel truth.
-- Voxels are covered by box Parts welded to one invisible root part at the grid's minimum corner, so a structure
-- is a single rigid assembly. The boxes reproduce the voxel geometry exactly; nothing is approximated.
-- Mode "Greedy" merges neighbours that look the same into larger boxes. Mode "Voxel" makes one Part per voxel. Mode "Bare"
-- makes none: a body that nobody sees or touches as parts (the server's standing fighters) costs nothing until it is cut
-- up, and its pieces are then built in the mode of the world. Mode "Drawn" is "Greedy" for a body that is only looked at
-- (the clients' fighters): its carriers stand anchored on their own. The engine works through a whole assembly for each
-- weld that is changed, which costs four times as much as moving the carriers one by one.
--
-- Articulated structures get one invisible carrier part per bone, welded straight to the root with C0 = that bone's
-- pose. Boxes never span two bones. Carriers have no joints between them: the skeleton hierarchy exists only in
-- the rig data, so nothing here can act as a limb joint that breaks or holds a limb on.

local VoxelGrid = require(script.Parent.VoxelGrid)

export type Mode = "Greedy" | "Voxel" | "Bare" | "Drawn"
type Box = { x: number, y: number, z: number, sx: number, sy: number, sz: number, bone: number, part: Part, weld: Weld }
export type Poses = { [number]: CFrame } -- bone index -> rest space to structure space; missing = identity

local COLORS = {
	Color3.fromRGB(240, 200, 90), -- Head
	Color3.fromRGB(70, 120, 200), -- Torso
	Color3.fromRGB(90, 180, 120), -- LeftArm
	Color3.fromRGB(200, 90, 90), -- RightArm
	Color3.fromRGB(110, 90, 170), -- LeftLeg
	Color3.fromRGB(200, 130, 60), -- RightLeg
}

local VoxelView = {}
VoxelView.__index = VoxelView
VoxelView.COLORS = COLORS

function VoxelView.color(region: number): Color3
	return COLORS[(region - 1) % #COLORS + 1]
end

local CRACK = 0.55 -- brightness of a cracked voxel

-- What boxes may merge over: palette entry and crack for a painted body, else the region. Up to 9 bits.
local function lookOf(grid: VoxelGrid.VoxelGrid, idx: number): number
	local look = grid.look
	if not look then
		return buffer.readu8(grid.region, idx)
	end
	local mark = buffer.readu8(grid.mark, idx)
	return (if mark % 2 == 1 then look.flesh else buffer.readu8(grid.paint, idx)) + (if mark >= 2 then 256 else 0)
end

local function dress(part: Part, grid: VoxelGrid.VoxelGrid, key: number)
	local look = grid.look
	if not look then
		part.Color = VoxelView.color(key)
		return
	end
	local entry = look.palette[key % 256]
	part.Color = if key >= 256 then entry.color:Lerp(Color3.new(), 1 - CRACK) else entry.color
	part.Material = entry.material
end

function VoxelView.cellColor(grid: VoxelGrid.VoxelGrid, idx: number): Color3
	local look = grid.look
	return if look then look.palette[buffer.readu8(grid.paint, idx)].color else VoxelView.color(buffer.readu8(grid.region, idx))
end

type Fields = { model: Model, root: Part, mode: Mode, owner: { [number]: Box }, boxCount: number, poses: Poses, carriers: { [number]: Part }, carrierWelds: { [number]: Weld }, group: string }
export type VoxelView = typeof(setmetatable({} :: Fields, VoxelView))

local function frame(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.one * 0.05
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	return p
end

-- parent: nil to put the model in place after covering it; a whole body costs a quarter less that way.
function VoxelView.new(name: string, corner: CFrame, mode: Mode, anchored: boolean, parent: Instance?, poses: Poses?, collisionGroup: string?): VoxelView
	local model = Instance.new("Model")
	model.Name = name
	local root = frame("GridRoot")
	root.Anchored = anchored
	root.CFrame = corner
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = parent
	return setmetatable({ model = model, root = root, mode = mode, owner = {}, boxCount = 0, poses = poses or {}, carriers = {}, carrierWelds = {}, group = collisionGroup or "Default" } :: Fields, VoxelView)
end

function VoxelView.pose(self: VoxelView, bone: number): CFrame
	return self.poses[bone] or CFrame.identity
end

-- The part that boxes of this bone are welded to. Unposed bones use the root itself.
function VoxelView.carrier(self: VoxelView, bone: number): Part
	local pose = self.poses[bone]
	if not pose then
		return self.root
	end
	local part = self.carriers[bone]
	if not part then
		part = frame(`Bone_{bone}`)
		part.CFrame = self.root.CFrame * pose
		if self.mode == "Drawn" then
			part.Anchored = true
		else
			local weld = Instance.new("Weld")
			weld.Part0 = self.root
			weld.Part1 = part
			weld.C0 = pose
			weld.Parent = part
			self.carrierWelds[bone] = weld
		end
		part.Parent = self.model
		self.carriers[bone] = part
	end
	return part
end

-- Moves the whole representation to a new pose. Cost depends on bones, not voxels or boxes.
function VoxelView.setPoses(self: VoxelView, corner: CFrame, poses: Poses)
	self.poses = poses
	if self.mode == "Drawn" then
		local parts: { BasePart }, frames = { self.root }, { corner }
		for bone, part in self.carriers do
			table.insert(parts, part)
			table.insert(frames, corner * poses[bone])
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		return
	end
	self.root.CFrame = corner
	for bone, weld in self.carrierWelds do
		weld.C0 = poses[bone]
	end
end

local function boxOffset(b: Box, size: number): CFrame
	return CFrame.new((b.x + b.sx / 2) * size, (b.y + b.sy / 2) * size, (b.z + b.sz / 2) * size)
end

-- Covers exactly the given occupied cells with boxes. The list must be ascending.
function VoxelView.cover(self: VoxelView, grid: VoxelGrid.VoxelGrid, list: { number })
	if self.mode == "Bare" then
		return
	end
	-- look + 512*bone + 2^17*plate; 0 = done. Boxes merge only equal keys, and never a plate with what it lies on: their cut
	-- surfaces look the same, but a plate can fall off.
	local todo = buffer.create(grid.cells * 4)
	for _, idx in list do
		local region = buffer.readu8(grid.region, idx)
		buffer.writeu32(todo, idx * 4, lookOf(grid, idx) + 512 * buffer.readu8(grid.bone, idx) + (if region >= VoxelGrid.PLATE then 131072 * region else 0))
	end
	local px, pxy = grid.px, grid.px * grid.py
	local size = grid.voxelSize
	local corner = self.root.CFrame
	local greedy = self.mode ~= "Voxel"

	for _, idx in list do
		local region = buffer.readu32(todo, idx * 4)
		if region == 0 then
			continue
		end
		local sx, sy, sz = 1, 1, 1
		if greedy then
			while buffer.readu32(todo, (idx + sx) * 4) == region do
				sx += 1
			end
			local grow = true
			while grow do
				for i = 0, sx - 1 do
					if buffer.readu32(todo, (idx + i + px * sy) * 4) ~= region then grow = false; break end
				end
				if grow then sy += 1 end
			end
			grow = true
			while grow do
				for j = 0, sy - 1 do
					for i = 0, sx - 1 do
						if buffer.readu32(todo, (idx + i + px * j + pxy * sz) * 4) ~= region then grow = false; break end
					end
					if not grow then break end
				end
				if grow then sz += 1 end
			end
		end

		local x, y, z = grid:coords(idx)
		local part = Instance.new("Part")
		local weld = Instance.new("Weld")
		local bone = region // 512 % 256
		local box: Box = { x = x, y = y, z = z, sx = sx, sy = sy, sz = sz, bone = bone, part = part, weld = weld }
		local offset = boxOffset(box, size)
		part.Name = `V_{x + grid.ox}_{y + grid.oy}_{z + grid.oz}`
		part.Size = Vector3.new(sx, sy, sz) * size
		dress(part, grid, region % 512)
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CanTouch = false
		if self.group ~= "Default" then
			part.CollisionGroup = self.group
		end
		part.CFrame = corner * self:pose(bone) * offset
		weld.Part0 = self:carrier(bone)
		weld.Part1 = part
		weld.C0 = offset
		weld.Parent = part
		part.Parent = self.model
		self.boxCount += 1

		for k = 0, sz - 1 do
			for j = 0, sy - 1 do
				for i = 0, sx - 1 do
					local c = idx + i + px * j + pxy * k
					buffer.writeu32(todo, c * 4, 0)
					self.owner[c] = box
				end
			end
		end
	end
end

-- Call after cells were destroyed or changed their look. Only boxes that contain one of them are rebuilt.
function VoxelView.refresh(self: VoxelView, grid: VoxelGrid.VoxelGrid, destroyed: { number })
	if self.mode == "Bare" then
		return
	end
	local owner = self.owner
	local survivors: { number } = {}
	local dirty: { [Box]: boolean } = {}
	local px, pxy = grid.px, grid.px * grid.py
	for _, idx in destroyed do
		local box = owner[idx]
		if box and not dirty[box] then
			dirty[box] = true
			local first = grid:index(box.x, box.y, box.z)
			for k = 0, box.sz - 1 do
				for j = 0, box.sy - 1 do
					for i = 0, box.sx - 1 do
						local c = first + i + px * j + pxy * k
						owner[c] = nil :: any
						if grid:isOccupied(c) then
							table.insert(survivors, c)
						end
					end
				end
			end
			box.part:Destroy()
			self.boxCount -= 1
		end
	end
	table.sort(survivors)
	self:cover(grid, survivors)
end

-- Hands the boxes covering list to another view whose grid was cropped by (dx,dy,dz) cells.
-- A box only ever contains connected cells, so it always belongs to exactly one component.
function VoxelView.transfer(self: VoxelView, grid: VoxelGrid.VoxelGrid, list: { number }, to: VoxelView, toGrid: VoxelGrid.VoxelGrid, dx: number, dy: number, dz: number)
	if self.mode == "Bare" then
		to:cover(toGrid, toGrid:occupied())
		return
	end
	local moved: { [Box]: boolean } = {}
	for _, idx in list do
		local box = self.owner[idx]
		local x, y, z = grid:coords(idx)
		if not moved[box] then
			moved[box] = true
			box.x -= dx; box.y -= dy; box.z -= dz
			box.weld.Part0 = to:carrier(box.bone)
			box.weld.C0 = boxOffset(box, grid.voxelSize)
			box.part.Parent = to.model
			self.boxCount -= 1
			to.boxCount += 1
		end
		self.owner[idx] = nil :: any
		to.owner[toGrid:index(x - dx, y - dy, z - dz)] = box
	end
end

-- Builds the parts of a body that had none.
function VoxelView.materialize(self: VoxelView, grid: VoxelGrid.VoxelGrid, mode: Mode)
	if self.mode == "Bare" then
		self.mode = mode
		self:cover(grid, grid:occupied())
	end
end

return VoxelView
