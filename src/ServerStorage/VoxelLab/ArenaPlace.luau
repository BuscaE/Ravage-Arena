--!strict
-- The arena as a place: builds it from the set pieces (ArenaPlan says what stands where) and moves what moves in it. The
-- gates open and shut on call, the barricades break under heavy blows, charges and giants, and stand again after mend.
--
-- What bodies and blades meet is few and plain: the walls, one box for every pillar, barricade, brazier and shut gate. All
-- the rest can neither be touched nor be hit by a ray. The server does not move a gate's bars, because an anchored part
-- that it moves arrives in jerks: it writes down when the gate began to move (attributes Up and Since of the gate), and the
-- clients slide the bars by GateMotion.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GateMotion = require(ReplicatedStorage.VoxelNet.GateMotion)
local Places = require(script.Parent.Encounters.Places)
local ArenaLight = require(script.Parent.ArenaLight)
local ArenaPiece = require(script.Parent.ArenaPiece)
local ArenaPlan = require(script.Parent.ArenaPlan)

-- Something that whoever walks has to go round. breaks: it may be gone later, and with it its entry in the list.
export type Solid = { position: Vector3, radius: number, height: number, breaks: boolean, top: CFrame? }
export type Gate = {
	model: Model,
	frame: CFrame, -- its threshold on the ground, looking to the middle
	chamber: CFrame, -- the middle of the chamber behind it, looking the same way
	bar: Part, -- stands for the bars while they are down
	up: boolean, closing: boolean, since: number,
}
type Barricade = { at: CFrame, site: Part, model: Model?, solid: Solid, strength: number, wanted: boolean }
type Splinters = { parts: { BasePart }, age: number, sinking: boolean }
export type Options = {
	group: string?, -- collision group of what flies about
	light: (string | boolean)?, -- a name of ArenaLight.LIGHTS; nil: the first of them, false: leaves Lighting alone
}
type Fields = {
	center: CFrame, folder: Instance, model: Model, floor: Part, options: Options,
	radius: number, gates: { Gate }, starts: { CFrame }, solids: { Solid },
	loose: Folder, -- splinters: no wall and no ground to anybody
	barricades: { Barricade }, splinters: { Splinters }, last: { [any]: Vector3 }, bodies: { any }, restore: (() -> ())?,
}

local ArenaPlace = {}
ArenaPlace.__index = ArenaPlace
export type Place = typeof(setmetatable({} :: Fields, ArenaPlace))

local FLAT = Vector3.new(1, 0, 1)
local GROUND = Vector3.new(154, 20, 154) -- studs; reaches under the chambers
-- The ground: a few large quiet shapes. Feet and shadows are read on it, and a pattern would flicker under a moving camera.
local SAND, PAVING, SEAM = Color3.fromRGB(172, 148, 114), Color3.fromRGB(132, 120, 108), Color3.fromRGB(80, 72, 70)
local KERB = 0.7 -- studs, width of the seams in the ground
local DARK = Color3.fromRGB(34, 29, 32)

-- What stands for a piece that is not one plain box itself: size, and its middle seen from the piece.
local BODY: { [string]: { size: Vector3, offset: Vector3 } } = {
	Barricade = { size = Vector3.new(9.6, 5, 1.6), offset = Vector3.new(0, 2.5, 0.1) },
	Brazier = { size = Vector3.new(2.4, 4.8, 2.4), offset = Vector3.new(0, 2.4, 0) },
}
local HEAVY = 0.75 -- power of a blow that breaks a barricade at once (Impacts.stopped: a weapon of heft 0.65 or more)
local CHIP = 0.2 -- share of a lighter blow's power that it loses to it; whole it has 1
local QUAKE = 7 -- studs at which a shaking ground breaks it
local GIANT, FAST = 2, 16 -- weight, or studs/s, of a body that goes through it. Nobody walks that fast
local TOUCH = 1.2 -- studs between a body and what it runs into
local THROWN = 14 -- studs/s of the splinters
local LIE, SINK = 5, 1.5 -- seconds they lie there, and take to go

local function box(name: string, size: Vector3, at: CFrame, color: Color3, solid: boolean, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, at, color, material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, solid, solid, false
	return p
end

local function unseen(name: string, size: Vector3, at: CFrame): Part
	local p = box(name, size, at, DARK, true)
	p.Transparency, p.CastShadow = 1, false
	return p
end

-- Only looks from now on: something plain stands for it.
local function hollow(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanQuery = false, false
		end
	end
end

local function ground(self: Place)
	local center, model = self.center, self.model
	self.floor = box("Floor", GROUND, center * CFrame.new(0, -GROUND.Y / 2, 0), PAVING, true)
	self.floor.Parent = self.folder
	local function disc(name: string, radius: number, lift: number, color: Color3, material: Enum.Material?)
		local p = box(name, Vector3.new(0.2, radius * 2, radius * 2), center * CFrame.new(0, lift - 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2), color, false, material)
		p.Shape = Enum.PartType.Cylinder
		p.CastShadow = false
		p.Parent = model
	end
	disc("Kerb", 43.5, 0.02, SEAM)
	disc("Sand", 42.5, 0.04, SAND, Enum.Material.Sand)
	-- The way in from every gate, between two kerbs: without them its bare edge is a hair of shadow that breaks up at a flat
	-- angle. Both end under the ring round the middle.
	for i = 1, ArenaPlan.GATES do
		local at, long = center * ArenaPlan.gate(i), ArenaPlan.INSIDE - 9
		local way = box("Way", Vector3.new(ArenaPlan.PATH * 2, 0.2, long), at * CFrame.new(0, -0.04, -long / 2), PAVING, false)
		way.CastShadow = false
		way.Parent = model
		for _, side in { -1, 1 } do
			local kerb = box("WayKerb", Vector3.new(KERB, 0.2, long), at * CFrame.new(side * (ArenaPlan.PATH + KERB / 2), -0.03, -long / 2), SEAM, false)
			kerb.CastShadow = false
			kerb.Parent = model
		end
	end
	disc("Ring", 12, 0.08, SEAM)
	disc("Middle", 11.2, 0.1, PAVING)
end

local function chamber(self: Place, i: number)
	local model, at, size = self.model, self.center * ArenaPlan.gate(i), ArenaPlan.CHAMBER
	local middle = at * CFrame.new(0, 0, ArenaPlan.DEEP + size.Z / 2)
	for _, side in { -1, 1 } do
		box("Side", Vector3.new(1, size.Y, size.Z), middle * CFrame.new(side * (size.X + 1) / 2, size.Y / 2, 0), DARK, true).Parent = model
	end
	box("Back", Vector3.new(size.X + 2, size.Y, 1), middle * CFrame.new(0, size.Y / 2, (size.Z + 1) / 2), DARK, true).Parent = model
	box("Roof", Vector3.new(size.X + 2, 1, size.Z + 1), middle * CFrame.new(0, size.Y + 0.5, 0.5), DARK, false).Parent = model
	local under = box("Ground", Vector3.new(size.X, 0.2, size.Z + ArenaPlan.DEEP), middle * CFrame.new(0, -0.06, -ArenaPlan.DEEP / 2), DARK, false)
	under.CastShadow = false
	under.Parent = model
	return middle
end

local function gate(self: Place, i: number)
	local at = self.center * ArenaPlan.gate(i)
	local model = ArenaPiece.build("Gate", at)
	hollow((model :: any).Grille)
	local bar = unseen("Bar", Vector3.new(ArenaPlan.OPENING, ArenaPlan.HIGH, 1.2), at * CFrame.new(0, ArenaPlan.HIGH / 2, 1.4))
	bar.Parent = model
	model:SetAttribute("Up", false)
	model:SetAttribute("Since", 0)
	model:AddTag(GateMotion.TAG)
	model.Parent = self.model
	table.insert(self.gates, { model = model, frame = at, chamber = chamber(self, i), bar = bar, up = false, closing = false, since = -math.huge })
end

-- Marks a place by a tag: where somebody enters (Places), or where a barricade belongs.
local function spot(self: Place, tag: string, at: CFrame): Part
	local p = unseen(tag, Vector3.new(2, 0.2, 2), at * CFrame.new(0, 0.1, 0))
	p.CanCollide, p.CanQuery = false, false
	p:AddTag(tag)
	p.Parent = self.model
	return p
end

local function solidOf(piece: string, at: CFrame, model: Model): Solid
	local body = BODY[piece]
	local size = if body then body.size else ((model :: any).Shaft :: BasePart).Size
	return {
		position = at.Position, radius = (size * FLAT).Magnitude / 2, height = size.Y, breaks = piece == "Barricade",
		top = if piece == "Pillar" then at * CFrame.new(0, size.Y, 0) else nil,
	}
end

local function put(self: Place, piece: string, at: CFrame): Model
	local model = ArenaPiece.build(piece, at)
	local body = BODY[piece]
	if body then
		hollow(model)
		unseen("Body", body.size, at * CFrame.new(body.offset)).Parent = model
	end
	model.Parent = self.model
	return model
end

-- Fire, for the clients to draw: particles are not sent, only the emitter is.
local function kindle(brazier: Model)
	local flame = (brazier.PrimaryPart :: any).Flame :: Attachment
	ArenaLight.fire(flame)
end

-- Written down for the clients, which show and sound it (ArenaView).
local function tell(b: Barricade)
	b.site:SetAttribute("Stands", b.model ~= nil)
	b.site:SetAttribute("Since", workspace:GetServerTimeNow())
end

local function raise(self: Place, b: Barricade)
	b.model, b.strength, b.wanted = put(self, "Barricade", b.at), 1, false
	table.insert(self.solids, b.solid)
	tell(b)
end

-- center: the middle of the arena on the ground. parent: must not be a folder whose parts count for nothing (Arena.walls).
function ArenaPlace.build(center: CFrame, parent: Instance, options: Options?): Place
	local o: Options = options or {}
	local model, loose = Instance.new("Model"), Instance.new("Folder")
	model.Name, loose.Name = "Arena", "Splinters"
	local self: Place = setmetatable({
		center = center, folder = parent, model = model, floor = nil :: any, options = o, radius = ArenaPlan.RADIUS, gates = {}, starts = {},
		solids = {}, loose = loose, barricades = {}, splinters = {}, last = {}, bodies = {}, restore = nil,
	} :: Fields, ArenaPlace)
	ground(self)
	for _, item in ArenaPlan.items() do
		local at = center * item.at
		if item.piece == "Barricade" then
			local b: Barricade = { at = at, site = spot(self, GateMotion.BARRICADE, at), model = nil, solid = solidOf("Barricade", at, model), strength = 1, wanted = false }
			table.insert(self.barricades, b)
			raise(self, b)
			continue
		end
		local made = put(self, item.piece, at)
		if item.piece == "Pillar" or item.piece == "Brazier" then
			table.insert(self.solids, solidOf(item.piece, at, made))
		end
		if item.piece == "Brazier" then
			kindle(made)
		end
	end
	for i = 1, ArenaPlan.GATES do
		gate(self, i)
		for _, w in ArenaPlan.WAITING do
			local p = spot(self, Places.OPPONENT, self.gates[i].frame * w.at)
			p:SetAttribute("Gate", i)
			p:SetAttribute(Places.LARGE, w.large)
		end
	end
	for i, at in ArenaPlan.starts() do
		self.starts[i] = center * at
		spot(self, Places.PLAYER, self.starts[i])
	end
	loose.Parent = model
	model.Parent = parent
	if o.light ~= false then
		self.restore = ArenaLight.set(if type(o.light) == "string" then o.light else nil)
	end
	return self
end

-- Gates --------------------------------------------------------------------------------------------------------
-- Does somebody who lives stand in the gateway or in the chamber behind it?
local function occupied(self: Place, g: Gate): boolean
	for _, f in self.bodies do
		if f.status.alive then
			local p = g.frame:PointToObjectSpace(f.character.now.frame.Position)
			local room = f.character.kit.radius or 1
			if math.abs(p.X) < ArenaPlan.CHAMBER.X / 2 + 1 and p.Z > -room - 1 and p.Z < ArenaPlan.DEEP + ArenaPlan.CHAMBER.Z + 1 then
				return true
			end
		end
	end
	return false
end

local function move(g: Gate, up: boolean, solid: boolean)
	local now = workspace:GetServerTimeNow()
	g.up, g.since = up, now
	g.model:SetAttribute("Up", up)
	g.model:SetAttribute("Since", now)
	g.bar.CanCollide, g.bar.CanQuery = solid, solid
end

-- The bars rise; when they are high enough for whoever comes, bodies pass (step).
function ArenaPlace.open(self: Place, i: number)
	local g = self.gates[i]
	g.closing = false
	if not g.up then
		move(g, true, true)
	end
end

-- The bars fall as soon as nobody stands under or behind them.
function ArenaPlace.close(self: Place, i: number)
	local g = self.gates[i]
	g.closing = g.up
end

function ArenaPlace.shut(self: Place, i: number): boolean
	return not self.gates[i].up
end

-- Barricades ---------------------------------------------------------------------------------------------------
-- away: which way the splinters go.
local function shatter(self: Place, b: Barricade, from: Vector3, away: Vector3)
	local model = b.model
	if not model then
		return
	end
	b.model = nil
	local at = table.find(self.solids, b.solid)
	if at then
		table.remove(self.solids, at)
	end
	local parts = ArenaPiece.release(model, "Breaks")
	local way = away * FLAT
	way = if way.Magnitude > 1e-3 then way.Unit else -b.at.LookVector
	for i, p in parts do
		local out = p.CFrame.Position - from
		local near = 1 - 0.6 * math.min(1, out.Magnitude / 6) -- what was struck flies farthest
		local spin = (i * 0.618) % 1 * 2 - 1 -- every piece its own way, and always the same
		p.AssemblyLinearVelocity = (way * THROWN + (if out.Magnitude > 0.1 then out.Unit * THROWN * 0.4 else Vector3.zero) + Vector3.yAxis * THROWN * 0.7) * near
		p.AssemblyAngularVelocity = Vector3.new(spin * 9, -spin * 5, (1 - math.abs(spin)) * 9)
		if self.options.group then
			p.CollisionGroup = self.options.group
		end
		p.Parent = self.loose
	end
	model:Destroy()
	tell(b)
	table.insert(self.splinters, { parts = parts, age = 0, sinking = false })
end

-- Studs from a point to the box that stands for a barricade.
local function gap(b: Barricade, point: Vector3): number
	local body = BODY.Barricade
	local p, half = b.at:PointToObjectSpace(point) - body.offset, body.size / 2
	return Vector3.new(math.max(0, math.abs(p.X) - half.X), math.max(0, math.abs(p.Y) - half.Y), math.max(0, math.abs(p.Z) - half.Z)).Magnitude
end

-- An impact as the arena tells it (Impacts.Impact), of any kind.
function ArenaPlace.struck(self: Place, impact: { kind: string, point: Vector3, direction: Vector3, power: number })
	local quake = impact.kind == "Quake"
	if not quake and impact.kind ~= "Wall" then
		return
	end
	for _, b in self.barricades do
		if b.model and gap(b, impact.point) < (if quake then QUAKE * impact.power else 0.5) then
			b.strength -= if quake or impact.power >= HEAVY then 1 else impact.power * CHIP
			if b.strength <= 1e-6 then
				shatter(self, b, impact.point, if quake then b.at.Position - impact.point else impact.direction)
			end
		end
	end
end

local function trample(self: Place, f: any, speed: number, way: Vector3)
	local kit, action = f.character.kit, f.character.now.action
	if (kit.weight or 1) < GIANT and (speed < FAST or (action and action.kind == "Roll")) then
		return
	end
	local at = f.character.now.frame.Position
	for _, b in self.barricades do
		if b.model and gap(b, at + Vector3.yAxis) < (kit.radius or 1) + TOUCH then
			shatter(self, b, at + Vector3.yAxis * 2, if way.Magnitude > 0.05 then way else b.at.Position - at)
		end
	end
end

-- Every barricade stands again, those on whose place somebody stands as soon as they have left it. Splinters go at once.
function ArenaPlace.mend(self: Place)
	for _, b in self.barricades do
		b.strength = 1
		b.wanted = b.model == nil
	end
	for _, s in self.splinters do
		s.age = math.max(s.age, LIE)
	end
end

local function free(self: Place, b: Barricade): boolean
	for _, f in self.bodies do
		if f.status.alive and gap(b, f.character.now.frame.Position + Vector3.yAxis) < (f.character.kit.radius or 1) + 2 * TOUCH then
			return false
		end
	end
	return true
end

-- fighters: those of the Arena. Before the arena's own step, so that whoever charges is not held up by what they break.
function ArenaPlace.step(self: Place, dt: number, fighters: { any })
	self.bodies = fighters
	local last = self.last
	self.last = {}
	for _, f in fighters do
		if f.status.alive then
			local at = f.character.now.frame.Position
			self.last[f] = at
			local way = (at - (last[f] or at)) * FLAT
			trample(self, f, if dt > 0 then way.Magnitude / dt else 0, way)
		end
	end
	local now = workspace:GetServerTimeNow()
	for _, g in self.gates do
		if g.closing and not occupied(self, g) then
			g.closing = false
			move(g, false, true)
		elseif g.up and g.bar.CanCollide and now - g.since >= GateMotion.PASS then
			g.bar.CanCollide, g.bar.CanQuery = false, false
		end
	end
	for _, b in self.barricades do
		if b.wanted and free(self, b) then
			raise(self, b)
		end
	end
	for i = #self.splinters, 1, -1 do
		local s = self.splinters[i]
		s.age += dt
		if s.age >= LIE and not s.sinking then
			s.sinking = true
			for _, p in s.parts do
				p.CanCollide = false -- they fall through the ground
			end
		elseif s.age >= LIE + SINK then
			for _, p in s.parts do
				p:Destroy()
			end
			table.remove(self.splinters, i)
		end
	end
end

-- Takes everything away and gives the light back.
function ArenaPlace.clear(self: Place)
	self.model:Destroy()
	self.floor:Destroy()
	table.clear(self.solids)
	table.clear(self.barricades)
	table.clear(self.splinters)
	table.clear(self.gates)
	if self.restore then
		self.restore()
		self.restore = nil
	end
end

return ArenaPlace
