--!strict
-- Draws the ornaments of a skin (VoxelCore/Dress) on bodies and on the pieces cut from them. Only on this screen: no blade
-- meets them and no ray stops at them. One goes in the moment one of the cells it lies on is gone, cut open or cracked;
-- with a limb that comes off go those that lie wholly on it. What shines on a living body goes dark with whatever leaves it: an
-- arm on the ground that went on glowing would look alive, and somebody would strike at it.

local Core = script.Parent.Parent.VoxelCore
local Dress = require(Core.Dress)
local Styles = require(script.Parent.Styles)
local VoxelGrid = require(Core.VoxelGrid)
local VoxelView = require(Core.VoxelView)
local WeaponModel = require(Core.WeaponModel)

type Sound = (idx: number) -> boolean -- whether a cell of the body is there, and sound
type Fields = {
	dress: Dress.Dress, hung: { [number]: BasePart },
	cold: Color3, -- of what has gone dark
	low: Color3?, glow: { [number]: Color3 }, depth: number, -- of the ornaments that breathe, at their brightest; and how far down they are now
	smoke: ParticleEmitter?,
}

local Adorn = {}
Adorn.__index = Adorn
export type Adorn = typeof(setmetatable({} :: Fields, Adorn))

Adorn.LOOSE = 12 -- that were struck off and lie about; of more the oldest go
Adorn.SECONDS = 8 -- each lies there, the last half second fading away
local FADE = 0.5
local STILL, LOOK = 0.5, 0.2 -- studs/s, and seconds: as slow as that twice in a row, and it is at rest
local PACE, LIFT = 14, 9 -- studs/s it flies off with, along the blow at the most, and up
local COOLING = 0.5 -- seconds; with one long frame more it is 0.6
-- Smoke: a second of life, so as many at a time as there come in one, none higher than RISE and half its size, and thin: it
-- stands between its owner's lens and the opponent.
local SMOKE, RISE, WIDE, THIN = 8, 0.8, 0.6, 0.78
local GROUP = "Voxel" -- as the pieces (PlayerBinding.VOXEL_GROUP): it falls on the ground and runs into nobody

local function make(spec: Dress.Spec): BasePart
	local part = WeaponModel.parts({ spec })[1].part
	part.Name = "Ornament"
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.CollisionGroup = GROUP
	part.Massless, part.RootPriority = true, -127 -- the body carries it, never the other way round
	return part
end

local function weld(part: BasePart, to: BasePart, offset: CFrame)
	local held = part:FindFirstChildOfClass("Weld") or Instance.new("Weld")
	part.CFrame = to.CFrame * offset
	held.Part0, held.Part1, held.C0 = to, part, offset
	held.Parent = part
end

-- What the skin has besides its shape, and the colour that its glow goes dark in.
local function entryOf(dress: Dress.Dress): (Styles.Body?, Color3)
	local look = dress.whole.look
	local entry = if look and look.skin then Styles.bodies[look.skin] else nil
	return entry, if entry then entry.cold else Styles.COLD
end

local function shines(part: BasePart): boolean
	return part.Material == Enum.Material.Neon
end

local function dark(part: BasePart, cold: Color3)
	part.Color, part.Material = cold, Enum.Material.Slate
end

-- It is not on a living body any more. From now on, and for good, also if it is struck off while it goes dark.
local cooling: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function cool(part: BasePart, cold: Color3)
	local smoke = part:FindFirstChildOfClass("ParticleEmitter")
	if smoke then
		smoke:Destroy()
	end
	if not shines(part) or cooling[part] then
		return
	end
	cooling[part] = true
	local from, began = part.Color, os.clock()
	task.spawn(function()
		while part.Parent do
			local share = (os.clock() - began) / COOLING
			if share >= 1 then
				dark(part, cold)
				return
			end
			part.Color = from:Lerp(cold, share)
			task.wait()
		end
	end)
end

local function smokeOn(part: BasePart, color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Enabled, e.Rate, e.Lifetime = false, SMOKE, NumberRange.new(1)
	e.EmissionDirection, e.Speed, e.SpreadAngle = Enum.NormalId.Top, NumberRange.new(RISE * 0.7, RISE), Vector2.new(5, 5)
	e.Size = NumberSequence.new(WIDE * 0.4, WIDE)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, THIN), NumberSequenceKeypoint.new(1, 1) })
	e.Color, e.LightEmission, e.LightInfluence = ColorSequence.new(color), 0, 1
	e.Parent = part
	return e
end

-- The life of one that was struck off. Once it is at rest it is held there, so that the engine has nothing to do with it.
local function lie(part: BasePart)
	local ends, still = os.clock() + Adorn.SECONDS, 0
	while part.Parent do
		local left = ends - os.clock()
		if left <= 0 then
			part:Destroy()
		elseif left < FADE then
			part.LocalTransparencyModifier = 1 - left / FADE
			task.wait()
		else
			still = if part.AssemblyLinearVelocity.Magnitude < STILL then still + 1 else 0
			part.Anchored = still >= 2
			task.wait(LOOK)
		end
	end
end

local loose: { BasePart } = {}
local function fly(part: BasePart, velocity: Vector3, parent: Instance)
	for i = #loose, 1, -1 do
		if not loose[i].Parent then
			table.remove(loose, i)
		end
	end
	if #loose >= Adorn.LOOSE then
		(table.remove(loose, 1) :: BasePart):Destroy()
	end
	table.insert(loose, part)
	part:ClearAllChildren()
	part.LocalTransparencyModifier = 0
	part.Massless, part.CanCollide = false, true
	part.Parent = parent
	local along = if velocity.Magnitude > PACE then velocity.Unit * PACE else velocity
	part.AssemblyLinearVelocity = along + Vector3.yAxis * LIFT
	part.AssemblyAngularVelocity = Vector3.new(along.Z, 6, -along.X)
	task.spawn(lie, part)
end

-- On a whole or wounded body that this client draws. nil: its kit has none.
function Adorn.body(dress: Dress.Dress?, grid: VoxelGrid.VoxelGrid, view: VoxelView.VoxelView): Adorn?
	if not dress then
		return nil
	end
	local entry, cold = entryOf(dress)
	local self: Adorn = setmetatable({
		dress = dress, hung = {}, cold = cold, low = entry and entry.low, glow = {}, depth = 0, smoke = nil,
	} :: Fields, Adorn)
	for i, ornament in dress.ornaments do
		if Dress.holds(ornament, function(idx: number): boolean
			return grid:isOccupied(idx) and buffer.readu8(grid.mark, idx) == 0
		end) then
			local part = make(ornament.spec)
			weld(part, view:carrier(ornament.bone), ornament.offset)
			part.Parent = view.model
			self.hung[i] = part
			if entry and entry.low and shines(part) then
				self.glow[i] = part.Color
			end
			if entry and entry.smoke and entry.smoke.on == ornament.spec.name then
				self.smoke = smokeOn(part, entry.smoke.color)
			end
		end
	end
	return self
end

-- How far down its breath is, 0 its full light, 1 its lowest, and whether there is smoke.
function Adorn.shine(self: Adorn, depth: number, smokes: boolean)
	local low = self.low
	if low and depth ~= self.depth then
		self.depth = depth
		for i, c in self.glow do
			local part = self.hung[i]
			if part then
				part.Color = c:Lerp(low, depth)
			end
		end
	end
	local smoke = self.smoke
	local from = smoke and smoke.Parent :: BasePart?
	if smoke and from then
		smoke.Enabled = smokes and from.LocalTransparencyModifier < 0.5 -- not out of a head that is not there for this lens
	end
end

-- The body dies: all that shines on it goes dark, also on the drawing that is left until its pieces are here.
function Adorn.leave(self: Adorn)
	table.clear(self.glow)
	for _, part in self.hung do
		cool(part, self.cold)
	end
end

-- These cells of the body have gone or are not sound any more. limbs: a drawing of what came off whole, and its cells: what
-- lies on them alone goes along with it. The rest flies off, into parent.
function Adorn.struck(self: Adorn, grid: VoxelGrid.VoxelGrid, changed: { number }, velocity: Vector3, parent: Instance, limbs: { view: VoxelView.VoxelView, cells: { number } }?)
	local touched: { [number]: boolean } = {}
	for _, idx in changed do
		for _, i in self.dress.over[idx] or {} do
			touched[i] = self.hung[i] ~= nil or nil
		end
	end
	if not next(touched) then
		return
	end
	local off: { [number]: boolean }, gone: { [number]: boolean } = {}, {}
	for _, idx in if limbs then limbs.cells else {} do
		off[idx] = true
	end
	for _, idx in changed do
		gone[idx] = not off[idx] and not grid:isOccupied(idx)
	end
	local function soundOff(idx: number): boolean -- in what came off, and no cut surface there
		if not off[idx] or buffer.readu8(grid.mark, idx) ~= 0 then
			return false
		end
		for _, side in grid.offsets do
			if gone[idx + side] then
				return false
			end
		end
		return true
	end
	for i in touched do
		local ornament, part = self.dress.ornaments[i], self.hung[i]
		self.hung[i] = nil
		if limbs and Dress.holds(ornament, soundOff) then
			weld(part, limbs.view:carrier(ornament.bone), ornament.offset)
			part.Parent = limbs.view.model
		else
			fly(part, velocity, parent)
		end
		cool(part, self.cold)
	end
end

-- Pieces -------------------------------------------------------------------------------------------------------
-- Severed limbs and corpses are the engine's: their boxes say which cells they have (VoxelView names them after their first
-- one) and, by their colour, whether these are sound.
local function firstOf(part: Instance): Vector3?
	local x, y, z = string.match(part.Name, "^V_(%d+)_(%d+)_(%d+)$")
	return if x and part:IsA("BasePart") then Vector3.new(tonumber(x), tonumber(y), tonumber(z)) else nil
end

local function cellsOf(piece: Instance, dress: Dress.Dress): { [number]: BasePart }
	local whole = dress.whole
	local shown: { [number]: BasePart } = {}
	for _, part in piece:GetChildren() do
		local at = firstOf(part)
		if not at then
			continue
		end
		local first, size = whole:index(at.X, at.Y, at.Z), (part :: BasePart).Size / whole.voxelSize
		for k = 0, math.round(size.Z) - 1 do
			for j = 0, math.round(size.Y) - 1 do
				for i = 0, math.round(size.X) - 1 do
					shown[first + i + whole.px * (j + whole.py * k)] = part :: BasePart
				end
			end
		end
	end
	return shown
end

local SAME = 1 / 400 -- of a colour; it travels in 255 steps
local function alike(a: Color3, b: Color3): boolean
	return math.abs(a.R - b.R) < SAME and math.abs(a.G - b.G) < SAME and math.abs(a.B - b.B) < SAME
end

export type Piece = { look: () -> (), clear: () -> (), hung: { [number]: BasePart } }

-- On a piece the engine brought. parent: where they are kept; not in the piece, whose parts are counted. look: once more, after
-- it has lost some of its boxes or got new ones.
function Adorn.piece(piece: Instance, dress: Dress.Dress, parent: Instance): Piece
	local hung: { [number]: BasePart } = {}
	local whole = dress.whole
	local _, cold = entryOf(dress)
	local function look()
		local shown, root = cellsOf(piece, dress), piece:FindFirstChild("GridRoot") :: BasePart?
		for i, ornament in dress.ornaments do
			local holds = root ~= nil and Dress.holds(ornament, function(idx: number): boolean
				local part = shown[idx]
				return part ~= nil and alike(part.Color, VoxelView.cellColor(whole, idx))
			end)
			if holds and not hung[i] then
				-- a box stands in the piece as its bone did, so it says where the rest of that bone was
				local host = shown[ornament.on[1]]
				local rest = CFrame.new((firstOf(host) :: Vector3) * whole.voxelSize + host.Size / 2)
				local part = make(ornament.spec)
				if shines(part) then -- the drawing before it was cooling already, and it must not light up again
					dark(part, cold)
				end
				weld(part, root :: BasePart, (root :: BasePart).CFrame:ToObjectSpace(host.CFrame) * rest:Inverse() * ornament.offset)
				part.Parent = parent
				hung[i] = part
			elseif hung[i] and not holds then
				hung[i]:Destroy()
				hung[i] = nil
			end
		end
	end
	look()
	return {
		look = look, hung = hung,
		clear = function()
			for _, part in hung do
				part:Destroy()
			end
			table.clear(hung)
		end,
	}
end

-- The same for as long as the piece is there. Returns what hangs on it, which changes with it.
function Adorn.follow(piece: Instance, dress: Dress.Dress, parent: Instance): { [number]: BasePart }
	local drawn, waiting = Adorn.piece(piece, dress, parent), false
	local function changed()
		if waiting then
			return -- the boxes of one blow come and go together
		end
		waiting = true
		task.defer(function()
			waiting = false
			if piece.Parent then
				drawn.look()
			end
		end)
	end
	piece.ChildAdded:Connect(changed)
	piece.ChildRemoved:Connect(changed)
	piece.AncestryChanged:Connect(function()
		if not piece.Parent then
			drawn.clear()
		end
	end)
	return drawn.hung
end

return Adorn
