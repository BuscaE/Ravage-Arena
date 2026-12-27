--!strict
-- What a match needs of the real world: the arena that stands, its gates, the opponents, where everybody enters, and that
-- nothing is left lying when it is over. The courses (Encounters, FreeForAll, Duel) know none of this and are handed these
-- functions. One scene for the whole life of the server.
--
-- The arena can change as often as wanted, also in the middle of a run: the next one is built a few pieces per frame on a
-- second site far away (prepare, ready) while the last one is still played in, then everything goes over to it at once
-- (swap) and the last one is taken down behind them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lab = script.Parent.Parent
local Config = require(ReplicatedStorage.VoxelCore.Config)
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local ArenaPlace = require(Lab.ArenaPlace)
local Archetypes = require(Lab.AI.Archetypes)
local Director = require(Lab.AI.Director)
local Encounters = require(Lab.Encounters.Encounters)
local Hazards = require(Lab.Hazards.Hazards)
local Gates = require(Lab.Encounters.Gates)
local Places = require(Lab.Encounters.Places)
local Guide = require(Lab.Arenas.Guide)
local Schema = require(Lab.Arenas.Schema)
local Events = require(script.Parent.Events)
local Spread = require(script.Parent.Spread)

export type Options = {
	arena: any, -- Arena
	center: CFrame, -- of the first site, on the ground
	folder: Instance, -- where it is built
	net: Instance, -- its attributes Gate1, Gate2 ... tell the clients which gates to look at
	group: string?, fence: string?, light: (string | boolean)?, -- as in ArenaPlace.Options
	isPlayer: (fighter: any) -> boolean,
	awake: (fighter: any) -> boolean, -- opponents may go for this player
}
type Built = { place: ArenaPlace.Place, hazards: Hazards.Hazards, spots: { Vector3 } } -- spots: see Spread
type Anchor = { at: Vector3, since: number }
type Fields = {
	options: Options, clock: number,
	place: ArenaPlace.Place?, gates: Gates.Gates?, director: Director.Director,
	hazards: Hazards.Hazards?, -- the dangers of this arena
	spots: { Vector3 }, random: Random, -- where players enter who fight each other, in the world
	site: number, coming: Built?, -- which site is played on; what stands on the other one, ready
	building: number, -- counts what has been begun, so that an older one that is ready late knows it is not wanted
	taking: boolean, -- the last arena is still being taken down
	sweeping: boolean, -- what lies about is being taken away
	introduction: boolean?, -- the very first opponent on this server walks in, to be looked at; nil: nobody has come yet
	stones: number, -- have come down from beyond the rim, on this server
	stirred: { [any]: number }, -- when a fighter was last hurt, or hurt somebody
	anchors: { [any]: Anchor }, -- where a player has stayed, and since when
}

local Scene = {}
Scene.__index = Scene
export type Scene = typeof(setmetatable({} :: Fields, Scene))

local FLAT = Vector3.new(1, 0, 1)
local SITES = { CFrame.identity, CFrame.new(400, 0, 0) } -- from the first; so far apart that neither is seen from the other
local BUDGET = 0.004 -- seconds of each frame for building and taking down
local GATES, CALLED = 8, 4 -- as many as an arena can have, and as are called for one wave
-- Studs under the middle of the arena at which somebody is out of the game, dead or not. Below where a fall kills (Hazards), or the wave
-- would be over before the kill is told.
local ABYSS = 70
local INSIDE, STEP_IN = 4, 9 -- studs beyond its threshold at which somebody is through a gate, and to which they walk
local BARS = 3.5 -- studs behind it at which they wait for the bars to rise
local GIANT = 2 -- Kit.weight of a body that goes through barricades instead of round them, as ArenaPlace has it
local SOON = 4 -- seconds within which a danger counts where somebody enters
local LARGE = 1.5 -- radius of a body that needs a place of its own size
local NEAR, STIR = 12, 4 -- studs from a player, and seconds after a wound, in which an opponent is in the fight
local STONE = Vector3.new(7, 7, 7) -- studs, the mark of one that comes from beyond the rim
local STAYS, SETTLED = 15, 20 -- a player who has kept within so many studs for so many seconds runs from nobody

function Scene.new(options: Options): Scene
	local arena = options.arena
	local self: Scene = setmetatable({
		options = options, clock = 0, place = nil, gates = nil, hazards = nil, spots = {}, random = Random.new(), site = 1, coming = nil, building = 0, taking = false, sweeping = false, introduction = nil, stones = 0, stirred = {}, anchors = {},
		director = Director.new(arena, { isTarget = options.awake }),
	} :: Fields, Scene)
	return self
end

-- The first use of a kit takes a good part of a second; not in the middle of a fight.
function Scene.warm(kit: string)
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
	local frames: { CFrame }, large: { boolean } = {}, {}
	for i, gate in place.gates do
		frames[i], large[i] = gate.frame, false
		for _, w in gate.entrance.waiting do
			large[i] = large[i] or w.large
		end
	end
	local net = self.options.net
	return Gates.new({
		frames = frames, large = large,
		open = function(i: number)
			place:open(i)
		end,
		close = function(i: number)
			place:close(i)
		end,
		tell = function(called: { number })
			for i = 1, GATES do -- where the clients point to
				local gate = called[i]
				net:SetAttribute(`Gate{i}`, if gate then frames[gate].Position else nil)
			end
		end,
	})
end

-- Everything goes on in this arena from now on.
local function settle(self: Scene, built: Built)
	local place = built.place
	self.place, self.gates, self.hazards, self.spots = place, gatesOf(self, place), built.hazards, built.spots
	local arena = self.options.arena
	table.insert(arena.walls, place.loose) -- splinters stop neither blades nor eyes
	arena.ground = place.floor -- nothing else that lies under an edge holds anybody up
	local d = self.director.options
	d.rouse = true
	d.within = function(point: Vector3): boolean
		return place:within(point)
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
	local hazards = built.hazards
	d.danger = function(position: Vector3, radius: number, seconds: number): any
		return hazards:danger(position, radius, seconds)
	end
	-- Its own for each arena, so that nobody follows a way of the last one.
	local guide = Guide.new(function(from: Vector3, to: Vector3, radius: number, heavy: boolean): (Vector3?, boolean)
		return place:way(from, to, radius, heavy)
	end)
	d.guide = function(f: any, wish: Vector3, to: Vector3, now: number): (Vector3, Vector3?)
		return guide:turn(f, wish, to, now)
	end
	if self.options.light ~= false then
		place:shine(if type(self.options.light) == "string" then self.options.light else nil)
	end
end

-- Nobody is in the arena any more; what stood in it is given back, to be taken down.
local function leave(self: Scene): Built?
	self.director:clear()
	local place, hazards = self.place, self.hazards
	if not place or not hazards then
		return nil
	end
	if self.gates then
		self.gates:shut()
	end
	local walls = self.options.arena.walls
	local i = table.find(walls, place.loose)
	if i then
		table.remove(walls, i)
	end
	self.options.arena.ground = nil
	local spots = self.spots
	self.place, self.gates, self.hazards, self.spots = nil, nil, nil, {}
	return { place = place, hazards = hazards, spots = spots }
end

local function raze(built: Built, budget: number?)
	built.hazards:clear()
	built.place:clear(budget)
end

function Scene.clear(self: Scene)
	local last = leave(self)
	if last then
		raze(last)
	end
end

local function raise(self: Scene, configuration: Schema.Configuration, site: number, budget: number?): Built
	local o = self.options
	local place = ArenaPlace.build(configuration, o.center * SITES[site], o.folder, { group = o.group, fence = o.fence, light = false, budget = budget })
	local hazards = Hazards.new(o.arena, {
		harms = function(f: any): boolean
			return not f.safe
		end,
	})
	hazards:start(place :: any)
	hazards:sleep()
	local spots = Spread.spots(configuration, place.grid, if budget then ArenaPlace.pacer(budget) else nil)
	for i, spot in spots do
		spots[i] = place.center:PointToWorldSpace(spot)
	end
	return { place = place, hazards = hazards, spots = spots }
end

-- This arena at once, in place of the one that stands: for the start of the server.
function Scene.build(self: Scene, configuration: Schema.Configuration)
	self:clear()
	settle(self, raise(self, configuration, self.site, nil))
end

-- Begins to build the next arena beside the one that stands. choose: says which, and calls breathe while it thinks.
function Scene.prepare(self: Scene, choose: (breathe: () -> ()) -> Schema.Configuration)
	self.building += 1
	local mine, before = self.building, self.coming
	self.coming = nil
	task.spawn(function()
		if before then
			raze(before, BUDGET)
		end
		while self.taking do
			task.wait() -- the site is not free yet
		end
		local breathe = ArenaPlace.pacer(BUDGET)
		local configuration = choose(breathe)
		if mine ~= self.building then
			return
		end
		local built = raise(self, configuration, 3 - self.site, BUDGET)
		if mine == self.building then
			self.coming = built
		else
			raze(built, BUDGET)
		end
	end)
end

function Scene.ready(self: Scene): boolean
	return self.coming ~= nil
end

-- Over to it. Players are the caller's business: whoever has a body gets a new one, at a start place of this arena.
function Scene.swap(self: Scene)
	local built = assert(self.coming, "the next arena does not stand yet")
	local last = leave(self)
	self:clean()
	self.coming, self.site = nil, 3 - self.site
	if last and last.place.restore then
		last.place.restore() -- its light goes at once, so that the next one finds that of the outside
		last.place.restore = nil
	end
	settle(self, built)
	if last then
		self.taking = true
		task.spawn(function()
			raze(last, BUDGET)
			self.taking = false
		end)
	end
end

-- Whether a player may be there.
function Scene.holds(self: Scene, point: Vector3): boolean
	return self.place == nil or self.place:holds(point)
end

local function middle(self: Scene): CFrame
	return if self.place then self.place.center else self.options.center
end

-- Where a player enters: where no danger is due, far from the opponents, and beside the other players; against each other:
-- anywhere, far from all of them. seat: in a duel the first or the second of its two places.
function Scene.start(self: Scene, against: boolean?, seat: number?): CFrame
	local place, hazards = self.place, self.hazards
	local duel = if place and seat then place.configuration.duel else nil
	if place and duel and duel[seat :: number] then
		return place.center * duel[seat :: number]
	end
	local places: { Places.Place }, safe: { Places.Place } = {}, {}
	if place then
		for i, frame in place.starts do
			places[i] = { frame = frame, large = false }
		end
	else
		places = Places.ring(middle(self), 30, 12)
	end
	for _, p in places do
		if not hazards or not hazards:danger(p.frame.Position, 1, SOON) then
			table.insert(safe, p)
		end
	end
	if #safe > 0 then
		places = safe
	end
	if against then
		local spots: { Vector3 }, others = {}, standing(self, true)
		for _, spot in self.spots do
			if not hazards or not hazards:danger(spot, 1, SOON) then
				table.insert(spots, spot)
			end
		end
		if #spots == 0 then
			for i, p in places do
				spots[i] = p.frame.Position
			end
		end
		local spot = Spread.choose(spots, others, self.random) :: Vector3
		local look = (middle(self).Position - spot) * FLAT
		return if look.Magnitude > 1 then CFrame.lookAlong(spot, look.Unit) else CFrame.new(spot)
	end
	return Places.choose(places, standing(self, false), standing(self, true))
end

-- Where opponents wait behind this gate, or, where there are no gates, a circle.
local function waitingPlaces(self: Scene, gate: number?): { Places.Place }
	if not gate then
		return Places.ring(middle(self), 24, 8, 0.4)
	end
	local g = (self.place :: ArenaPlace.Place).gates[gate]
	local out: { Places.Place } = {}
	for i, w in g.entrance.waiting do
		out[i] = { frame = g.frame * w.at, large = w.large }
	end
	return out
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

local function isLarge(comer: Encounters.Comer): boolean
	return (Kit.get(Archetypes[comer.kind].kit).radius or 0) > LARGE
end

function Scene.enter(self: Scene, comer: Encounters.Comer): any
	local large = isLarge(comer)
	local gate = if self.gates then self.gates:next(eyes(self), large) else nil
	local frame = Places.choose(waitingPlaces(self, gate), standing(self, true), standing(self, false), large)
	local spawn: any = table.clone(comer)
	spawn.frame = frame
	spawn.entrance = if gate then entranceOf(self, gate, frame, large) else nil
	return self.director:add(spawn)
end

function Scene.call(self: Scene, fight: Encounters.Fight)
	self.introduction = self.introduction == nil and fight.wave == 1
	if self.gates then
		local great = false
		for _, comer in fight.comers do
			great = great or isLarge(comer)
		end
		self.gates:call(math.clamp(fight.entrances, 1, CALLED), eyes(self), great)
	end
end

function Scene.begin(self: Scene, fight: Encounters.Fight)
	self.director.options.attackers = fight.attackers
	if self.gates then
		self.gates:begin()
	end
	self:wake()
end

-- The dangers of the arena begin, one after the other, and rest again: they belong to fights.
function Scene.wake(self: Scene)
	if self.hazards then
		self.hazards:wake()
	end
end
function Scene.rest(self: Scene)
	if self.hazards then
		self.hazards:sleep()
	end
end

-- What the arena does of its own in this fight, if it does anything. nth: which one this is in it. danger: of the wave.
function Scene.event(self: Scene, nth: number, boss: boolean, danger: number): Events.Event?
	local place, hazards = self.place, self.hazards
	local event = if place then place.configuration.event else nil
	if not place or not hazards or not event or not Events.comes(event.id, nth, boss, danger, place.configuration.seed) then
		return nil
	end
	return Events.new(event.id, {
		bodies = function(): { Events.Body }
			local out: { Events.Body } = {}
			for _, f in self.options.arena.fighters do
				if f.status.alive and f.character.active and not f.safe and place:within(at(f)) then
					table.insert(out, { id = f, player = self.options.isPlayer(f), at = place.center:PointToObjectSpace(at(f)) })
				end
			end
			return out
		end,
		stone = function(where: Vector3): boolean
			local spot = Events.spot(place.grid, where, STONE.X, event.from)
			if not spot then
				return false
			end
			self.stones += 1
			return hazards:cast({ id = `Hurled{self.stones}`, kind = "HurledStone", at = spot, size = STONE }) ~= nil
		end,
	}, self.random)
end

function Scene.stands(self: Scene, o: any): boolean
	local f = o.fighter
	return f ~= nil and f.status.alive and at(f).Y > middle(self).Y - ABYSS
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
	if self.hazards then
		self.hazards:struck(e)
	end
end

-- Afterwards ---------------------------------------------------------------------------------------------------------
function Scene.mend(self: Scene)
	if self.place then
		self.place:mend()
	end
	if self.hazards then
		self.hazards:mend()
	end
end

-- What lies about goes, the gates shut, and the dangers rest.
function Scene.clean(self: Scene)
	self.sweeping = true
	self:rest()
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
	if self.hazards then
		self.hazards:step()
	end
end

return Scene
