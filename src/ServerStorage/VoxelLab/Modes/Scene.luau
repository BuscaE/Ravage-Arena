--!strict
-- What a match needs of the real world: the arena that stands, its gates, the opponents, where everybody enters, and that
-- nothing is left lying when it is over. The courses (Encounters, FreeForAll, Duel) know none of this and are handed these
-- functions. One scene for the whole life of the server; an arena in it can be built and cleared as often as wanted.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lab = script.Parent.Parent
local Config = require(ReplicatedStorage.VoxelCore.Config)
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local ArenaPlace = require(Lab.ArenaPlace)
local Archetypes = require(Lab.AI.Archetypes)
local Director = require(Lab.AI.Director)
local Encounters = require(Lab.Encounters.Encounters)
local Gates = require(Lab.Encounters.Gates)
local Places = require(Lab.Encounters.Places)

export type Options = {
	arena: any, -- Arena
	center: CFrame, -- of the arena, on the ground
	folder: Instance, -- where it is built
	net: Instance, -- its attributes Gate1, Gate2 ... tell the clients which gates to look at
	group: string?, light: (string | boolean)?, -- as in ArenaPlace.Options
	isPlayer: (fighter: any) -> boolean,
	awake: (fighter: any) -> boolean, -- opponents may go for this player
}
type Anchor = { at: Vector3, since: number }
type Fields = {
	options: Options, clock: number,
	place: ArenaPlace.Place?, gates: Gates.Gates?, director: Director.Director,
	sweeping: boolean, -- what lies about is being taken away
	introduction: boolean?, -- the very first opponent on this server walks in, to be looked at; nil: nobody has come yet
	stirred: { [any]: number }, -- when a fighter was last hurt, or hurt somebody
	anchors: { [any]: Anchor }, -- where a player has stayed, and since when
}

local Scene = {}
Scene.__index = Scene
export type Scene = typeof(setmetatable({} :: Fields, Scene))

local FLAT = Vector3.new(1, 0, 1)
local ABYSS = 40 -- studs under the middle of the arena at which somebody is out of the game
local INSIDE, STEP_IN = 4, 9 -- studs beyond its threshold at which somebody is through a gate, and to which they walk
local BARS = 3.5 -- studs behind it at which they wait for the bars to rise
local GIANT = 2 -- Kit.weight of a body that goes through barricades instead of round them, as ArenaPlace has it
local LARGE = 1.5 -- radius of a body that needs a place of its own size
local NEAR, STIR = 12, 4 -- studs from a player, and seconds after a wound, in which an opponent is in the fight
local STAYS, SETTLED = 15, 20 -- a player who has kept within so many studs for so many seconds runs from nobody

function Scene.new(options: Options): Scene
	local arena = options.arena
	local self: Scene = setmetatable({
		options = options, clock = 0, place = nil, gates = nil, sweeping = false, introduction = nil, stirred = {}, anchors = {},
		director = Director.new(arena, { isTarget = options.awake }),
	} :: Fields, Scene)
	return self
end

-- The first use of a kit takes a good part of a second; not in the middle of a fight.
function Scene.prepare(kit: string)
	Kit.get(kit).build(1, Config.BaseVoxelSize, Config.VoxelDurability)
end

local function at(f: any): Vector3
	return f.character.now.frame.Position
end

local function standing(self: Scene, players: boolean): { Vector3 }
	local out: { Vector3 } = {}
	for _, f in self.options.arena.fighters do
		if f.status.alive and self.options.isPlayer(f) == players then
			table.insert(out, at(f))
		end
	end
	return out
end

-- Players as a gate is chosen for them.
local function eyes(self: Scene): { CFrame }
	local out: { CFrame } = {}
	for _, f in self.options.arena.fighters do
		if f.status.alive and self.options.isPlayer(f) then
			table.insert(out, f.character.now.frame)
		end
	end
	return out
end

-- The arena ----------------------------------------------------------------------------------------------------------
local function gatesOf(self: Scene, place: ArenaPlace.Place): Gates.Gates
	local frames: { CFrame } = {}
	for i, gate in place.gates do
		frames[i] = gate.frame
	end
	local net = self.options.net
	return Gates.new({
		frames = frames,
		open = function(i: number)
			place:open(i)
		end,
		close = function(i: number)
			place:close(i)
		end,
		tell = function(called: { number })
			for i = 1, #frames do -- where the clients point to
				local gate = called[i]
				net:SetAttribute(`Gate{i}`, if gate then frames[gate].Position else nil)
			end
		end,
	})
end

function Scene.clear(self: Scene)
	self.director:clear()
	local place = self.place
	if not place then
		return
	end
	if self.gates then
		self.gates:shut()
	end
	local walls = self.options.arena.walls
	local i = table.find(walls, place.loose)
	if i then
		table.remove(walls, i)
	end
	place:clear()
	self.place, self.gates = nil, nil
end

-- Builds the arena, in place of the one that stands.
function Scene.build(self: Scene)
	self:clear()
	local o = self.options
	local place = ArenaPlace.build(o.center, o.folder, { group = o.group, light = o.light })
	self.place, self.gates = place, gatesOf(self, place)
	table.insert(o.arena.walls, place.loose) -- splinters stop neither blades nor eyes
	local d = self.director.options
	d.rouse = true
	d.within = function(point: Vector3): boolean
		return ((point - o.center.Position) * FLAT).Magnitude < place.radius
	end
	d.through = function(f: any): { Instance }
		local out: { Instance } = {}
		if (f.character.kit.weight or 1) >= GIANT then
			for _, b in place.barricades do
				if b.model then
					table.insert(out, b.model)
				end
			end
		end
		return out
	end
end

-- Parts that are no ground to anybody, however solid they look.
function Scene.loose(self: Scene): Instance?
	return if self.place then self.place.loose else nil
end

-- Whether a player may be there.
function Scene.holds(self: Scene, point: Vector3): boolean
	return self.place == nil or self.place:holds(point)
end

-- Where they enter: at the parts the arena has for it, else on two circles. gate: only those behind it.
local function placesOf(self: Scene, tag: string, radius: number, count: number, turn: number, gate: number?): { Places.Place }
	local out: { Places.Place } = {}
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and (gate == nil or part:GetAttribute(Places.GATE) == gate) then
			local flat = part.CFrame.LookVector * FLAT
			local foot = part.CFrame.Position - Vector3.yAxis * (part.Size.Y / 2)
			table.insert(out, {
				frame = CFrame.lookAlong(foot, if flat.Magnitude > 0.1 then flat else Vector3.zAxis), large = part:GetAttribute(Places.LARGE) == true,
			})
		end
	end
	return if #out > 0 then out else Places.ring(self.options.center, radius, count, turn)
end

-- Where a player enters: far from the opponents and beside the others.
function Scene.start(self: Scene): CFrame
	return Places.choose(placesOf(self, Places.PLAYER, 30, 12, 0), standing(self, false), standing(self, true))
end

-- Opponents ----------------------------------------------------------------------------------------------------------
local function entranceOf(self: Scene, gate: number, frame: CFrame, large: boolean): Director.Entrance
	local through = (self.place :: ArenaPlace.Place).gates[gate]
	local side = through.frame:PointToObjectSpace(frame.Position).X
	return {
		to = (through.frame * CFrame.new(side, 0, -STEP_IN)).Position,
		bars = function(): Vector3?
			return if through.up then (through.frame * CFrame.new(side, 0, if large then BARS + 3 else BARS)).Position else nil
		end,
		passes = function(): boolean
			return through.up and not through.bar.CanCollide
		end,
		inside = function(point: Vector3): boolean
			return through.frame:PointToObjectSpace(point).Z < -INSIDE
		end,
		runs = not self.introduction,
		gate = gate, -- for waiting, below
	} :: any
end

function Scene.exists(kind: string): boolean
	return Archetypes[kind] ~= nil
end

function Scene.enter(self: Scene, comer: Encounters.Comer): any
	local large = (Kit.get(Archetypes[comer.kind].kit).radius or 0) > LARGE
	local gate = if self.gates then self.gates:next(eyes(self)) else nil
	local frame = Places.choose(placesOf(self, Places.OPPONENT, 24, 8, 0.4, gate), standing(self, true), standing(self, false), large)
	local spawn: any = table.clone(comer)
	spawn.frame = frame
	spawn.entrance = if gate then entranceOf(self, gate, frame, large) else nil
	return self.director:add(spawn)
end

function Scene.call(self: Scene, fight: Encounters.Fight)
	self.introduction = self.introduction == nil and fight.wave == 1
	if self.gates then
		self.gates:call(math.clamp(fight.entrances, 1, 3), eyes(self))
	end
end

function Scene.begin(self: Scene, fight: Encounters.Fight)
	self.director.options.attackers = fight.attackers
	if self.gates then
		self.gates:begin()
	end
end

function Scene.stands(self: Scene, o: any): boolean
	local f = o.fighter
	return f ~= nil and f.status.alive and at(f).Y > self.options.center.Y - ABYSS
end

function Scene.leave(self: Scene, o: any)
	self.director:remove(o)
end

-- The same one comes in again by another way, whole: it had lost its way in this one.
function Scene.bring(self: Scene, o: any): any
	local comer = table.clone(o.spawn)
	comer.frame, comer.entrance = nil, nil
	self.director:remove(o)
	return self:enter(comer)
end

-- How it stands with an opponent: Busy (near a player, hurt or hurting a moment ago), Chasing (whoever it is after keeps
-- running), or Lost (they stay where they are, and it does not come).
function Scene.mood(self: Scene, o: any): Encounters.Mood
	local f = o.fighter
	if not f or self.clock - (self.stirred[f] or -math.huge) < STIR then
		return "Busy"
	end
	local nearest, anchor = math.huge, nil :: Anchor?
	for _, other in self.options.arena.fighters do
		if other.status.alive and self.options.isPlayer(other) then
			local away = (at(other) - at(f)).Magnitude
			if away < nearest then
				nearest, anchor = away, self.anchors[other]
			end
		end
	end
	if nearest < NEAR + (f.character.kit.radius or 1) then
		return "Busy"
	end
	return if anchor and self.clock - anchor.since > SETTLED then "Lost" else "Chasing"
end

-- Listener.damaged of the arena.
function Scene.damaged(self: Scene, f: any, by: number?)
	self.stirred[f] = self.clock
	for _, other in if by then self.options.arena.fighters else {} do
		if other.id == by then
			self.stirred[other] = self.clock
		end
	end
end

-- Listener.impact of the arena.
function Scene.struck(self: Scene, e: any)
	if self.place then
		self.place:struck(e)
	end
end

-- Afterwards ---------------------------------------------------------------------------------------------------------
function Scene.mend(self: Scene)
	if self.place then
		self.place:mend()
	end
end

-- What lies about goes, and the gates shut.
function Scene.clean(self: Scene)
	self.sweeping = true
	if self.gates then
		self.gates:shut()
	end
end

local function sweep(self: Scene)
	local world, most = self.options.arena.world, 4 -- a few at a time: neither a jerk nor an empty floor from one frame to the next
	for i = #world.structures, 1, -1 do
		local s = world.structures[i]
		if s.isFragment and most > 0 then
			most -= 1
			world:remove(s)
		end
	end
	while most > 0 and #world.drops > 0 do
		most -= 1;
		(table.remove(world.drops) :: any).model:Destroy()
	end
	self.sweeping = most == 0
end

-- How many still have to come out of each gate.
local function waiting(self: Scene): { [number]: number }
	local out: { [number]: number } = {}
	for _, o in self.director.opponents do
		if o.entrance and o.fighter and o.fighter.status.alive then
			local gate = (o.entrance :: any).gate
			out[gate] = (out[gate] or 0) + 1
		end
	end
	return out
end

local function watch(self: Scene)
	local kept: { [any]: Anchor }, stirred: { [any]: number } = {}, {}
	for _, f in self.options.arena.fighters do
		stirred[f] = self.stirred[f] :: any
		if self.options.isPlayer(f) then
			local anchor = self.anchors[f]
			kept[f] = if anchor and ((anchor.at - at(f)) * FLAT).Magnitude < STAYS then anchor else { at = at(f), since = self.clock }
		end
	end
	self.anchors, self.stirred = kept, stirred
end

-- Once per frame, before the arena's own step: whoever charges is not held up by what they break. held: the opponents stand
-- still (tests).
function Scene.step(self: Scene, dt: number, held: boolean?)
	self.clock += dt
	watch(self)
	if not held then
		self.director:step(dt)
	end
	if self.sweeping then
		sweep(self)
	end
	if self.gates then
		self.gates:step(waiting(self))
	end
	if self.place then
		self.place:step(dt, self.options.arena.fighters)
	end
end

return Scene
