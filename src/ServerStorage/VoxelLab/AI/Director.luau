--!strict
-- The opponents of one arena: puts them in, thinks for them, steps them, takes turns for them and takes their bodies
-- away again. Server only. Call step(dt) once per frame, before Arena:step(dt).
-- Thinking is spread out: each opponent decides THINK times a second in its own phase, steering runs every step.

local Obstacles = require(script.Parent.Parent.Obstacles)
local Legs = require(script.Parent.Parent.Legs)
local Adaptation = require(script.Parent.Adaptation)
local Archetypes = require(script.Parent.Archetypes)
local Brain = require(script.Parent.Brain)

export type Options = {
	seed: number?,
	attackers: number?, -- how many may go for the same target at once
	visible: ((from: Vector3, to: Vector3) -> boolean)?,
	isTarget: ((fighter: any) -> boolean)?, -- default: anyone this director does not run
	onRequest: ((fighter: any, intent: any, ok: boolean, why: string?) -> ())?,
}
export type Spawn = {
	kind: string, -- an archetype
	personality: string?, -- of Personalities; nil: the archetype's own
	adapts: Adaptation.Options?, -- learns what its targets do; nil: as the archetype says
	frame: CFrame,
	respawn: number?, -- seconds after its death the next one comes; nil: never
	kit: any?, loadout: { string }?, -- override the archetype's
}
export type Opponent = {
	spawn: Spawn, fighter: any?, brain: Brain.Brain?, legs: Legs.Legs?,
	nextThink: number, again: number?, -- respawn due, or removal of the body
}
export type Stats = { thinks: number, thinkTime: number, steps: number, stepTime: number, worstStep: number }

local Director = {}
Director.__index = Director

local THINK = 1 / 20
local GAP = 0.8 -- seconds between one opponent leaving a fighter alone and the next going for them
local LINGER = 8 -- a dead body stays this long when nothing respawns

type Fields = {
	arena: any, options: Options, seed: number, clock: number, opponents: { Opponent }, spawned: number,
	turns: { [any]: { [any]: boolean } }, -- target -> who is going for it
	freed: { [any]: number }, -- target -> when somebody last gave up its turn
	sweepAt: number,
	stats: Stats,
}
export type Director = typeof(setmetatable({} :: Fields, Director))

function Director.new(arena: any, options: Options?): Director
	local o: Options = options or {}
	return setmetatable({
		arena = arena, options = o, seed = o.seed or 1, clock = 0, opponents = {}, spawned = 0, turns = {}, freed = {}, sweepAt = 0,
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

local function release(self: Director, fighter: any)
	for target, holders in self.turns do
		if holders[fighter] then
			holders[fighter] = nil :: any
			self.freed[target] = self.clock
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

-- A fighter with several on them is only struck by somebody in front of them.
local function behind(fighter: any, target: any): boolean
	local frame = target.character.now.frame
	local to = (fighter.character.now.frame.Position - frame.Position) * Vector3.new(1, 0, 1)
	return to.Magnitude > 1e-3 and frame.LookVector:Dot(to.Unit) < 0
end

local function claim(self: Director, fighter: any, target: any): boolean
	local holders = self.turns[target] or {}
	self.turns[target] = holders
	if crowded(self, fighter, target) then
		if behind(fighter, target) then
			return false
		elseif not holders[fighter] and self.clock - (self.freed[target] or -GAP) < GAP then
			return false
		end
	end
	if holders[fighter] then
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
	holders[fighter] = true
	return true
end

local function legsFor(self: Director, fighter: any): Legs.Legs
	local arena = self.arena
	return Legs.new(fighter.character, {
		exclude = arena.walls, group = arena.group,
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

local function enter(self: Director, o: Opponent)
	local archetype = assert(Archetypes[o.spawn.kind], `there is no archetype {o.spawn.kind}`)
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
		claim = function(target: any): boolean
			return claim(self, fighter, target)
		end,
		release = function()
			release(self, fighter)
		end,
		crowded = function(target: any): boolean
			return crowded(self, fighter, target)
		end,
		targets = function(): { any }
			local list = {}
			for _, f in arena.fighters do
				local wanted = if self.options.isTarget then (self.options.isTarget :: (any) -> boolean)(f) else not self:owns(f)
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
	}, o.spawn.personality, o.spawn.adapts or archetype.adapts)
end

local function leave(self: Director, o: Opponent)
	local fighter = o.fighter
	if not fighter then
		return
	end
	release(self, fighter)
	self.turns[fighter] = nil
	self.arena:remove(fighter)
	o.fighter, o.brain, o.legs = nil, nil, nil
end

-- A lasting place for one opponent; it is there at once and, with `respawn`, comes back after dying.
function Director.add(self: Director, spawn: Spawn): Opponent
	local o: Opponent = { spawn = spawn, fighter = nil, brain = nil, legs = nil, nextThink = 0, again = nil }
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
	for target, holders in self.turns do
		for holder in holders do
			if not living[holder] then
				holders[holder] = nil
			end
		end
		if not living[target] then
			self.turns[target] = nil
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
		if now >= o.nextThink then
			o.nextThink = math.max(o.nextThink + THINK, now)
			local before = os.clock()
			brain:think(now)
			self.stats.thinks += 1
			self.stats.thinkTime += os.clock() - before
		end
		brain:react(now)
		local move, facing = brain:steer(dt)
		legs:steer(move, math.atan2(-facing.X, -facing.Z))
	end
	local took = os.clock() - started
	self.stats.steps += 1
	self.stats.stepTime += took
	self.stats.worstStep = math.max(self.stats.worstStep, took)
end

return Director
