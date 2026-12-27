--!strict
-- The arena as a place: builds a Configuration (Arenas/Schema) from the set pieces and moves what moves in it. The gates open
-- and shut on call, the barricades break under heavy blows, charges and giants, and stand again after mend.
--
-- What bodies and blades meet is few and plain: the ground, the walls, one box for every pillar, barricade, brazier and shut
-- gate. All the rest can neither be touched nor be hit by a ray. The server does not move a gate's bars, because an anchored
-- part that it moves arrives in jerks: it writes down when the gate began to move (attributes Up and Since of the gate), and
-- the clients slide the bars by GateMotion.
-- What only players meet are the fences: across every threshold, because entrances are for opponents, and along an edge that
-- has no wall. They cannot be seen and lie in a collision group of their own (Options.fence); `holds` says the same in numbers,
-- for the server, which does not believe a capsule.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.VoxelCore.Config)
local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)
local GateMotion = require(ReplicatedStorage.VoxelNet.GateMotion)
local Veil = require(ReplicatedStorage.VoxelNet.Veil)
local Footprint = require(script.Parent.Arenas.Footprint)
local Grid = require(script.Parent.Arenas.Grid)
local Schema = require(script.Parent.Arenas.Schema)
local Within = require(script.Parent.Arenas.Within)
local Places = require(script.Parent.Encounters.Places)
local ArenaLight = require(script.Parent.ArenaLight)
local ArenaLook = require(script.Parent.ArenaLook)
local ArenaPiece = require(script.Parent.ArenaPiece)

-- Something that whoever walks has to go round. breaks: it may be gone later, and with it its entry in the list. box: what is
-- solid of it, `at` its middle; position, on the ground, and radius: a circle round it. top: where somebody can sit on it.
export type Solid = {
	position: Vector3, radius: number, height: number, breaks: boolean, top: CFrame?,
	box: Footprint.Box, piece: string, id: string?,
}
export type Gate = {
	entrance: Schema.Entrance,
	model: Model,
	frame: CFrame, -- its threshold on the ground, looking into the arena
	bar: Part, -- stands for the bars while they are down
	up: boolean, closing: boolean, since: number,
}
type Barricade = { number: number, at: CFrame, piece: string, site: Part, model: Model?, solid: Solid, strength: number, wanted: boolean }
type Splinters = { parts: { BasePart }, age: number, sinking: boolean }
export type Options = {
	group: string?, -- collision group of what flies about
	light: (string | boolean)?, -- a name of ArenaLight.LIGHTS; nil: the configuration's, false: leaves Lighting alone (see shine)
	fence: string?, -- collision group of what only players meet; nil: nothing of that kind is built
	budget: number?, -- seconds of work after which build waits for the next frame; nil: all in one go
}
type Fields = {
	configuration: Schema.Configuration,
	center: CFrame, folder: Instance, model: Model, ground: { Part }, options: Options,
	radius: number, -- of the largest circle round the middle that bodies may be in
	gates: { Gate }, -- the entrances that open, in the order of the configuration
	thresholds: { { frame: CFrame, wide: number, deep: number } }, -- of all entrances, for holds
	fences: Folder,
	starts: { CFrame }, solids: { Solid },
	grid: Grid.Grid, -- where bodies can walk, as seen from the middle; `way` asks it from the world
	loose: Folder, -- splinters: no wall and no ground to anybody, so they are not in `model`
	floor: { Instance }, -- all that bodies can stand on: the ground, and whatever of `model` is solid now
	named: { [string]: { model: Model, solid: Solid, number: number } }, -- obstacles with an id; number: in the configuration
	barricades: { Barricade }, splinters: { Splinters }, last: { [any]: Vector3 }, bodies: { any }, restore: (() -> ())?,
	took: number, -- seconds the bodies have moved since `last`
}

local ArenaPlace = {}
ArenaPlace.__index = ArenaPlace
export type Place = typeof(setmetatable({} :: Fields, ArenaPlace))

local FLAT = Vector3.new(1, 0, 1)
local DARK = Color3.fromRGB(34, 29, 32)
local GROUND, THICK = "Paving", 20 -- look and thickness of a floor nobody has described
local BAR, INTO = 1.2, 1.4 -- thickness of what stands for shut bars, and how far behind the threshold (Schema.Entrance)
local FENCE = { thick = 2, high = 30, off = 1.1, under = 6 } -- studs; off: from `within` to its face, a capsule's half width
local SLIP = 0.3 -- studs that a capsule's middle keeps at least from the plane of a fence: its half depth, less what the engine lets it sink in
local WALL = 3.5 -- studs outside `within` at which walls stand at most (Schema.Edge)
local PERCH = { wide = 5, low = 6, high = 14 } -- studs: a top that somebody on four paws can sit on, and jump to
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

-- Real parts, because feet are held by rays and by the engine. They lie in the folder itself.
local function ground(self: Place)
	local slabs = self.configuration.ground
	if not slabs then
		local x, z = 0 :: number, 0 :: number
		for _, corner in self.configuration.within do
			x = math.max(x, math.abs(corner.X))
			z = math.max(z, math.abs(corner.Z))
		end
		slabs = { { at = CFrame.identity, size = Vector3.new(2 * x + 60, THICK, 2 * z + 60), look = nil } }
	end
	for _, slab in slabs :: { Schema.Slab } do
		local look = ArenaLook[slab.look or GROUND] or error(`there is no look {slab.look}`)
		local size = slab.size
		local p = box("Floor", size, self.center * slab.at * CFrame.new(0, -size.Y / 2, 0), look.color, true, look.material)
		p.Parent = self.folder
		table.insert(self.ground, p)
		table.insert(self.floor, p)
	end
end

-- Marks a place by a tag: where somebody enters (Places), or where a barricade belongs.
local function spot(self: Place, tag: string, at: CFrame): Part
	local p = unseen(tag, Vector3.new(2, 0.2, 2), at * CFrame.new(0, 0.1, 0))
	p.CanCollide, p.CanQuery = false, false
	p:AddTag(tag)
	p.Parent = self.model
	return p
end

-- A set piece. Fire is for the clients to draw: particles are not sent, only the emitter is.
local function put(self: Place, piece: string, at: CFrame): Model
	local model = ArenaPiece.build(piece, at)
	ArenaLight.points(model.PrimaryPart :: BasePart, self.configuration.light)
	model.Parent = self.model
	return model
end

-- A set piece that stands about: the camera may look through it. Not through walls and gates, inside of which it stays.
local function cover(self: Place, piece: string, at: CFrame): Model
	local model = put(self, piece, at)
	model:AddTag(Veil.TAG)
	return model
end

-- The one box round all that is solid of a piece.
local function whole(piece: string): Footprint.Box
	local boxes = Footprint.of(piece)
	assert(boxes[1], `{piece} has nothing solid and is no obstacle`)
	if #boxes == 1 then
		return boxes[1]
	end
	local low: Vector3, high: Vector3 = boxes[1].at.Position, boxes[1].at.Position
	for _, b in boxes do
		local r, u, l = b.at.RightVector * b.size.X / 2, b.at.UpVector * b.size.Y / 2, b.at.LookVector * b.size.Z / 2
		local half = Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
		low = low:Min(b.at.Position - half)
		high = high:Max(b.at.Position + half)
	end
	return { at = CFrame.new((low + high) / 2), size = high - low }
end

local function solidOf(o: Schema.Obstacle, at: CFrame): Solid
	local b = whole(o.piece)
	local size, height = b.size, b.at.Position.Y + b.size.Y / 2
	local perch = math.min(size.X, size.Z) >= PERCH.wide and height >= PERCH.low and height <= PERCH.high
	return {
		position = at.Position, radius = (size * FLAT).Magnitude / 2, height = height, breaks = o.breaks == true,
		top = if perch then at * CFrame.new(0, height, 0) else nil,
		box = { at = at * b.at, size = size }, piece = o.piece, id = o.id,
	}
end

-- Stops players only. at: the middle of its lower edge, its face towards -Z.
local function fence(self: Place, at: CFrame, wide: number, high: number, thick: number)
	local group = self.options.fence
	if group then
		local p = unseen("Fence", Vector3.new(wide, high, thick), at * CFrame.new(0, high / 2, thick / 2))
		p.CollisionGroup = group
		p.Parent = self.fences
	end
end

-- Along every edge of the ground, a little longer than it, so that the corners are shut.
local function enclose(self: Place)
	local corners = self.configuration.within
	for i, corner in corners do
		local before = corners[(i - 2) % #corners + 1]
		local along = corner - before
		local middle = (corner + before) / 2
		local out = Vector3.new(along.Z, 0, -along.X).Unit
		if Within.depth(corners, middle + out * 0.1) > 0 then
			out = -out
		end
		local foot = middle * FLAT + out * FENCE.off - Vector3.yAxis * FENCE.under
		fence(self, self.center * CFrame.lookAlong(foot, -out), along.Magnitude + 2 * FENCE.thick, FENCE.high + FENCE.under, FENCE.thick)
	end
end

-- What shuts an entrance, and what lies behind it. stays: it never opens; then only bars show the room.
local function entrance(self: Place, e: Schema.Entrance, stays: boolean): Gate
	local at = self.center * e.at
	local model = ArenaPiece.build(e.piece, at)
	for _, name in Footprint.moves(e.piece) do
		local group = model:FindFirstChild(name)
		if group then
			hollow(group)
		end
	end
	local bar = unseen("Bar", Vector3.new(e.width, e.height, BAR), at * CFrame.new(0, e.height / 2, INTO))
	bar.Parent = model
	model:SetAttribute("Up", false)
	model:SetAttribute("Since", 0)
	model:AddTag(GateMotion.TAG)
	model.Parent = self.model
	if e.room and (Footprint.barred(e.piece) or not stays) then
		put(self, e.room, at)
	end
	fence(self, at, e.width + 1, e.height, 1)
	table.insert(self.thresholds, { frame = at, wide = e.width, deep = e.behind.Z })
	return { entrance = e, model = model, frame = at, bar = bar, up = false, closing = false, since = -math.huge }
end

-- Written down for the clients, which show and sound it (ArenaView).
local function tell(b: Barricade)
	b.site:SetAttribute("Stands", b.model ~= nil)
	b.site:SetAttribute("Since", workspace:GetServerTimeNow())
end

local function raise(self: Place, b: Barricade)
	b.model, b.strength, b.wanted = cover(self, b.piece, b.at), 1, false
	table.insert(self.solids, b.solid)
	if b.solid.id then
		self.named[b.solid.id] = { model = b.model :: Model, solid = b.solid, number = b.number }
	end
	self.grid:stand(b.number, true)
	tell(b)
end

-- Lets the frame go on when it has worked for so long.
-- second result: seconds worked so far, without the waiting.
function ArenaPlace.pacer(budget: number?): (() -> (), () -> number)
	local started, before = os.clock(), 0
	return function()
		if budget and os.clock() - started >= budget then
			before += os.clock() - started
			task.wait()
			started = os.clock()
		end
	end, function()
		return before + os.clock() - started
	end
end

-- center: the middle of the arena on the ground. parent: must not be a folder whose parts count for nothing (Arena.walls).
-- Two arenas can stand at the same time, so that the next one is built while the last one is still played in.
function ArenaPlace.build(configuration: Schema.Configuration, center: CFrame, parent: Instance, options: Options?): Place
	local o: Options = options or {}
	local model, loose, fences = Instance.new("Model"), Instance.new("Folder"), Instance.new("Folder")
	model.Name, loose.Name, fences.Name = "Arena", "Splinters", "Fences"
	local breathe, worked = ArenaPlace.pacer(o.budget)
	local self: Place = setmetatable({
		configuration = configuration, center = center, folder = parent, model = model, ground = {}, options = o,
		radius = Within.depth(configuration.within, Vector3.zero), gates = {}, thresholds = {}, fences = fences, starts = {}, solids = {}, loose = loose,
		grid = Grid.new(configuration, breathe),
		named = {}, barricades = {}, splinters = {}, last = {}, bodies = {}, restore = nil, took = 0, floor = { model },
	} :: Fields, ArenaPlace)
	loose.Parent, fences.Parent = parent, model
	if o.budget then
		model.Parent = parent -- piece by piece over the wire too
	end
	ground(self)
	for _, item in configuration.items do
		put(self, item.piece, center * item.at)
		breathe()
	end
	for number, item in configuration.obstacles do
		local at = center * item.at
		if item.breaks then
			local b: Barricade = {
				number = number, at = at, piece = item.piece, site = spot(self, GateMotion.BARRICADE, at), model = nil, solid = solidOf(item, at), strength = 1, wanted = false,
			}
			table.insert(self.barricades, b)
			raise(self, b)
		else
			local made, solid = cover(self, item.piece, at), solidOf(item, at)
			table.insert(self.solids, solid)
			if item.id then
				self.named[item.id] = { model = made, solid = solid, number = number }
			end
		end
		breathe()
	end
	for i, e in configuration.entrances do
		self.gates[i] = entrance(self, e, false)
		for _, w in e.waiting do
			local p = spot(self, Places.OPPONENT, self.gates[i].frame * w.at)
			p:SetAttribute(Places.GATE, i)
			p:SetAttribute(Places.LARGE, w.large)
		end
		breathe()
	end
	for _, e in configuration.closed do
		entrance(self, e, true)
		breathe()
	end
	if configuration.edge == "Fence" then
		enclose(self)
	end
	for i, at in configuration.starts do
		self.starts[i] = center * at
		spot(self, Places.PLAYER, self.starts[i])
	end
	model.Parent = parent
	if o.light ~= false then
		self:shine(if type(o.light) == "string" then o.light else nil)
	end
	model:SetAttribute("BuildMs", math.round(worked() * 10000) / 10) -- to be read off in Studio
	return self
end

-- An obstacle that a trap belongs to (Trap.of): its model, to do with as the trap pleases (one that breaks gets a new one with
-- mend), and what it counts as.
function ArenaPlace.obstacle(self: Place, id: string): { model: Model, solid: Solid, number: number }?
	return self.named[id]
end

-- What stands there is no longer in anybody's way, or is again (stands). The model is the caller's business.
function ArenaPlace.count(self: Place, id: string, stands: boolean)
	local o = assert(self.named[id], `there is no obstacle {id}`)
	local at = table.find(self.solids, o.solid)
	if stands and not at then
		table.insert(self.solids, o.solid)
	elseif not stands and at then
		table.remove(self.solids, at)
	end
	self.grid:stand(o.number, stands)
end

-- Sets the arena's light until clear. While another arena still stands: build with light = false, clear the other one, then this;
-- or that one's clear would put back a light of long ago.
function ArenaPlace.shine(self: Place, name: string?)
	if not self.restore then
		self.restore = ArenaLight.set(name or self.configuration.light)
	end
end

-- May the middle of a body be there, seen from above? For opponents: beyond that they do not go of their own will.
function ArenaPlace.within(self: Place, at: Vector3): boolean
	return Within.has(self.configuration.within, self.center:PointToObjectSpace(at))
end

-- May the capsule of a player have its middle there? What the fences and walls allow, in numbers.
function ArenaPlace.holds(self: Place, at: Vector3): boolean
	local edge = self.configuration.edge
	if edge ~= "Drop" then
		local depth = Within.depth(self.configuration.within, self.center:PointToObjectSpace(at))
		if depth < -(if edge == "Wall" then WALL else FENCE.off - SLIP) then
			return false
		end
	end
	for _, t in self.thresholds do
		local p = t.frame:PointToObjectSpace(at)
		if p.Z > -SLIP and p.Z < t.deep + WALL and math.abs(p.X) < t.wide / 2 + 1 then
			return false
		end
	end
	return true
end

-- Where a body has to go now to get from here to there, on the map of the arena: nil if it can go straight, or if there is no way
-- (second result false). heavy: it goes through barricades. Good to ask a few times a second for everybody (Guide).
function ArenaPlace.way(self: Place, from: Vector3, to: Vector3, radius: number, heavy: boolean): (Vector3?, boolean)
	local at, there = self.grid:way({ radius = radius, heavy = heavy }, self.center:PointToObjectSpace(from), self.center:PointToObjectSpace(to))
	return if at then self.center:PointToWorldSpace(at) else nil, there
end

-- A danger warns or strikes at these places of the world: ways lead round it while there is a way round. nil: it is over.
function ArenaPlace.danger(self: Place, id: string, areas: { { at: CFrame, size: Vector3 } }?)
	local out: { { at: CFrame, size: Vector3 } }? = nil
	if areas then
		local list = {}
		for i, area in areas do
			list[i] = { at = self.center:ToObjectSpace(area.at), size = area.size }
		end
		out = list
	end
	self.grid:mark(id, out)
end

-- Gates --------------------------------------------------------------------------------------------------------
-- Does somebody who lives stand in the gateway or in the room behind it?
local function occupied(self: Place, g: Gate): boolean
	local behind = g.entrance.behind
	for _, f in self.bodies do
		if f.status.alive then
			local p = g.frame:PointToObjectSpace(f.character.now.frame.Position)
			local room = f.character.kit.radius or 1
			if math.abs(p.X) < behind.X / 2 + 1 and p.Z > -room - 1 and p.Z < behind.Z + 1 then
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
	self.grid:stand(b.number, false)
	local parts = ArenaPiece.release(model, if model:FindFirstChild("Breaks") then "Breaks" else nil)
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
	local body = b.solid.box
	local p, half = body.at:PointToObjectSpace(point), body.size / 2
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

-- Where a dash or a throw takes a body within the next dt seconds, and how fast.
local function coming(now: any, dt: number): (Vector3, number)
	local action = now.action
	if not action or action.kind == "Roll" then
		return Vector3.zero, 0
	end
	local reached, speed = Locomotion.carried(action, now.actionT + dt)
	local way = Locomotion.direction(Locomotion.yawOf(now.frame.LookVector, 0), if action.kind == "Attack" then math.pi else action.yaw or 0)
	return way * (reached - Locomotion.carried(action, now.actionT)), speed
end

-- speed, way: of its last step. What it has done is not enough to go by: the first step of a dash can end at the barricade already, and
-- whoever is held up there has lost the rest of its way.
local function trample(self: Place, f: any, speed: number, way: Vector3, dt: number)
	local kit, action = f.character.kit, f.character.now.action
	local ahead, dash = coming(f.character.now, dt)
	if (kit.weight or 1) < GIANT and (math.max(speed, dash) < FAST or (action and action.kind == "Roll")) then
		return
	end
	way = if ahead.Magnitude > 0.05 then ahead else way
	local at = f.character.now.frame.Position
	for _, b in self.barricades do
		if b.model and math.min(gap(b, at + Vector3.yAxis), gap(b, at + ahead + Vector3.yAxis)) < (kit.radius or 1) + TOUCH then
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
	local last, took = self.last, self.took
	self.last, self.took = {}, math.min(dt, Config.MaxStep) -- however long a frame hangs, the bodies move no longer than that
	for _, f in fighters do
		if f.status.alive then
			local at = f.character.now.frame.Position
			self.last[f] = at
			local way = (at - (last[f] or at)) * FLAT
			trample(self, f, if took > 0 then way.Magnitude / took else 0, way, self.took)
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

-- Takes everything away and gives the light back. budget: as in build; what bodies stand on goes last.
function ArenaPlace.clear(self: Place, budget: number?)
	local breathe = ArenaPlace.pacer(budget)
	if budget then
		for _, child in self.model:GetChildren() do
			child:Destroy()
			breathe()
		end
	end
	self.model:Destroy()
	self.loose:Destroy()
	for _, slab in self.ground do
		slab:Destroy()
	end
	for _, list in { self.ground, self.floor, self.solids, self.barricades, self.splinters, self.gates, self.thresholds, self.named, self.starts, self.last } :: { { [any]: any } } do
		table.clear(list)
	end
	self.bodies = {} -- the list itself is the arena's, and whoever is in it fights on in the next place
	if self.restore then
		self.restore()
		self.restore = nil
	end
end

return ArenaPlace
