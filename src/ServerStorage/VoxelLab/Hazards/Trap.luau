--!strict
-- The life of one danger of the arena: Idle -> Warning -> Activation -> Active -> Deactivation -> Cooldown -> Idle. Pure: times
-- are seconds on whatever clock the caller likes, and nothing here knows a body. What a kind of danger is and does is data and a
-- few functions (Kind, one file each in Kinds); a trap is one of that kind at its place, in one of its rounds.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Schema = require(script.Parent.Parent.Arenas.Schema)

export type State = HazardMotion.State
-- What makes a round begin. Round: the clock, again and again. Near: somebody who steps on it. Struck: a blow that breaks it.
export type When = "Round" | "Near" | "Struck"
-- An impact as the arena tells it, as far as it matters here.
export type Blow = { kind: string, point: Vector3, direction: Vector3, power: number, by: number? }

-- What a kind can do in the world; Hazards has it, tests bring their own.
export type Io = {
	now: number,
	-- Everybody who lives and may be harmed, and what the arena does to them (Arena.harm, Arena.strike).
	bodies: { any },
	harm: (body: any, shape: any) -> number,
	strike: (solid: any) -> () -> (),
	-- Seconds by which a player's body arrives here later than its player moved it: so much longer they may still get away.
	late: (body: any) -> number,
	-- The other traps of the arena.
	others: { Trap },
}
export type Kind = {
	name: string, -- also of its piece and of its curve in HazardMotion
	when: When,
	idle: number, -- seconds between two rounds, or before it can be set off again
	times: HazardMotion.Times,
	set: { [string]: any }, -- its other numbers; a place may have its own (Schema.Trap.set), times and idle as well
	deadly: number, -- 0..1, what it costs a man who stands in it
	giants: boolean?, -- it costs a giant as much, so that he has to mind it as a man does
	passage: boolean?, -- it is a door: a way like any other as long as it rests
	rolled: boolean?, -- there is no getting out of its way, but a roll or a jump goes past it
	stays: boolean?, -- what is left of it is part of the arena from then on: Trap.mend leaves it alone
	once: boolean?, -- it happens once and stays in Deactivation (HazardMotion.EVER) until Trap.mend takes away what is left of it
	waits: ((trap: Trap, io: Io) -> boolean)?, -- no round by the clock begins as long as this is true
	enter: ((trap: Trap, state: State, io: Io) -> ())?, -- it has just come into this state
	-- What of it feet, blades and eyes meet in the state it is in, boxes seen from its place; nil: nothing, ever.
	solid: ((trap: Trap) -> { HazardMotion.Area })?,
	step: ((trap: Trap, io: Io) -> ())?, -- in every step of a round
	struck: ((trap: Trap, blow: Blow, io: Io) -> boolean)?, -- true: it is set off
}
type Fields = {
	id: string, of: string?, kind: Kind, at: CFrame, middle: Vector3, size: Vector3, -- in the world; middle: of `at`
	times: HazardMotion.Times, idle: number, when: When, set: { [string]: any },
	state: State, since: number, -- when that began
	began: number?, -- when the warning of this round did; nil while it rests
	next: number, -- when it can begin again, and by itself does if it goes by the clock
	round: number,
	asleep: boolean, -- no round begins
	gone: boolean, -- it has happened and is no more
	cast: boolean, -- it is there for one round only (Hazards.cast)
	under: any?, -- a trap that fell on this one; as long as it lies there, nothing comes out of the ground here
	met: { [any]: number }, -- when it harmed a body in this round
	asked: { [any]: number }, -- when it was last asked whether it meets a body
	heading: number?, strength: number, by: any?, -- which way it goes (degrees), what is left to break, who set it off
	held: number?, -- the share at which somebody holds it up in this round
	stop: (() -> ())?, -- ends what it does in the arena
	known: { [any]: { HazardMotion.Area } }, reach: number, -- its areas by heading, and a circle round all of them: opponents ask many times a second
}

local Trap = {}
Trap.__index = Trap
export type Trap = typeof(setmetatable({} :: Fields, Trap))

local RANK: { [string]: number } = { Idle = 0 }
for i, state in HazardMotion.ORDER do
	RANK[state] = i
end

local MAN = 0.2 -- studs, a voxel of a man. Those of a monster are larger: it loses fewer of them, and still more of itself
local ASK, LIMB = 0.1 - 1e-3, 1 -- seconds; studs that a foot can be out beyond a body's radius
Trap.LEAST = 1 -- seconds of warning, whatever the data say
Trap.NOTICE = 0.35 -- seconds until a player who sees it moves
Trap.CALM = 4 -- seconds after the traps were woken before the first of them warns

-- Seconds a man needs to get out from the middle of it.
function Trap.wayOut(kind: string, size: Vector3): number
	local widest = 0
	for _, area in HazardMotion.areas(kind, size, 0) do
		widest = math.max(widest, math.min(area.size.X, area.size.Z) / 2)
	end
	return Trap.NOTICE + (widest + 1) / Config.WalkSpeed
end

-- center: the middle of the arena on its ground.
function Trap.new(site: Schema.Trap, kind: Kind, center: CFrame, now: number): Trap
	local set, times = table.clone(kind.set), table.clone(kind.times)
	local idle = kind.idle
	for name, value in site.set or {} do
		if (times :: any)[name] then
			(times :: any)[name] = value
		elseif name == "idle" then
			idle = value
		else
			set[name] = value
		end
	end
	-- Whatever the data say, nobody is struck who could not have walked away. What takes its time to arrive warns that much longer.
	local least = math.max(Trap.LEAST, Trap.wayOut(kind.name, site.size))
	times.Warning = math.max(times.Warning, Trap.LEAST, least - (HazardMotion.harms(kind.name, times) - times.Warning))
	local self: Trap = setmetatable({
		id = site.id, of = site.of, kind = kind, at = center * site.at, middle = (center * site.at).Position, size = site.size, times = times, idle = idle, when = set.when or kind.when, set = set,
		state = "Idle" :: State, since = now, began = nil, next = now, round = 0, asleep = false, gone = false, cast = false, under = nil, met = {}, asked = {},
		heading = nil, strength = 1, by = nil, held = nil, stop = nil, known = {}, reach = 0,
	} :: Fields, Trap)
	for _, area in HazardMotion.areas(kind.name, site.size) do
		self.reach = math.max(self.reach, area.at.Position.Magnitude + Vector3.new(area.size.X, 0, area.size.Z).Magnitude / 2)
	end
	self:wake(now, site.turn)
	return self
end

-- Seconds from one warning to the next.
function Trap.period(self: Trap): number
	return HazardMotion.start(self.times, "Cooldown") + self.times.Cooldown + self.idle
end

-- Rounds may begin from now on. turn: 0..1, where in its round it is then, so that neighbours take turns.
function Trap.wake(self: Trap, now: number, turn: number?)
	self.asleep = false
	self.next = now + Trap.CALM + (if self.when == "Round" then (turn or 0) * self:period() else 0)
end

-- No round begins any more. One that runs ends as everybody expects it to.
function Trap.sleep(self: Trap)
	self.asleep = true
end

-- Begins a round now, if it can. by: who set it off.
function Trap.arm(self: Trap, now: number, by: any?): boolean
	if self.began or self.asleep or self.gone or (self.under and self.under.began) or (now < self.next and self.when ~= "Struck") then
		return false
	end
	self.began, self.by, self.met, self.asked, self.stop, self.held = now, by, {}, {}, nil, nil
	self.round += 1
	return true
end

-- Moves it on to `now`. Returns the states it has come into since the last call, in order; none is ever left out. go: what its
-- round waits for has happened: somebody stands on it, or, by the clock, nothing holds it up.
function Trap.step(self: Trap, now: number, go: boolean): { State }
	local entered: { State } = {}
	if not self.began and go and self.when ~= "Struck" then
		self:arm(now)
	end
	local began = self.began
	if not began then
		return entered
	end
	local state = HazardMotion.at(self.times, now - began)
	for i = RANK[self.state] + 1, if state == "Idle" then #HazardMotion.ORDER else RANK[state] do
		if (self.times :: any)[HazardMotion.ORDER[i]] > 0 then
			self.state = HazardMotion.ORDER[i]
			self.since = began + HazardMotion.start(self.times, self.state)
			table.insert(entered, self.state)
		end
	end
	if state == "Idle" then
		self.state, self.since, self.began = "Idle", began + HazardMotion.start(self.times, "Cooldown") + self.times.Cooldown, nil
		self.next = self.since + self.idle
		table.insert(entered, self.state)
	end
	return entered
end

-- Takes away what lies about of something that happens only once; what has not happened stands as if nobody had touched it.
-- True if that changed anything.
function Trap.mend(self: Trap, now: number): boolean
	local hurt = self.strength < 1 and not self.began
	if hurt then
		self.strength = 1
	elseif self.kind.once and not self.kind.stays and self.began and (self.state == "Active" or self.state == "Deactivation") then
		self.gone, self.began, self.state, self.since = true, nil, "Idle", now
		return true
	end
	return hurt
end

-- How far its moving parts are out.
function Trap.share(self: Trap, now: number): number
	return if self.began then HazardMotion.share(self.kind.name, self.times, now - self.began, self.held) else 0
end

-- Seconds until it harms and until it stops harming, as far as anybody can see it now: nil while it rests.
function Trap.due(self: Trap, now: number): (number?, number?)
	local began = self.began
	if not began then
		return nil, nil
	end
	local from, to = HazardMotion.harms(self.kind.name, self.times)
	local left = began + to - now
	if left <= 0 then
		return nil, nil
	end
	return math.max(0, began + from - now), left
end

-- Where it harms, in the world. For what can go several ways: all of them until it has begun. Not to be changed.
function Trap.areas(self: Trap): { HazardMotion.Area }
	local heading = if self.began or self.gone then self.heading else nil
	local out = self.known[heading or "any"]
	if not out then
		out = HazardMotion.areas(self.kind.name, self.size, heading)
		for _, area in out do
			area.at = self.at * area.at
		end
		self.known[heading or "any"] = out
	end
	return out
end

-- Is a place on the ground so far away that nothing of this trap comes within `radius` of it?
function Trap.far(self: Trap, at: Vector3, radius: number): boolean
	local x, z, reach = at.X - self.middle.X, at.Z - self.middle.Z, self.reach + radius
	return x * x + z * z > reach * reach
end

-- Studs from a place on the ground to the edge of an area, negative inside of it, and which way is out.
function Trap.gap(area: HazardMotion.Area, at: Vector3): (number, Vector3)
	local p = area.at:PointToObjectSpace(at)
	local x, z = math.abs(p.X) - area.size.X / 2, math.abs(p.Z) - area.size.Z / 2
	local sx, sz = if p.X < 0 then -1 else 1, if p.Z < 0 then -1 else 1
	local way: Vector3
	if x > 0 and z > 0 then
		way = Vector3.new(sx * x, 0, sz * z).Unit
	else
		way = if x > z then Vector3.new(sx, 0, 0) else Vector3.new(0, 0, sz)
	end
	local out = area.at:VectorToWorldSpace(way) * Vector3.new(1, 0, 1)
	return if x > 0 and z > 0 then math.sqrt(x * x + z * z) else math.max(x, z), if out.Magnitude > 1e-6 then out.Unit else Vector3.zero
end

-- Whom it may meet now and has not met in this round: whoever stands so near to one of its areas that a foot or an arm can be in
-- it. Asking every voxel of a body is dear, so each is asked only ten times a second. later: seconds since it began to harm. again:
-- seconds after which one it has met is met once more; nil: not in this round.
function Trap.within(self: Trap, io: Io, later: number, again: number?): { any }
	local out, areas = {}, self:areas()
	for _, body in io.bodies do
		local met = self.met[body]
		if (met and not (again and io.now - met >= again)) or later < io.late(body) or io.now - (self.asked[body] or -math.huge) < ASK then
			continue
		end
		local c = body.character
		for _, area in if self:far(c.now.frame.Position, (c.kit.radius or 1) + LIMB) then {} else areas do
			if (Trap.gap(area, c.now.frame.Position)) < (c.kit.radius or 1) + LIMB then
				self.asked[body] = io.now
				table.insert(out, body)
				break
			end
		end
	end
	return out
end

-- Studs from a point to a box whose lower face has its middle at `at`.
function Trap.off(at: CFrame, size: Vector3, point: Vector3): number
	local p = at:PointToObjectSpace(point)
	return Vector3.new(math.max(0, math.abs(p.X) - size.X / 2), math.max(0, p.Y - size.Y, -p.Y), math.max(0, math.abs(p.Z) - size.Z / 2)).Magnitude
end

-- Harms a body with a shape of this trap, and remembers it if that has met it. shape.most: voxels of a man.
function Trap.harm(self: Trap, io: Io, body: any, shape: any)
	shape.what, shape.by = self.kind.name, self.by
	if shape.most then
		shape.most = math.ceil(shape.most * MAN / body.character.structure.grid.voxelSize)
	end
	if io.harm(body, shape) > 0 then
		self.met[body] = io.now
	end
end

-- Whether two areas share ground.
function Trap.overlap(a: HazardMotion.Area, b: HazardMotion.Area): boolean
	local between = (b.at.Position - a.at.Position) * Vector3.new(1, 0, 1)
	for _, axis in { a.at.RightVector, a.at.LookVector, b.at.RightVector, b.at.LookVector } do
		local reach = 0
		for _, area in { a, b } do
			reach += math.abs(area.at.RightVector:Dot(axis)) * area.size.X / 2 + math.abs(area.at.LookVector:Dot(axis)) * area.size.Z / 2
		end
		if math.abs(between:Dot(axis)) >= reach then
			return false
		end
	end
	return true
end

return Trap
