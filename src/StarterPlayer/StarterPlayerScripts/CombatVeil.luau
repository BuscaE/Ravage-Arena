--!strict
-- Lets the player see through what stands between the lens and the fight: pieces of the arena (Veil says which), the part of
-- another body that covers the own one, the same of what bodies have left behind, and the own body when the lens has no room and
-- comes too near to it. Only on this screen.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HazardMotion = require(ReplicatedStorage.VoxelNet.HazardMotion)
local Veil = require(ReplicatedStorage.VoxelNet.Veil)

local LOOK = 0.5 -- seconds between two looks for pieces: barricades break and stand up again
-- Coals and flames shine by themselves: as see-through as stone they would still hang bright in front of the fight.
local GLOWING = 0.95 / Veil.CLEAR
local HALF = 0.5 -- transparency of the own body when it is in the way
local STEP = 0.05 -- a smaller change of it is not worth hundreds of parts
local SIZE = 48 -- studs: larger than any body, as long as it has not been looked at
local SPECK = 0.2 -- studs: less than a voxel; the frames that the parts of a piece hang on, and nobody sees
local STRAIGHT = 0.9999 -- cosine of the angle below which two parts stand in the same frame
local SPEED = 6 -- per second: how fast a part of a body clears and becomes solid again
local BESIDE = 0.7 -- studs around something that shines within which the rest of the body has to be solid for it to shine

type Piece = { box: Veil.Box, veil: Veil.Veil, count: number, parts: { BasePart }, glowing: { Glow }, shown: number } -- count: of all that is in the model
-- box: where it shines; nil for what moves, and that is what is dangerous: its light is a warning, however close it is to the lens.
type Glow = { of: any, box: Veil.Box?, shown: number }
-- A part of a body, where it is in its bone, and how see-through it is now; -1: nobody has said yet. goal: and is to be.
-- around: of what shines by itself, the parts beside it.
type Cell = { part: BasePart, bone: number, at: Vector3, size: Vector3, amount: number, goal: number, around: { Cell }? }
-- held: what is in its hands.
type Body = { view: any, count: number, worn: number, cells: { Cell }, size: number, wide: number, busy: boolean, held: { [Instance]: Lying } }
-- What lies about: a corpse, a limb, a weapon. It is stiff, so its parts stand in as many frames as it has bones, for good.
type Lying = { root: BasePart, count: number, cells: { Cell }, frames: { CFrame }, size: number, wide: number, busy: boolean }
type Fields = {
	bodies: { [any]: Body }, lying: { [Instance]: Lying | false }, counted: number, -- false: not looked at yet
	worn: { [Instance]: { [any]: BasePart } }, -- what hangs on something that lies about, and is not in it (Adorn)
	find: () -> { any }, pieces: { [any]: Piece }, looked: number,
	body: Instance?, bodyShown: number,
	models: { Instance }, -- all pieces: no ray of the camera stops at them
}

local CombatVeil = {}
CombatVeil.__index = CombatVeil
export type CombatVeil = typeof(setmetatable({} :: Fields, CombatVeil))

function CombatVeil.new(find: (() -> { any })?): CombatVeil
	return setmetatable({
		bodies = {}, lying = {}, worn = {}, counted = 0, find = find or function(): { any }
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
local function glowingOf(model: Instance, parts: { BasePart }): { Glow }
	local glowing: { Glow } = {}
	local moves = model:HasTag(HazardMotion.TAG)
	local function add(of: Instance, where: Instance?)
		local box = if where and where:IsA("BasePart") and not moves then { at = where.CFrame, size = where.Size } else nil
		table.insert(glowing, { of = of, box = box, shown = 0 })
	end
	for i = #parts, 1, -1 do
		if parts[i].Material == Enum.Material.Neon then
			local part = table.remove(parts, i) :: BasePart
			add(part, part)
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			add(d, d:FindFirstAncestorWhichIsA("BasePart"))
		end
	end
	return glowing
end

-- lens: nil when the piece is let go of.
local function shine(piece: Piece, lens: Vector3?)
	for _, glow in piece.glowing do
		local amount = piece.shown * GLOWING
		if lens and glow.box then
			amount = math.max(amount, Veil.glares(glow.box, lens))
		end
		if amount ~= glow.shown and glow.of.Parent then
			glow.shown = amount
			glow.of.LocalTransparencyModifier = amount
		end
	end
end

local function clear(piece: Piece, amount: number, lens: Vector3?)
	piece.shown = amount
	show(piece.parts, amount)
	shine(piece, lens)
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

local function look(self: CombatVeil, lens: Vector3)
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
				if piece then
					for _, glow in new.glowing do
						glow.shown = -1 -- nobody knows: it may have been in the old one
					end
					clear(new, piece.shown, lens)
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
		look(self, lens)
	end
	for model, piece in self.pieces do
		local amount = Veil.step(piece.veil, body ~= nil and Veil.covers(piece.box, lens, body, foe), dt)
		if model.Parent == nil then
			clear(piece, 0)
			self.pieces[model] = nil
		elseif amount ~= piece.shown then
			clear(piece, amount, lens)
		else
			shine(piece, lens)
		end
	end
end

local function solid(cells: { Cell })
	for _, cell in cells do
		if cell.amount ~= 0 and cell.part.Parent then
			cell.part.LocalTransparencyModifier = 0
		end
	end
end
local function forget(body: Body)
	solid(body.cells)
	for _, held in body.held do
		solid(held.cells)
	end
end

-- What shines goes with what is around it: the heart of the Colossus hung in the air when only the chest before it had cleared.
-- It comes last in the list, for it asks the others.
local function shining(cells: { Cell }): { Cell }
	local dull: { Cell }, bright: { Cell } = {}, {}
	for _, cell in cells do
		table.insert(if cell.part.Material == Enum.Material.Neon then bright else dull, cell)
	end
	for _, one in bright do
		local around: { Cell } = {}
		for _, cell in dull do
			if cell.bone == one.bone then
				local gap = (cell.at - one.at):Abs() - (cell.size + one.size) / 2
				if math.max(gap.X, gap.Y, gap.Z) < BESIDE then
					table.insert(around, cell)
				end
			end
		end
		one.around = around
	end
	return table.move(bright, 1, #bright, #dull + 1, dull)
end

local function size(list: { [any]: any }?): number
	local n = 0
	for _ in list or {} do
		n += 1
	end
	return n
end

-- The parts of a fighter as ClientWorld draws it, with the ornaments it wears. before: what was known of the same body until a wound changed it.
local function bodyOf(f: any, before: Body?): Body
	local known: { [BasePart]: number } = {}
	if before then
		for _, cell in before.cells do
			known[cell.part] = cell.amount
		end
	end
	local grid, unit = f.grid, f.grid.voxelSize
	local cells: { Cell }, seen: { [any]: boolean } = {}, {}
	for _, b in f.view.owner do
		if not seen[b] then
			seen[b] = true
			local whole = Vector3.new(b.sx, b.sy, b.sz) * unit
			table.insert(cells, {
				part = b.part, bone = b.bone, at = Vector3.new(b.x, b.y, b.z) * unit + whole / 2, size = whole, amount = known[b.part] or -1, goal = 0,
			})
		end
	end
	local hung = if f.adorn then f.adorn.hung else nil
	for i, part in hung or {} do
		local ornament = f.adorn.dress.ornaments[i]
		table.insert(cells, {
			part = part, bone = ornament.bone, at = ornament.offset.Position, size = Vector3.one * math.max(part.Size.X, part.Size.Y, part.Size.Z), amount = known[part] or -1, goal = 0,
		})
	end
	return {
		view = f.view, count = f.view.boxCount, worn = size(hung), cells = shining(cells), busy = true, held = if before then before.held else {},
		size = Vector3.new(grid.sx, grid.sy, grid.sz).Magnitude * unit * 2, -- however it is turned
		wide = Veil.wide(grid.sy * unit),
	}
end

-- One frame of some parts that clear one by one. frameOf: where a bone is; spared: the bones that never clear as far as the
-- rest. halves: whether what is close beside the player clears half. Returns whether any of them is still see-through.
local function clearing(cells: { Cell }, window: Veil.Window?, wide: number, frameOf: (bone: number) -> CFrame, spared: { [number]: boolean }?, halves: boolean, dt: number): boolean
	local windows: { [number]: Veil.Window } = {} -- of each bone
	local busy, most = false, SPEED * dt
	for _, cell in cells do
		local goal = 0
		if window then
			local own = windows[cell.bone]
			if not own then
				own = Veil.into(window, frameOf(cell.bone))
				windows[cell.bone] = own
			end
			goal = Veil.through(own, cell.at, cell.size, wide)
			local around = cell.around
			if around and cell.part.Material ~= Enum.Material.Neon then -- it has gone out meanwhile (Adorn), and never burns again
				around, cell.around = nil, nil
			end
			for _, beside in around or {} do
				goal = math.max(goal, beside.goal)
			end
			if spared and spared[cell.bone] then
				goal = math.min(goal, Veil.RIM)
			elseif goal == Veil.RIM and not halves then
				goal = 0
			elseif goal > 0 and around then
				goal = math.max(goal, Veil.BODY) -- half of it is still a lamp
			end
		end
		cell.goal = goal
		local amount = cell.amount
		if amount < 0 then
			amount = goal -- new: where it was cut there was a clear part a moment ago
		elseif amount ~= goal then
			amount += math.clamp(goal - amount, -most, most)
		end
		if amount ~= cell.amount then
			cell.amount = amount
			cell.part.LocalTransparencyModifier = amount
		end
		busy = busy or amount ~= 0
	end
	return busy
end

local ALL: { [number]: boolean } = setmetatable({}, {
	__index = function(): boolean
		return true
	end,
}) :: any

-- Something stiff that somebody holds or that lies about, one frame on.
local function stiff(thing: Lying, window: Veil.Window?, spared: { [number]: boolean }?, dt: number): boolean
	local stands, frames = thing.root.CFrame, thing.frames
	return clearing(thing.cells, window, thing.wide, function(bone: number): CFrame
		return stands * frames[bone]
	end, spared, false, dt)
end

local lyingOf: (model: Instance, cells: { Cell }?, worn: { [any]: BasePart }?) -> Lying | false

-- What a fighter holds. What it strikes with is to be seen.
local function hands(body: Body, f: any, window: Veil.Window?, strikes: boolean, dt: number): boolean
	local busy = false
	for model in body.held do
		if model ~= f.weapon and model ~= f.off then
			body.held[model] = nil -- it lies about now, see lies; or it is gone
		end
	end
	for _, model in { f.weapon or false, f.off or false } :: { any } do
		local held: Lying | false = if model then body.held[model] or false else false
		if model and not held and window then
			held = lyingOf(model)
		end
		if held then
			body.held[model] = held
			busy = stiff(held, window, if strikes then ALL else nil, dt) or busy
		end
	end
	return busy
end

-- Each frame. fighters: as ClientWorld keeps them; seen: the one that the camera is with; striking: the bones that a fighter
-- strikes with now. What strikes never clears as far as the rest.
function CombatVeil.others(self: CombatVeil, lens: Vector3, seen: any?, fighters: { [any]: any }, striking: (f: any) -> { [number]: boolean }?, dt: number)
	for f, body in self.bodies do
		for model, held in body.held do
			if model ~= f.weapon and model ~= f.off and model.Parent then
				self:lies(model, held.cells) -- out of the hand, and as clear as it was there
			end
		end
		if f.view ~= body.view and body.view.model.Parent then
			self:lies(body.view.model, body.cells) -- it has died, and is still drawn until its pieces are here
			self.bodies[f] = nil
		elseif f.view ~= body.view or f == seen or fighters[f.id] ~= f then
			forget(body)
			self.bodies[f] = nil
		end
	end
	local window = if seen and seen.alive then Veil.window(lens, Veil.stands(seen.state)) else nil
	for _, f in fighters do
		if not f.view or f == seen then
			continue
		end
		local body = self.bodies[f]
		-- from the ground, so with room for all of it
		local close = window ~= nil and Veil.through(window, f.state.frame.Position, Vector3.one * (if body then body.size else SIZE), if body then body.wide else 1) > 0
		if not close and (not body or not body.busy) then
			continue
		end
		if not body or body.count ~= f.view.boxCount or body.view ~= f.view or body.worn ~= size(if f.adorn then f.adorn.hung else nil) then
			body = bodyOf(f, body)
			self.bodies[f] = body
		end
		local corner, poses = f.corner, f.poses
		local strikes = if close then striking(f) else nil
		local busy = clearing(body.cells, if close then window else nil, body.wide, function(bone: number): CFrame
			local pose = poses[bone]
			return if pose then corner * pose else corner
		end, strikes, true, dt)
		body.busy = hands(body, f, if close then window else nil, strikes ~= nil, dt) or busy
	end
	self:remains(window, dt)
end

function lyingOf(model: Instance, cells: { Cell }?, worn: { [any]: BasePart }?): Lying | false
	local root = if model:IsA("Model") and model.PrimaryPart then model.PrimaryPart else model:FindFirstChildWhichIsA("BasePart", true)
	if not root then
		return false
	end
	local known: { [BasePart]: number } = {}
	for _, cell in cells or {} do
		known[cell.part] = cell.amount
	end
	local out: Lying = { root = root, count = #model:GetDescendants() + size(worn), cells = {}, frames = {}, size = 0, wide = 1, busy = true }
	local low, high = Vector3.zero, Vector3.zero
	local parts = partsOf(model)
	for _, part in worn or {} do
		table.insert(parts, part)
	end
	for _, part in parts do
		if part.Transparency >= 1 or part.Size.Magnitude < SPECK then
			continue
		end
		local at = root.CFrame:ToObjectSpace(part.CFrame)
		local bone = 0
		for i, frame in out.frames do
			if frame.LookVector:Dot(at.LookVector) > STRAIGHT and frame.UpVector:Dot(at.UpVector) > STRAIGHT then
				bone = i
				break
			end
		end
		if bone == 0 then
			table.insert(out.frames, at.Rotation)
			bone = #out.frames
		end
		table.insert(out.cells, { part = part, bone = bone, at = out.frames[bone]:PointToObjectSpace(at.Position), size = part.Size, amount = known[part] or -1, goal = 0 })
		local half = Vector3.one * part.Size.Magnitude / 2
		low, high = low:Min(at.Position - half) :: Vector3, high:Max(at.Position + half) :: Vector3
	end
	out.cells = shining(out.cells)
	local whole = high - low
	out.size = 2 * math.max(low.Magnitude, high.Magnitude)
	out.wide = Veil.wide(math.max(whole.X, whole.Y, whole.Z))
	return out
end

-- From now on this lies about and is in sight. cells: how far its parts are clear already.
function CombatVeil.lies(self: CombatVeil, model: Instance, cells: { any }?)
	if self.lying[model] == nil then
		self.lying[model] = if cells then lyingOf(model, cells) else false
	end
end

-- Something that lies about wears these.
function CombatVeil.wears(self: CombatVeil, model: Instance, parts: { [any]: BasePart })
	self.worn[model] = parts
end

function CombatVeil.remains(self: CombatVeil, window: Veil.Window?, dt: number)
	self.counted += dt
	local count = self.counted >= LOOK
	self.counted = if count then 0 else self.counted
	for model, was in self.lying do
		if not model.Parent then
			self.lying[model], self.worn[model] = nil, nil
			continue
		end
		local now, worn = was, self.worn[model]
		if not now or not now.root:IsDescendantOf(model) or (count and now.count ~= #model:GetDescendants() + size(worn)) then
			now = lyingOf(model, if now then now.cells else nil, worn) -- it has been struck again, or not all of it was here
			self.lying[model] = now
		end
		if now then
			local close = window ~= nil and Veil.through(window, now.root.CFrame.Position, Vector3.one * now.size, now.wide) > 0
			if close or now.busy then
				now.busy = stiff(now, if close then window else nil, nil, dt)
			end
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
