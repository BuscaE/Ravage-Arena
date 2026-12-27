--!strict
-- The opponents of one arena: puts them in, thinks for them, steps them, takes turns for them and takes their bodies
-- away again. Server only. Call step(dt) once per frame, before Arena:step(dt).
-- Thinking is spread out: each opponent decides THINK times a second in its own phase, less often when nobody is near;
-- steering runs every step.
-- Several on one target take turns: one goes in, the others spread out in front of it where they can be seen, out of reach.
-- Between two of them there is time for an answer. Whose turn it is goes by who has waited longest, and to whom the target
-- is not looking if that is what they live by. A turn that leads to nothing is lost.

local CombatState = require(game:GetService("ReplicatedStorage").VoxelCore.CombatState)
local Obstacles = require(script.Parent.Parent.Obstacles)
local Legs = require(script.Parent.Parent.Legs)
local Adaptation = require(script.Parent.Adaptation)
local Archetypes = require(script.Parent.Archetypes)
local Brain = require(script.Parent.Brain)
local Ground = require(script.Parent.Ground)
local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Skill = require(script.Parent.Skill)

export type Options = {
	seed: number?,
	attackers: number?, -- how many may go for the same target at once; may be changed while it runs
	visible: ((from: Vector3, to: Vector3) -> boolean)?,
	isTarget: ((fighter: any) -> boolean)?, -- default: anyone this director does not run
	-- The place it all happens in, if there is more to it than a floor:
	within: ((Vector3) -> boolean)?, -- nobody walks out of it of their own will
	through: ((fighter: any) -> { Instance })?, -- what this one breaks instead of walking round it
	danger: ((position: Vector3, radius: number, seconds: number) -> Mind.Danger?)?, -- what the ground does there within so many seconds
	-- The way round walls and up ramps, for a wish to go there; second: the next place on it, nil: straight on.
	guide: ((fighter: any, wish: Vector3, to: Vector3, now: number) -> (Vector3, Vector3?))?,
	rouse: boolean?, -- whoever has lost all targets hears where the nearest one is
	onRequest: ((fighter: any, intent: any, ok: boolean, why: string?) -> ())?,
}
-- Somebody who waits behind a gate and comes in through it when it is open. Until then nothing else counts.
export type Entrance = {
	to: Vector3, -- a point on the ground inside
	bars: () -> Vector3?, -- where to wait for it to open; nil: stay (nobody has called yet)
	passes: () -> boolean, -- it can be walked through
	inside: (at: Vector3) -> boolean, -- it is through
	runs: boolean?, -- and hurries on to the nearest target; nil: walks in, and is itself from there on
}
export type Spawn = {
	entrance: Entrance?,
	kind: string, -- an archetype
	personality: string?, -- of Personalities; nil: the archetype's own
	skill: number?, -- 0..1 (Skill); nil: as the archetype is written
	elite: boolean?, -- a master of its kind (Skill)
	adapts: Adaptation.Options?, -- learns what its targets do; nil: as the archetype says
	frame: CFrame,
	respawn: number?, -- seconds after its death the next one comes; nil: never
	kit: any?, loadout: { string }?, -- override the archetype's
}
export type Opponent = {
	spawn: Spawn, fighter: any?, brain: Brain.Brain?, legs: Legs.Legs?,
	nextThink: number, again: number?, -- respawn due, or removal of the body
	turnAt: number, -- when it last had a turn, or lost one
	struckAt: number, -- when it last was seen striking during its turn, or got it
	struck: boolean, -- it has struck in this turn
	entrance: Entrance?, -- not through it yet
	out: { way: Vector3, from: Vector3?, by: number, stopped: number? }?, -- comes out of its gate: which way, where the threshold was, until when at most; since when somebody is in its way
	hurry: number?, -- on the run to its target; the voxels it had when it set out
	alone: number, -- since when it has known of nobody
	next: Vector3?, -- the next place on its way (Options.guide)
}
export type Stats = { thinks: number, thinkTime: number, steps: number, stepTime: number, worstStep: number }

local Director = {}
Director.__index = Director

local THINK, IDLE = 1 / 20, 1 / 5
local NEAR = 24 -- studs from which on it thinks quickly
local GAP = 0.4 -- seconds between the end of one opponent's last blow and the next one going in
local HOLD = 3.5 -- seconds a turn lasts without a blow
local GRACE = 0.5 -- seconds for which it is kept for somebody who is not ready just now
local FRESH = 0.12 -- so long somebody who asked for the turn counts as asking
local WAITED, UNSEEN = 30, 3 -- most seconds of waiting that count, and what a flanker's blind side is worth in them
local ARC, APART = math.rad(150), math.rad(70) -- the part of the circle in front of a target that is shared, and the most that one takes
local GREETED = 10 -- studs at which somebody in its way is noticed in the gate
-- Studs from the threshold before it stays anywhere: nobody fights in a gateway who can help it. A man lets himself be
-- stopped by whoever stands within reach; a body of at least LARGE comes out whatever is done to it.
local OUT, FAR_OUT, REACH, LARGE = 9, 15, 6.5, 1.5
local CLEAR = 4.5 -- studs from the threshold before which nobody begins a blow
local STOPPED, PAST = 2, math.rad(40) -- seconds it tries to get past somebody who stands in its way, and how far aside it goes for that
local OUT_BY = 8 -- seconds after which it has been stopped after all
local ROOM = 1.5 -- studs between it and its target that no way round has to look into
local RUN, SLOWEST = 1.5, 1.25 -- times its own speed for whoever hurries, and what even the slow ones manage: times full speed
local ARRIVED = 25 -- studs from its target at which it stops running and does things its own way
local ALONE = 1.5 -- seconds without a target after which it hears of one (Options.rouse)
local BLIND = 12 -- studs ahead that matter for the way, when it goes nowhere in particular
local LINGER = 8 -- a dead body stays this long when nothing respawns

type Fields = {
	arena: any, options: Options, seed: number, clock: number, opponents: { Opponent }, spawned: number,
	turns: { [any]: { [any]: number } }, -- target -> who is going for it, and when they last asked to go on
	freed: { [any]: number }, -- target -> when somebody last gave up its turn
	wants: { [any]: { [any]: number } }, -- target -> who asked for a turn, and when
	sweepAt: number,
	stats: Stats,
}
export type Director = typeof(setmetatable({} :: Fields, Director))

function Director.new(arena: any, options: Options?): Director
	local o: Options = options or {}
	return setmetatable({
		arena = arena, options = o, seed = o.seed or 1, clock = 0, opponents = {}, spawned = 0, turns = {}, freed = {}, wants = {}, sweepAt = 0,
		stats = { thinks = 0, thinkTime = 0, steps = 0, stepTime = 0, worstStep = 0 },
	} :: Fields, Director)
end

function Director.owns(self: Director, fighter: any): boolean
	for _, o in self.opponents do
		if o.fighter == fighter then
			return true
		end
	end
	return false
end

local function placeOf(self: Director, fighter: any): Opponent?
	for _, o in self.opponents do
		if o.fighter == fighter then
			return o
		end
	end
	return nil
end

-- Whoever had a turn waits for the next one from the start. A turn that was given back before a blow could come of it, because
-- the other turned round or had to be guarded against, costs only half of the waiting. pausing: it would give the turn back
-- now, but may be ready again in a moment.
local function release(self: Director, fighter: any, pausing: boolean?)
	for target, holders in self.turns do
		local at = holders[fighter]
		if at and not (pausing and self.clock - at < GRACE) then
			holders[fighter] = nil :: any
			self.freed[target] = self.clock
			local o = placeOf(self, fighter)
			if o then
				o.turnAt = if o.struck or self.clock - o.struckAt > HOLD then self.clock else (o.turnAt + self.clock) / 2
			end
		end
	end
end

-- Is another opponent on this target too?
local function crowded(self: Director, fighter: any, target: any): boolean
	for _, o in self.opponents do
		if o.fighter and o.fighter ~= fighter and o.fighter.status.alive and o.brain and o.brain.target == target then
			return true
		end
	end
	return false
end

-- Seconds for which none of the others on this target has struck at it, or has begun to take its measure.
local function quiet(self: Director, fighter: any, target: any): number
	local since = -math.huge
	for _, o in self.opponents do
		local brain = o.brain
		if brain and o.fighter ~= fighter and o.fighter.status.alive and brain.target == target then
			local action = o.fighter.machine.action
			if action and action.kind == "Attack" then
				return 0
			elseif brain.idleSince < math.huge then
				since = math.max(since, brain.idleSince)
			end
		end
	end
	return self.clock - since
end

-- A fighter with several on them is only struck by somebody in front of them.
local function behind(fighter: any, target: any): boolean
	local frame = target.character.now.frame
	local to = (fighter.character.now.frame.Position - frame.Position) * Vector3.new(1, 0, 1)
	return to.Magnitude > 1e-3 and frame.LookVector:Dot(to.Unit) < 0
end

-- How much it is this one's turn.
local function due(self: Director, o: Opponent, target: any): number
	local score = math.min(self.clock - o.turnAt, WAITED)
	if o.brain and o.brain.archetype.flank then
		local frame = target.character.now.frame
		local to = (o.fighter.character.now.frame.Position - frame.Position) * Vector3.new(1, 0, 1)
		if to.Magnitude > 1e-3 and frame.LookVector:Dot(to.Unit) < 0.7 then
			score += UNSEEN
		end
	end
	return score
end

local function claim(self: Director, fighter: any, target: any): boolean
	local holders = self.turns[target] or {}
	self.turns[target] = holders
	local o = placeOf(self, fighter) :: Opponent
	if crowded(self, fighter, target) then
		if behind(fighter, target) then
			return false
		elseif holders[fighter] then
			local action = fighter.machine.action
			if action and action.kind == "Attack" then
				o.struckAt, o.struck = self.clock, true
			elseif self.clock - o.struckAt > HOLD then
				release(self, fighter)
				return false
			end
			holders[fighter] = self.clock
			return true
		end
		local wants = self.wants[target] or {}
		self.wants[target] = wants
		wants[fighter] = self.clock
		if self.clock - (self.freed[target] or -GAP) < GAP then
			return false
		end
		local own = due(self, o, target)
		for other, at in wants do
			local rival = if other ~= fighter and self.clock - at < FRESH and other.status.alive then placeOf(self, other) else nil
			if rival and due(self, rival, target) > own then
				return false
			end
		end
	end
	if holders[fighter] then
		holders[fighter] = self.clock
		return true
	end
	local count = 0
	for holder in holders do
		if (holder.status.alive and holder.character.active) == true then
			count += 1
		else
			holders[holder] = nil :: any
		end
	end
	if count >= (self.options.attackers or 1) then
		return false
	end
	release(self, fighter)
	holders[fighter] = self.clock
	o.struckAt, o.struck = self.clock, false
	return true
end

-- Which way round the target it should go to stand clear of the others there: 1 or -1 (Footwork's side) and how much, 0..1.
local function spread(self: Director, fighter: any, target: any): (number, number)
	local middle = target.character.now.frame.Position
	local function bearing(f: any): number
		local to = f.character.now.frame.Position - middle
		return math.atan2(to.X, to.Z)
	end
	local own = bearing(fighter)
	local count, nearest = 1, math.pi :: number
	for _, o in self.opponents do
		if o.fighter and o.fighter ~= fighter and o.fighter.status.alive and o.brain and o.brain.target == target then
			local apart = (bearing(o.fighter) - own + math.pi) % (2 * math.pi) - math.pi
			count += 1
			if math.abs(apart) < math.abs(nearest) then
				nearest = apart
			end
		end
	end
	if count == 1 then
		return 1, 0
	end
	local wanted = math.min(ARC / (count - 1), APART)
	return if nearest > 0 then -1 else 1, math.clamp(1 - math.abs(nearest) / wanted, 0, 1)
end

local function legsFor(self: Director, fighter: any): Legs.Legs
	local arena = self.arena
	return Legs.new(fighter.character, {
		exclude = arena.walls, group = arena.group, within = self.options.within, falls = self.options.within ~= nil,
		ground = function(): { Instance }?
			return arena.ground
		end,
		through = if self.options.through then function(): { Instance }
			return (self.options.through :: any)(fighter)
		end else nil,
		others = function()
			local list = {}
			for _, f in arena.fighters do
				if f.status.alive then
					table.insert(list, f.character)
				end
			end
			return list
		end,
	})
end

-- May it fight that one? Nobody goes for whom his blows would only go past.
local function wants(self: Director, fighter: any, other: any): boolean
	if CombatState.spares(fighter, other) then
		return false
	end
	local isTarget = self.options.isTarget
	return if isTarget then isTarget(other) else not self:owns(other)
end

local function enter(self: Director, o: Opponent)
	local archetype = Skill.at(assert(Archetypes[o.spawn.kind], `there is no archetype {o.spawn.kind}`), o.spawn.skill or Skill.AVERAGE, o.spawn.elite)
	local arena = self.arena
	local fighter = arena:spawn({
		kit = o.spawn.kit, kitName = archetype.kit, tempo = archetype.tempo, tells = archetype.tells, steady = archetype.steady, frame = o.spawn.frame,
		weapon = (o.spawn.loadout or archetype.loadout)[1], loadout = o.spawn.loadout or archetype.loadout,
	})
	self.spawned += 1
	local visible = self.options.visible
	o.fighter = fighter
	o.legs = legsFor(self, fighter)
	o.again = nil
	o.nextThink = self.clock + (self.spawned % 4) * THINK / 4
	o.turnAt, o.struckAt = self.clock, self.clock
	o.entrance, o.alone = o.spawn.entrance, -math.huge
	o.out = if o.entrance then { way = ((o.entrance.to - o.spawn.frame.Position) * Vector3.new(1, 0, 1)).Unit, from = nil, by = math.huge } else nil
	o.hurry = if o.entrance and o.entrance.runs then fighter.character.structure.grid.count else nil
	o.brain = Brain.new(fighter, archetype, Random.new(self.seed * 7919 + self.spawned), {
		request = function(intent: any): (boolean, string?)
			local ok, why = arena:request(fighter, intent)
			if self.options.onRequest then
				self.options.onRequest(fighter, intent, ok, why)
			end
			return ok, why
		end,
		visible = visible or function(from: Vector3, to: Vector3): boolean
			return Obstacles.visible(from, to, arena.walls, arena.group)
		end,
		ready = function(weapon: string, move: string): boolean
			return (fighter.machine.readyAt[`{weapon}/{move}`] or 0) <= arena.clock
		end,
		climb = function(move: string): Vector3?
			local yaw = arena:climbable(fighter, move)
			return if yaw then CFrame.Angles(0, yaw, 0).LookVector else nil
		end,
		claim = function(target: any): boolean
			return claim(self, fighter, target)
		end,
		release = function(pausing: boolean?)
			release(self, fighter, pausing)
		end,
		crowded = function(target: any): boolean
			return crowded(self, fighter, target)
		end,
		quiet = function(target: any): number
			return quiet(self, fighter, target)
		end,
		spread = function(target: any): (number, number)
			return spread(self, fighter, target)
		end,
		targets = function(): { any }
			local list = {}
			for _, f in arena.fighters do
				local wanted = wants(self, fighter, f)
				if f ~= fighter and wanted and f.character.active then
					table.insert(list, f)
				end
			end
			return list
		end,
		allies = function(): { any }
			local list = {}
			for _, other in self.opponents do
				if other.fighter then
					table.insert(list, other.fighter)
				end
			end
			return list
		end,
		drops = function(): { any }
			return arena.world.drops
		end,
		danger = self.options.danger,
		guide = if self.options.guide then function(wish: Vector3, to: Vector3): Vector3
			local turned, next = (self.options.guide :: any)(fighter, wish, to, self.clock)
			o.next = next
			return turned
		end else nil,
	}, o.spawn.personality, o.spawn.adapts or archetype.adapts)
end

local function leave(self: Director, o: Opponent)
	local fighter = o.fighter
	if not fighter then
		return
	end
	release(self, fighter)
	self.turns[fighter], self.wants[fighter] = nil, nil
	self.arena:remove(fighter)
	o.fighter, o.brain, o.legs = nil, nil, nil
end

-- A lasting place for one opponent; it is there at once and, with `respawn`, comes back after dying.
function Director.add(self: Director, spawn: Spawn): Opponent
	local o: Opponent = { spawn = spawn, fighter = nil, brain = nil, legs = nil, nextThink = 0, again = nil, turnAt = 0, struckAt = 0, struck = false, entrance = nil, out = nil, hurry = nil, alone = 0, next = nil }
	table.insert(self.opponents, o)
	enter(self, o)
	return o
end

function Director.remove(self: Director, o: Opponent)
	local i = table.find(self.opponents, o)
	if i then
		leave(self, o)
		table.remove(self.opponents, i)
	end
end

function Director.clear(self: Director)
	for i = #self.opponents, 1, -1 do
		self:remove(self.opponents[i])
	end
	table.clear(self.turns)
	table.clear(self.wants)
	table.clear(self.freed)
end

-- Everything keyed by a fighter is let go once that fighter is dead or out of the arena.
local function forget(self: Director)
	local living: { [any]: boolean } = {}
	for _, f in self.arena.fighters do
		if f.status.alive and f.character.active then
			living[f] = true
		end
	end
	for _, map in { self.turns, self.wants } :: { { [any]: { [any]: any } } } do
		for target, list in map do
			for fighter in list do
				if not living[fighter] then
					list[fighter] = nil
				end
			end
			if not living[target] then
				map[target] = nil
			end
		end
	end
	for target in self.freed do
		if not living[target] then
			self.freed[target] = nil
		end
	end
	for _, o in self.opponents do
		if o.brain then
			o.brain:forget(living)
		end
	end
end

-- Seconds until its next decision: nobody can tell how often somebody thinks who is far from everybody.
local function pause(self: Director, fighter: any, brain: Brain.Brain): number
	local at = fighter.character.now.frame.Position
	if fighter.machine.action or brain.target then
		local target = brain.target
		if not target or (target.character.now.frame.Position - at).Magnitude < NEAR then
			return THINK
		end
	end
	for _, f in self.arena.fighters do
		if f ~= fighter and f.status.alive and (f.character.now.frame.Position - at).Magnitude < NEAR and not self:owns(f) then
			return THINK
		end
	end
	return IDLE
end

local function nearest(self: Director, fighter: any): (any?, number)
	local best, least = nil, math.huge
	for _, f in self.arena.fighters do
		if f ~= fighter and f.status.alive and f.character.active then
			local wanted = wants(self, fighter, f)
			local away = (f.character.now.frame.Position - fighter.character.now.frame.Position).Magnitude
			if wanted and away < least then
				best, least = f, away
			end
		end
	end
	return best, least
end

local function paceOf(o: Opponent): number
	return math.max((o.brain :: any).archetype.temper.walk * RUN, SLOWEST)
end

-- How far ahead matters what stands there: not beyond the next place on its way, where it turns.
local function before(o: Opponent, away: number): number
	local next = o.next
	return if next then math.min(away, ((next - o.fighter.character.now.frame.Position) * Vector3.new(1, 0, 1)).Magnitude) else away
end

-- Whether it is still on its way in and does nothing else.
local function entering(self: Director, o: Opponent): boolean
	local entrance, fighter = o.entrance, o.fighter
	if not entrance then
		return false
	end
	local at = fighter.character.now.frame.Position
	if entrance.inside(at) then
		o.entrance = nil
		if o.out then
			o.out.from, o.out.by = at, self.clock + OUT_BY
		end
		;(o.brain :: any).post = at -- where it strolls about when it has nobody
		return false
	end
	local passes = entrance.passes()
	if passes and select(2, nearest(self, fighter)) < GREETED then
		return false -- somebody stands in the gateway
	end
	local way = (entrance.to - at) * Vector3.new(1, 0, 1)
	local wish = way.Unit
	if not passes then
		local bars = if o.hurry then entrance.bars() else nil -- whoever is in a hurry stands at the bars while they rise
		local left = if bars then ((bars - at) * Vector3.new(1, 0, 1)).Magnitude else 0
		wish = if bars and left > 0.3 then (bars - at) * Vector3.new(1, 0, 1) / left * math.min(1, left / 2) else Vector3.zero
	end
	;(o.legs :: Legs.Legs):steer(wish, math.atan2(-way.X, -way.Z), nil, if o.hurry then paceOf(o) else nil)
	return true
end

-- Through the gate and still far from everybody: it runs there, so that a fight begins with a fight and not with a walk. It
-- is itself again as soon as somebody is near or has struck it. It looks and thinks meanwhile, only its legs do not listen.
local function hurrying(self: Director, o: Opponent): boolean
	local whole, fighter = o.hurry, o.fighter
	if not whole then
		return false
	end
	local target, away = nearest(self, fighter)
	if not target or away < ARRIVED or fighter.character.structure.grid.count < whole or fighter.status.locomotion ~= "Normal" then
		o.hurry = nil
		return false
	end
	local way = (target.character.now.frame.Position - fighter.character.now.frame.Position) * Vector3.new(1, 0, 1)
	local brain = o.brain :: Brain.Brain
	local guide = brain.io.guide
	o.next = nil
	brain.move = if guide then guide(way.Unit, target.character.now.frame.Position) else way.Unit
	Ground.heed(brain, self.clock) -- whoever runs looks where they run
	;(o.legs :: Legs.Legs):steer(brain.move, math.atan2(-way.X, -way.Z), before(o, away - ROOM), paceOf(o))
	return true
end

-- In the gate and just out of it: goes on into the open, whoever is about. It looks at them, strikes and guards as it likes.
local function emerging(self: Director, o: Opponent, facing: Vector3): boolean
	local out, fighter = o.out, o.fighter
	if not out then
		return false
	end
	;(o.brain :: Brain.Brain).shown = nil
	local at = fighter.character.now.frame.Position
	local large = (fighter.character.kit.radius or 0) >= LARGE
	local far = if out.from then (at - out.from):Dot(out.way) else 0
	local target, away = nearest(self, fighter)
	local clear = out.from ~= nil and far >= CLEAR
	-- Before a gate there may be only a landing: at its brink straight on ends, unless it is somebody who holds it up.
	local brink = clear and fighter.character.blocked and away >= REACH
	if (out.from and far >= (if large then FAR_OUT else OUT)) or self.clock > out.by or brink then
		o.out = nil
		return false
	end
	local action = fighter.machine.action
	local way = out.way
	local blocked = false
	if away < REACH then
		local since = out.stopped or self.clock
		out.stopped, blocked = since, self.clock - since > STOPPED
		if not large and (clear or blocked) then
			return false
		end
		-- past whoever stands in its way
		local off = (target.character.now.frame.Position - at) * Vector3.new(1, 0, 1)
		way = CFrame.Angles(0, if off:Cross(out.way).Y > 0 then PAST else -PAST, 0) * out.way
	end
	if not clear and not blocked then -- a monster that finds no way past makes itself one
		local brain = o.brain :: Brain.Brain
		brain.breathUntil = math.max(brain.breathUntil, self.clock + 0.1) -- nobody strikes out of a doorway of their own accord
	end
	if action and action.kind ~= "Guard" then
		return false
	end
	local face = if away < GREETED then facing else out.way
	;(o.legs :: Legs.Legs):steer(way, math.atan2(-face.X, -face.Z), nil, if o.hurry then paceOf(o) else nil)
	return true
end

-- In an arena everybody hears where the fight is: whoever has known of nobody for a while learns where the nearest one stands
-- now. It still has to go there and see for itself.
local function rouse(self: Director, o: Opponent)
	local brain = o.brain :: Brain.Brain
	if next(brain.tracks) ~= nil then
		o.alone = self.clock
	elseif self.clock - o.alone > ALONE then
		local other = nearest(self, o.fighter)
		if other then
			brain.tracks[other] = { fighter = other, history = { Perception.look(other, self.clock) }, sensed = self.clock, visible = false, felt = nil }
		end
	end
end

function Director.step(self: Director, dt: number)
	local started = os.clock()
	self.clock += math.min(dt, 0.1)
	local now = self.clock
	if now >= self.sweepAt then
		self.sweepAt = now + 1
		forget(self)
	end
	for i = #self.opponents, 1, -1 do
		local o = self.opponents[i]
		local fighter, brain, legs = o.fighter, o.brain, o.legs
		if not fighter or not brain or not legs then
			if o.again and now >= o.again then
				enter(self, o)
			end
			continue
		end
		if not fighter.status.alive then
			if not o.again then
				o.again = now + (o.spawn.respawn or LINGER)
				release(self, fighter)
				brain.state = "Dead"
			elseif now >= o.again then
				leave(self, o)
				if o.spawn.respawn then
					enter(self, o)
				else
					table.remove(self.opponents, i)
				end
			end
			continue
		end
		if entering(self, o) then
			continue
		end
		if now >= o.nextThink then
			if self.options.rouse then
				rouse(self, o)
			end
			o.nextThink = math.max(o.nextThink + pause(self, fighter, brain), now)
			local began = os.clock()
			o.next = nil
			brain:think(now)
			self.stats.thinks += 1
			self.stats.thinkTime += os.clock() - began
		end
		brain:react(now)
		local move, facing = brain:steer(dt)
		if hurrying(self, o) or emerging(self, o, facing) then
			continue
		end
		local target = brain.target
		local away = if target then (target.character.now.frame.Position - fighter.character.now.frame.Position).Magnitude - ROOM else BLIND
		legs:steer(move, math.atan2(-facing.X, -facing.Z), if self.options.within then before(o, away) else nil)
	end
	local took = os.clock() - started
	self.stats.steps += 1
	self.stats.stepTime += took
	self.stats.worstStep = math.max(self.stats.worstStep, took)
end

return Director
