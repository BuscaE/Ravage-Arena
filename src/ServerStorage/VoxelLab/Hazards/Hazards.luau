--!strict
-- Runs the dangers of the arena that is being played. Server only: it decides when a trap warns and strikes and whom it meets;
-- what it does to a body goes through the arena like every blow (Arena.harm, Arena.strike), and the clients draw what
-- HazardMotion makes of a few attributes (Site).

local Trap = require(script.Parent.Trap)
local Site = require(script.Parent.Site)
local Schema = require(script.Parent.Parent.Arenas.Schema)

-- The arena as it was built (ArenaPlace.Place), as far as it matters here. model: nil: nothing is built (tests).
export type Place = {
	configuration: { traps: { Schema.Trap } }, center: CFrame, model: Model?,
	obstacle: ((any, id: string) -> { model: Model }?)?, count: ((any, id: string, stands: boolean) -> ())?,
	danger: ((any, id: string, areas: { { at: CFrame, size: Vector3 } }?) -> ())?, -- the ways of opponents lead round it
	bar: ((any, id: string, boxes: { { at: CFrame, size: Vector3 } }?) -> ())?, -- it stands in their way, or no longer (nil)
}
export type Options = {
	now: (() -> number)?, -- the clock that clients know as well; nil: the server's
	kinds: { [string]: Trap.Kind }?, -- in place of those in Kinds
	depth: number?, -- studs below the arena's ground at which whoever falls is lost; nil: DEPTH
	harms: ((fighter: any) -> boolean)?, -- whom they touch; nil: everybody who lives
}
-- How dangerous a place is. level: 0..1; way, out: which way leads out, and how many studs until there; due: seconds until it
-- strikes, nil for a trap that rests.
export type Danger = { level: number, way: Vector3, out: number, due: number?, trap: Trap.Trap }
type Fields = {
	arena: any, options: Options, place: Place?, traps: { Trap.Trap }, sites: { [Trap.Trap]: Site.Site }, folder: Folder?, asleep: boolean,
	marked: { [Trap.Trap]: boolean }, -- those that the ways lead round
	barred: { [Trap.Trap]: boolean }, -- those that shut a way now
	stats: { steps: number, time: number, worst: number },
}

local Hazards = {}
Hazards.__index = Hazards
export type Hazards = typeof(setmetatable({} :: Fields, Hazards))

-- Studs. The dark at the bottom of a shaft begins 50 below, so a body falls into it whole and is gone there.
local DEPTH = 54
local LONGEST = 2 -- seconds of a fall at most, whatever there is on its way; down to DEPTH it takes 1.3
local SUNK = 6 -- studs below that at which whatever else has fallen is taken away
local TIDY = 6 -- steps between two looks for that
local GONE = { id = "Abyss", kind = "Cut", damage = 255, minSpeed = 0, mass = 0, impulse = 0, stagger = 0, shove = 0 }
local LATE = 0.15 -- seconds at most that a player's body may be behind its player
local RESTS, WAITS = 0.15, 0.5 -- level of a trap that rests, and of one that strikes later than was asked, as shares of a full one

function Hazards.new(arena: any, options: Options?): Hazards
	return setmetatable({ arena = arena, options = options or {}, place = nil, traps = {}, sites = {}, marked = {}, barred = {}, folder = nil, asleep = false, stats = { steps = 0, time = 0, worst = 0 } } :: Fields, Hazards)
end

local function clock(self: Hazards): number
	local now = self.options.now
	return if now then now() else workspace:GetServerTimeNow()
end

local function kindOf(self: Hazards, name: string): Trap.Kind
	local kinds = self.options.kinds
	local own = if kinds then kinds[name] else nil
	return own or (require :: any)(script.Parent.Kinds:FindFirstChild(name) or error(`there is no danger {name}`))
end

-- Puts up the traps of an arena, instead of those there were. They begin a few seconds later, one after the other.
function Hazards.start(self: Hazards, place: Place)
	self:clear()
	self.place, self.asleep = place, false
	local now, folder = clock(self), nil :: Folder?
	if place.model then
		local made = Instance.new("Folder")
		made.Name, made.Parent, folder = "Hazards", place.model, made
		self.folder = made
	end
	for _, spot in place.configuration.traps do
		local trap = Trap.new(spot, kindOf(self, spot.kind), place.center, now)
		table.insert(self.traps, trap)
		if folder then
			local stands = if spot.of and place.obstacle then place:obstacle(spot.of) else nil
			self.sites[trap] = Site.build(trap, folder, if stands then stands.model else nil)
		end
	end
end

-- A danger at a place that is known only now, for one round, which begins at once with its whole warning; then nothing is left of it.
-- spot: as in a layout, seen from the middle of the arena, with an id that no other has. nil: they sleep, or there is no arena.
function Hazards.cast(self: Hazards, spot: Schema.Trap): Trap.Trap?
	local place = self.place
	if not place or self.asleep then
		return nil
	end
	for _, other in self.traps do
		assert(other.id ~= spot.id, `there is a danger {spot.id} already`)
	end
	local now = clock(self)
	local trap = Trap.new(spot, kindOf(self, spot.kind), place.center, now)
	trap.cast, trap.next = true, now
	trap:arm(now)
	table.insert(self.traps, trap)
	if self.folder then
		self.sites[trap] = Site.build(trap, self.folder, nil)
	end
	return trap
end

function Hazards.clear(self: Hazards)
	for _, trap in self.traps do
		if trap.stop then
			trap.stop()
		end
	end
	if self.folder then
		self.folder:Destroy()
		self.folder = nil
	end
	self.place = nil
	table.clear(self.traps)
	table.clear(self.sites)
	table.clear(self.marked)
	table.clear(self.barred)
end

-- Whom a danger can meet.
local function living(self: Hazards): { any }
	local bodies, harms = {}, self.options.harms
	for _, f in self.arena.fighters do
		if f.status.alive and f.character.active and (not harms or harms(f)) then
			table.insert(bodies, f)
		end
	end
	return bodies
end

local function write(self: Hazards, trap: Trap.Trap)
	local site, place = self.sites[trap], self.place
	if site then
		Site.write(site, trap, living(self))
	end
	local coming = trap.began ~= nil and (trap.state == "Warning" or trap.state == "Activation" or trap.state == "Active")
	if place and place.danger and coming ~= (self.marked[trap] or false) then
		self.marked[trap] = coming
		place:danger(trap.id, if coming then trap:areas() else nil)
	end
	-- What is solid of it at this moment, as the legs meet it: later than its state says if somebody stood in it, and never at all if so.
	if place and place.bar and site and not trap.of then
		local boxes = Site.walls(site, trap)
		if (#boxes > 0) ~= (self.barred[trap] or false) then
			self.barred[trap] = #boxes > 0
			place:bar(trap.id, if #boxes > 0 then boxes else nil)
		end
	end
	if place and place.count and trap.of and trap.kind.solid then
		place:count(trap.of, not trap.gone and (not trap.began or trap.state == "Warning"))
	end
end

-- No round begins any more; those that run end as they always do. For the time between two waves.
function Hazards.sleep(self: Hazards)
	self.asleep = true
	for _, trap in self.traps do
		trap:sleep()
	end
end

-- They begin again, one after the other.
function Hazards.wake(self: Hazards)
	self.asleep = false
	local now = clock(self)
	for i, trap in self.traps do
		trap:wake(now, (i * 0.618) % 1)
	end
end

-- Takes away what lies about of what has fallen.
function Hazards.mend(self: Hazards)
	local now = clock(self)
	for _, trap in self.traps do
		if trap:mend(now) then
			write(self, trap)
		end
	end
end

local function io(self: Hazards, now: number): Trap.Io
	local arena = self.arena
	return {
		now = now, bodies = living(self), others = self.traps,
		harm = function(body: any, shape: any): number
			return arena:harm(body, shape)
		end,
		strike = function(solid: any): () -> ()
			return arena:strike(solid)
		end,
		late = function(body: any): number
			return math.min(body.rtt or 0, LATE)
		end,
	}
end

-- An impact as the arena tells it, of any kind: what has to be broken is broken by blows.
function Hazards.struck(self: Hazards, blow: Trap.Blow)
	for _, trap in self.traps do
		local struck = trap.kind.struck
		if struck and not trap.gone and not trap.asleep then
			local before, world = trap.strength, io(self, clock(self))
			if struck(trap, blow, world) then
				local by: any = nil
				for _, f in self.arena.fighters do
					by = if f.id == blow.by then f else by
				end
				trap:arm(world.now, by)
			end
			if trap.strength ~= before then
				write(self, trap)
			end
		end
	end
end

-- Whoever has fallen out of the arena does not come back, and whoever pushed them has the credit. That goes for bodies as well which no
-- trap touches. What has come off somebody and fallen as deep is taken away, and so are weapons.
local function abyss(self: Hazards, world: Trap.Io)
	local place, arena = self.place, self.arena
	if not place then
		return
	end
	local least = place.center.Position.Y - (self.options.depth or DEPTH)
	for _, body in arena.fighters do
		local now = body.character.now
		local falls = now.action ~= nil and now.action.move == "Falling" and now.actionT > LONGEST
		if body.status.alive and body.character.active and (falls or now.frame.Position.Y < least) then
			world.harm(body, { what = "Abyss", profile = GONE, inside = function(): number?
				return 0 -- all of it
			end })
		end
	end
	if self.stats.steps % TIDY ~= 0 then
		return
	end
	local living: { [any]: boolean } = {}
	for _, body in arena.fighters do
		living[body.character.structure] = body.character.active
	end
	local structures, drops = arena.world.structures, arena.world.drops
	for i = #structures, 1, -1 do
		local s = structures[i]
		if not living[s] and s.view.root.CFrame.Position.Y < least - SUNK then
			arena.world:remove(s)
		end
	end
	for _, drop in drops do
		local part = drop.model.PrimaryPart
		if part and part.CFrame.Position.Y < least - SUNK then
			drop.model:Destroy() -- the world forgets it in its next step
		end
	end
end

-- Once per frame, before the arena's own step.
function Hazards.step(self: Hazards)
	local t0 = os.clock()
	debug.profilebegin("Hazards")
	local world = io(self, clock(self))
	abyss(self, world)
	local over = false
	for _, trap in self.traps do
		local kind, resting, held = trap.kind, trap.began == nil, trap.held
		local go = trap.when == "Round"
		if resting and not trap.asleep and world.now >= trap.next then
			for _, area in if trap.when == "Near" then trap:areas() else {} do
				for _, f in world.bodies do
					go = go or Trap.gap(area, f.character.now.frame.Position) < 0
				end
			end
			go = go and not (kind.waits and kind.waits(trap, world))
		end
		local entered = trap:step(world.now, go)
		for _, state in entered do
			if kind.enter then
				kind.enter(trap, state, world)
			end
		end
		if kind.step and trap.began then
			kind.step(trap, world)
		end
		local site = self.sites[trap]
		if #entered > 0 or resting ~= (trap.began == nil) or held ~= trap.held or (site and site.waits) then
			write(self, trap)
		end
		over = over or (trap.cast and not trap.began)
	end
	for i = if over then #self.traps else 0, 1, -1 do
		local trap = self.traps[i]
		if trap.cast and not trap.began then
			local site = self.sites[trap]
			if site then
				site.model:Destroy()
			end
			self.sites[trap], self.marked[trap], self.barred[trap] = nil, nil, nil
			table.remove(self.traps, i)
		end
	end
	debug.profileend()
	local spent = os.clock() - t0
	self.stats.steps += 1
	self.stats.time += spent
	self.stats.worst = math.max(self.stats.worst, spent)
end

-- How dangerous it is for a body of that radius to be at a place within so many seconds, and which way is out; nil: not at all.
-- Of several dangers the worst. It says no more than a player can see.
function Hazards.danger(self: Hazards, position: Vector3, radius: number, seconds: number): Danger?
	local now = clock(self)
	local worst: Danger? = nil
	for _, trap: Trap.Trap in self.traps do
		if trap:far(position, radius) then
			continue
		end
		local due = trap:due(now)
		if not due and (trap.began or trap.gone or trap.when == "Struck" or trap.kind.passage) then
			continue -- it is over, nothing happens unless somebody breaks it, or it is an open door
		end
		for _, area in trap:areas() do
			local gap, way = Trap.gap(area, position)
			if gap >= radius or math.abs(area.at:PointToObjectSpace(position).Y) > area.size.Y + 3 then
				continue
			end
			local level = trap.kind.deadly * (if not due then RESTS elseif due <= seconds then 1 else WAITS)
			if not worst or level > worst.level then
				worst = { level = level, way = way, out = radius - gap, due = due, trap = trap :: any }
			end
		end
	end
	return worst
end

return Hazards
