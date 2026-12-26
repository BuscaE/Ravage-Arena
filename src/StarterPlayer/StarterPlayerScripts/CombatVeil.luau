--!strict
-- Lets the player see through what stands between the lens and the fight: pieces of the arena (Veil says which), and the own
-- body when the lens has no room and comes too near to it. Only on this screen.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Veil = require(ReplicatedStorage.VoxelNet.Veil)

local LOOK = 0.5 -- seconds between two looks for pieces: barricades break and stand up again
-- Coals and flames shine by themselves: as see-through as stone they would still hang bright in front of the fight.
local GLOWING = 0.95 / Veil.CLEAR
local HALF = 0.5 -- transparency of the own body when it is in the way
local STEP = 0.05 -- a smaller change of it is not worth hundreds of parts

type Piece = { box: Veil.Box, veil: Veil.Veil, count: number, parts: { BasePart }, glowing: { Instance }, shown: number } -- count: of all that is in the model
type Fields = {
	find: () -> { any }, pieces: { [any]: Piece }, looked: number,
	body: Instance?, bodyShown: number,
	models: { Instance }, -- all pieces: no ray of the camera stops at them
}

local CombatVeil = {}
CombatVeil.__index = CombatVeil
export type CombatVeil = typeof(setmetatable({} :: Fields, CombatVeil))

function CombatVeil.new(find: (() -> { any })?): CombatVeil
	return setmetatable({
		find = find or function(): { any }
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
