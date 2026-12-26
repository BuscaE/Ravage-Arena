--!strict
-- Lets the player see through what stands between the lens and the fight: pieces of the arena (Veil says which), the part of
-- another body that covers the own one, and the own body when the lens has no room and comes too near to it. Only on this screen.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Veil = require(ReplicatedStorage.VoxelNet.Veil)

local LOOK = 0.5 -- seconds between two looks for pieces: barricades break and stand up again
-- Coals and flames shine by themselves: as see-through as stone they would still hang bright in front of the fight.
local GLOWING = 0.95 / Veil.CLEAR
local HALF = 0.5 -- transparency of the own body when it is in the way
local STEP = 0.05 -- a smaller change of it is not worth hundreds of parts
local SIZE = 48 -- studs: larger than any body, as long as it has not been looked at
local SPEED = 6 -- per second: how fast a part of a body clears and becomes solid again

type Piece = { box: Veil.Box, veil: Veil.Veil, count: number, parts: { BasePart }, glowing: { Instance }, shown: number } -- count: of all that is in the model
-- A part of a body, where it is in its bone, and how see-through it is now; -1: nobody has said yet.
type Cell = { part: BasePart, bone: number, at: Vector3, size: Vector3, amount: number }
type Body = { view: any, count: number, cells: { Cell }, size: number, busy: boolean }
type Fields = {
	bodies: { [any]: Body },
	find: () -> { any }, pieces: { [any]: Piece }, looked: number,
	body: Instance?, bodyShown: number,
	models: { Instance }, -- all pieces: no ray of the camera stops at them
}

local CombatVeil = {}
CombatVeil.__index = CombatVeil
export type CombatVeil = typeof(setmetatable({} :: Fields, CombatVeil))

function CombatVeil.new(find: (() -> { any })?): CombatVeil
	return setmetatable({
		bodies = {}, find = find or function(): { any }
			return CollectionService:GetTagged(Veil.TAG)
		end, pieces = {}, looked = math.huge, body = nil, bodyShown = 0, models = {},
	} :: Fields, CombatVeil)
end

local function show(parts: { any }, amount: number)
	for _, part in parts do
		if part.Parent then -- else it is gone: arenas are taken down in the middle of a match
			part.LocalTransparencyModifier = amount
		end
	end
end

local function partsOf(model: Instance): { BasePart }
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	return parts
end

-- What of a piece shines by itself, taken out of its parts.
local function glowingOf(model: Instance, parts: { BasePart }): { Instance }
	local glowing: { Instance } = {}
	for i = #parts, 1, -1 do
		if parts[i].Material == Enum.Material.Neon then
			table.insert(glowing, table.remove(parts, i) :: BasePart)
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			table.insert(glowing, d)
		end
	end
	return glowing
end

local function clear(piece: Piece, amount: number)
	show(piece.parts, amount)
	show(piece.glowing, amount * GLOWING)
end

-- What stands for the piece: the largest of its parts that bodies meet.
local function boxOf(parts: { BasePart }): Veil.Box?
	local best, most = nil, 0
	for _, part in parts do
		local size = part.Size
		local volume = size.X * size.Y * size.Z
		if part.CanCollide and volume > most then
			best, most = part, volume
		end
	end
	return if best then { at = best.CFrame, size = best.Size } else nil
end

local function look(self: CombatVeil)
	local there: { [any]: boolean } = {}
	table.clear(self.models)
	for _, model in self.find() do
		if not model.Parent then
			continue
		end
		there[model] = true
		table.insert(self.models, model)
		local piece, count = self.pieces[model], #model:GetDescendants()
		if not piece or piece.count ~= count then -- the parts of an arena arrive one by one
			local parts = partsOf(model)
			local box = boxOf(parts)
			if box then
				local new: Piece = { box = box, veil = if piece then piece.veil else Veil.new(), count = count, parts = parts, glowing = glowingOf(model, parts), shown = 0 }
				self.pieces[model] = new
				if piece and piece.shown > 0 then
					new.shown = piece.shown
					clear(new, new.shown)
				end
			end
		end
	end
	for model, piece in self.pieces do
		if not there[model] then -- broken: its planks fly on, and they are solid; or gone with its arena
			clear(piece, 0)
			self.pieces[model] = nil
		end
	end
end

-- Each frame. lens: where the camera is; body, foe: the middle of the own body, if there is one, and of the nearest opponent.
function CombatVeil.frame(self: CombatVeil, lens: Vector3, body: Vector3?, foe: Vector3?, dt: number)
	self.looked += dt
	if self.looked >= LOOK then
		self.looked = 0
		look(self)
	end
	for model, piece in self.pieces do
		local amount = Veil.step(piece.veil, body ~= nil and Veil.covers(piece.box, lens, body, foe), dt)
		if model.Parent == nil then
			clear(piece, 0)
			self.pieces[model] = nil
		elseif amount ~= piece.shown then
			piece.shown = amount
			clear(piece, amount)
		end
	end
end

local function forget(body: Body)
	for _, cell in body.cells do
		if cell.amount ~= 0 and cell.part.Parent then
			cell.part.LocalTransparencyModifier = 0
		end
	end
end

-- The parts of a fighter as ClientWorld draws it. before: what was known of the same body until a wound changed it.
local function bodyOf(f: any, before: Body?): Body
	local known: { [BasePart]: number } = {}
	if before then
		for _, cell in before.cells do
			known[cell.part] = cell.amount
		end
	end
	local grid, size = f.grid, f.grid.voxelSize
	local cells: { Cell }, seen: { [any]: boolean } = {}, {}
	for _, b in f.view.owner do
		if not seen[b] then
			seen[b] = true
			local whole = Vector3.new(b.sx, b.sy, b.sz) * size
			table.insert(cells, {
				part = b.part, bone = b.bone, at = Vector3.new(b.x, b.y, b.z) * size + whole / 2, size = whole, amount = known[b.part] or -1,
			})
		end
	end
	return {
		view = f.view, count = f.view.boxCount, cells = cells, busy = true,
		size = Vector3.new(grid.sx, grid.sy, grid.sz).Magnitude * size * 2, -- however it is turned
	}
end

-- Each frame. fighters: as ClientWorld keeps them; seen: the one that the camera is with; striking: the bones that a fighter
-- strikes with now. What strikes never clears as far as the rest.
function CombatVeil.others(self: CombatVeil, lens: Vector3, seen: any?, fighters: { [any]: any }, striking: (f: any) -> { [number]: boolean }?, dt: number)
	for f, body in self.bodies do
		if f.view ~= body.view or f == seen or fighters[f.id] ~= f then
			forget(body) -- what is left of it lies about, and that is solid
			self.bodies[f] = nil
		end
	end
	local window = if seen and seen.alive then Veil.window(lens, seen.state.frame.Position) else nil
	for _, f in fighters do
		if not f.view or f == seen then
			continue
		end
		local body = self.bodies[f]
		local close = window ~= nil and Veil.through(window, f.state.frame.Position, Vector3.one * (if body then body.size else SIZE)) > 0 -- from the ground, so with room for all of it
		if not close and (not body or not body.busy) then
			continue
		end
		if not body or body.count ~= f.view.boxCount or body.view ~= f.view then
			body = bodyOf(f, body)
			self.bodies[f] = body
		end
		local bones = if close then striking(f) else nil
		local corner, poses = f.corner, f.poses
		local windows: { [number]: Veil.Window } = {} -- of each bone
		body.busy = false
		for _, cell in body.cells do
			local goal = 0
			if window and close then
				local own = windows[cell.bone]
				if not own then
					local pose = poses[cell.bone]
					own = Veil.into(window, if pose then corner * pose else corner)
					windows[cell.bone] = own
				end
				goal = Veil.through(own, cell.at, cell.size)
				if bones and bones[cell.bone] then
					goal = math.min(goal, Veil.RIM)
				end
			end
			local amount = cell.amount
			if amount < 0 then
				amount = goal -- new: where it was cut there was a clear part a moment ago
			elseif amount ~= goal then
				local most = SPEED * dt
				amount += math.clamp(goal - amount, -most, most)
			end
			if amount ~= cell.amount then
				cell.amount = amount
				cell.part.LocalTransparencyModifier = amount
			end
			body.busy = body.busy or amount ~= 0
		end
	end
end

-- The own body as it is drawn. amount: 0..1, how much it is in the way.
function CombatVeil.own(self: CombatVeil, body: Instance?, amount: number)
	local wanted = math.round(math.clamp(amount, 0, 1) * HALF / STEP) * STEP
	if self.body == body and wanted == self.bodyShown and wanted == 0 then
		return
	end
	-- as long as it is see-through, in every frame: a wound makes new parts
	self.body, self.bodyShown = body, wanted
	if body then
		show(partsOf(body), wanted)
	end
end

return CombatVeil
