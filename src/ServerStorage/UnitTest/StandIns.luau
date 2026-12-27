--!strict
-- People to fight against when nobody is there: they walk with the legs of a player (12 studs/s, slowed by what they
-- do, hopping on one leg), act through Arena:request like a player, and see the other a human reaction time late.
-- A style is what somebody does, a skill how well. For tests and balance only.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local Weapons = require(Core.Weapons)
local Locomotion = require(Core.Locomotion)
local Lab = game:GetService("ServerStorage").VoxelLab
local Legs = require(Lab.Legs)
local Perception = require(Lab.AI.Perception)

export type Skill = {
	reaction: { number }, -- seconds between something showing and the hands answering
	slip: number, -- chance to miss a cue altogether
	rest: { number }, -- between two own attacks
	aim: number, -- radians the height of a blow scatters by
	depth: number, -- studs the distance is misjudged by, at most
	timing: number, -- seconds a roll comes too early or too late, at most
	reads: number, -- chance to use an opening at once, and to see which side a raised guard leaves open and strike there
}
export type StandIn = {
	fighter: any, enemy: any, legs: any, rng: Random, style: string, skill: Skill, clock: number,
	history: { Perception.Seen }, reaction: number,
	nextAttack: number, side: number, sideAt: number, depth: number,
	judged: number, answer: string?, answerUntil: number, -- the swing last weighed, and what is being done about it
	used: number, -- the last action of the other that was weighed as an opening
	riposte: number, combo: number, height: number, turn: number,
	rolls: number, -- how often it rolled
	aim: number, stuck: number, -- how high it strikes; the last blow of its own that iron has stopped
	rollAt: number?, rollWay: Vector3, -- a roll that is due, and where to in the world
}

local StandIns = {}

local FLAT = Vector3.new(1, 0, 1)
local GIANT = 2.3 -- studs of radius of the great opponents
local EVADED, ARRIVES = 0.17, 0.05 -- seconds: the middle of what nothing can hit in a roll; from a blow being live to its touch

StandIns.skills = {
	Novice = { reaction = { 0.36, 0.5 }, slip = 0.4, rest = { 0.5, 1.1 }, aim = 0.22, depth = 1, timing = 0.2, reads = 0.1 },
	Average = { reaction = { 0.27, 0.36 }, slip = 0.2, rest = { 0.25, 0.7 }, aim = 0.14, depth = 0.6, timing = 0.13, reads = 0.4 },
	Good = { reaction = { 0.2, 0.27 }, slip = 0.08, rest = { 0.1, 0.4 }, aim = 0.08, depth = 0.3, timing = 0.07, reads = 0.75 },
} :: { [string]: Skill }

-- How a style answers a swing it has seen: shares of guarding, rolling (or running out of it) and trading blows.
local ANSWERS: { [string]: { guard: number, roll: number } } = {
	Masher = { guard = 0, roll = 0 },
	Blocker = { guard = 1, roll = 0 },
	Roller = { guard = 0, roll = 1 },
	Spacer = { guard = 0.15, roll = 0.85 },
	Allround = { guard = 0.6, roll = 0.4 },
	Repeater = { guard = 1, roll = 0 },
	Spammer = { guard = 0, roll = 0 }, -- the same quick blow without a pause
	Varied = { guard = 0.5, roll = 0.5 },
}

-- Where it strikes, and where next once iron has stopped a blow: the middle, the legs, the head.
local AIMS = { -0.15, -0.6, 0.02 }
local LEG, CORE = -0.55, 0.95 -- the same for the Colossus: a leg first, and once it is on its knees the core in its chest
local APART, BEFORE, CLOSE = 2, 2.3, 2.8 -- studs from its middle to a leg, and to its chest when it kneels; and from there at which somebody stands who strikes at it

local QUICK = 0.4 -- seconds of windup up to which a swing slips by as often as `slip` says; hardly anybody misses a slow one

local QUAKES = 0.15 -- seconds earlier when the ground will shake: it spares whoever has rolled already
local RUSHED = 0.12 -- seconds earlier for a whole body that comes running: it has to be let past

local function draw(rng: Random, range: { number }): number
	return rng:NextNumber(range[1], range[2])
end

-- options.ring: nobody leaves a circle of this radius around the origin (there are no walls in the local tests).
function StandIns.confine(character: any, radius: number)
	local inner = character.drive
	character.drive = function(dt: number): (CFrame, number?)
		local frame, air = inner(dt)
		local at = frame.Position * FLAT
		if at.Magnitude > radius then
			frame += at.Unit * radius - at
		end
		return frame, air
	end
end

function StandIns.new(arena: any, fighter: any, style: string, skill: string, seed: number): StandIn
	local rng = Random.new(seed * 31 + 17)
	local s = assert(StandIns.skills[skill], skill)
	return {
		fighter = fighter, enemy = nil :: any, rng = rng, style = style, skill = s, clock = 0,
		legs = Legs.new(fighter.character, { exclude = arena.walls, group = arena.group, others = function()
			local list = {}
			for _, f in arena.fighters do
				table.insert(list, f.character)
			end
			return list
		end }),
		history = {}, reaction = draw(rng, s.reaction), nextAttack = 0, side = 1, sideAt = 0, depth = 0,
		used = 0, judged = 0, answer = nil, answerUntil = 0, riposte = 0, combo = 0, height = 0, turn = 0, rolls = 0, aim = AIMS[1], stuck = 0, rollAt = nil, rollWay = Vector3.xAxis,
	}
end

local function recovering(seen: Perception.Seen): boolean
	if seen.action == "Stagger" then
		return true
	elseif seen.action ~= "Attack" or not seen.move then
		return false
	end
	local weapon = Weapons.all[seen.actionWeapon :: string]
	return seen.stopped or seen.t > seen.startup + weapon.moves[seen.move].active
end

local function reachOf(weapon: string?, arm: number): number
	local _, far = Weapons.reach(Weapons.get(weapon or "Kick"), arm)
	return far
end

-- Which blow, and how high. A Repeater has one blow; a Varied never the same twice running.
local function blow(self: StandIn, seen: Perception.Seen?): (string, number)
	local rng = self.rng
	local held = self.fighter.character.now.weapon
	if not held then
		return "Kick", 0
	end
	local openers = Weapons.get(held).openers
	if self.style == "Repeater" or self.style == "Spammer" then
		return openers[1], -0.2 + rng:NextNumber(-0.03, 0.03)
	elseif self.style == "Varied" then
		self.turn = (self.turn + rng:NextInteger(1, math.max(#openers - 1, 1)) - 1) % #openers + 1
		self.height = if self.height > -0.2 then rng:NextNumber(-0.55, -0.3) else rng:NextNumber(-0.1, 0.2)
		return openers[self.turn], self.height
	end
	local giant = self.enemy and self.enemy.character.kit.name == "Colossus"
	if giant and held == "Longsword" then
		local stands = self.enemy.status.legs == 2
		return if stands then (if rng:NextNumber() < 0.5 then "Slash" else "Backslash") else "Chop", (if stands then LEG else CORE) + rng:NextNumber(-1, 1) * (0.05 + self.skill.aim)
	end
	local move, pitch = openers[rng:NextInteger(1, #openers)], self.aim + rng:NextNumber(-1, 1) * (0.1 + self.skill.aim)
	if seen and seen.action == "Guard" and not seen.lowered and rng:NextNumber() < self.skill.reads then
		-- round the guard: a blow that this line does not meet
		for _ = 1, 4 do
			if Weapons.guardAgainst(Weapons.get(seen.actionWeapon :: string), move, 1, seen.side) ~= seen.move then
				break
			end
			move = openers[rng:NextInteger(1, #openers)]
		end
	end
	return move, pitch
end

local function strike(self: StandIn, arena: any, seen: Perception.Seen, distance: number): boolean
	local move, pitch = blow(self, seen)
	if seen.action == "Guard" and not seen.lowered and distance < 3 and self.rng:NextNumber() < self.skill.reads * 0.5 then
		move, pitch = "Kick", 0
	end
	if arena:request(self.fighter, { kind = "Attack", move = move, pitch = pitch }) then
		self.nextAttack = if self.style == "Spammer" then self.clock else self.clock + 0.75 + draw(self.rng, self.skill.rest)
		self.combo = if self.style ~= "Spammer" and self.rng:NextNumber() < 0.45 then self.clock + 0.3 else 0
		return true
	end
	return false
end

-- One step. `enemy` is who it fights.
function StandIns.step(self: StandIn, arena: any, enemy: any, dt: number)
	self.clock += dt
	local now, fighter, rng = self.clock, self.fighter, self.rng
	if not fighter.status.alive or not fighter.character.active then
		return
	end
	self.enemy = enemy
	table.insert(self.history, Perception.look(enemy, now))
	while #self.history > 2 and self.history[2].at <= now - self.reaction do
		table.remove(self.history, 1)
	end
	local seen = self.history[1]
	if seen.at > now - self.reaction * 0.9 then
		return
	end
	local here = fighter.character.now.frame.Position
	local ahead = seen.position + seen.velocity * FLAT * self.reaction * 0.8 -- people do lead a moving target
	local colossus = enemy.character.kit.name == "Colossus" and self.style ~= "Still"
	local leg = colossus and enemy.status.legs == 2
	if colossus and not leg then
		ahead += seen.look * BEFORE
	elseif leg then
		-- the leg of a giant that is nearer; it stands beside it and not before the giant
		local right = Vector3.new(-seen.look.Z, 0, seen.look.X)
		ahead += right * (if (here - ahead):Dot(right) >= 0 then APART else -APART)
	end
	local to = (ahead - here) * FLAT
	local distance = to.Magnitude
	local direction = if distance > 1e-3 then to / distance else fighter.character.now.frame.LookVector
	local face = math.atan2(-direction.X, -direction.Z)
	local action = fighter.machine.action
	local held = fighter.character.now.weapon
	local drop: Vector3? = nil -- a weapon on the ground that it goes for: it has none
	if not held and self.style ~= "Still" then
		for place, weapon in fighter.loadout do
			if fighter.character:handFor(weapon) then
				arena:request(fighter, { kind = "Equip", place = place })
				break
			end
		end
		for _, d in if fighter.character.now.weapon then {} else arena.world.drops do
			local handle = d.model.PrimaryPart
			local off = if handle then (handle.CFrame.Position - here).Magnitude else math.huge
			if off < 16 and fighter.character:handFor(d.weapon) and (not drop or off < (drop - here).Magnitude) then
				drop = handle.CFrame.Position
			end
		end
		if drop and not action and (drop - here).Magnitude < Config.PickupReach - 1 then
			arena:request(fighter, { kind = "Pickup" })
		end
	end
	if action and action.kind == "Attack" and action.stopAt and self.stuck ~= action.id then
		self.stuck = action.id
		if seen.action ~= "Guard" and rng:NextNumber() < self.skill.reads then
			self.aim = AIMS[(table.find(AIMS, self.aim) :: number) % #AIMS + 1] -- there is iron: somewhere else, then
		end
	end
	if self.style == "Still" then
		self.legs:steer(Vector3.zero, face)
		return
	end
	if now >= self.sideAt then
		self.sideAt = now + rng:NextNumber(0.8, 2.2)
		self.side = if rng:NextNumber() < 0.5 then -1 else 1
		self.depth = rng:NextNumber(-1, 1) * self.skill.depth
	end
	local across = Vector3.new(-direction.Z, 0, direction.X) * self.side
	if self.style == "Wanderer" then -- walks in, out and around, never strikes
		local wish = direction * math.clamp(distance - 5.5 - 2.5 * math.sin(now * 1.3), -1, 1) * 0.6 + across * 0.35
		self.legs:steer(wish, face)
		return
	end

	-- where the outer third of the blade arrives, a step included; at a giant's leg it goes in with half of it
	local mine = if colossus then CLOSE + self.depth * 0.5 else reachOf(held, 1.9) + 0.1 + self.depth
	if not held then
		mine += math.max((enemy.character.kit.radius or 1) - 1, 0) -- a foot need not reach the middle of somebody that wide
	end
	local theirs = reachOf(seen.weapon, 2.5)
	local struck = if seen.action == "Attack" and seen.move then Weapons.get(seen.actionWeapon :: string).moves[seen.move] else nil
	local rush = struck and struck.rush -- comes from far off, and all the way
	local coming = seen.action == "Attack" and not seen.stopped and not recovering(seen) and distance < (if rush then rush.distance + 3 else theirs + 1.8)
		and (seen.look:Dot(-direction) > 0.2 or (struck ~= nil and struck.quake ~= nil)) -- the ground shakes behind it as well
	local open = recovering(seen)
	if open and self.used ~= seen.actionId then
		self.used = seen.actionId
		if rng:NextNumber() < self.skill.reads then
			self.nextAttack = math.min(self.nextAttack, now) -- the other cannot answer now: no resting
		end
	end

	-- one decision for every swing seen coming
	if coming and seen.actionId ~= self.judged then
		self.judged = seen.actionId
		self.reaction = draw(rng, self.skill.reaction)
		local answers = ANSWERS[self.style]
		if rng:NextNumber() >= self.skill.slip * math.clamp(QUICK / seen.startup, 0.35, 1) then
			local roll = rng:NextNumber() * (answers.guard + answers.roll)
			local move = Weapons.get(seen.actionWeapon :: string).moves[seen.move :: string]
			if move.profile.unblockable and self.style ~= "Blocker" and answers.roll > 0 and rng:NextNumber() < (if move.quake then 0.95 else 0.7 + self.skill.reads * 0.3) then
				roll = answers.guard + answers.roll -- most people know what no guard holds
			end
			self.answer = if answers.guard + answers.roll == 0 then nil elseif roll < answers.guard then "Guard" else "Roll"
			self.answerUntil = now + 0.75
			if self.answer == "Roll" then
				-- aside, away, or past the other; and not at once if the blow is slow
				local way = rng:NextNumber()
				self.rollWay = if move.quake then (-direction + across * way).Unit
					elseif way < 0.4 or rush then across elseif way < 0.75 then -direction else (direction + across * 0.6).Unit
				local remaining = seen.startup - seen.t - (now - seen.at)
				if rush and struck then
					remaining += math.max(distance - 3.5, 0) / rush.distance * struck.active - RUSHED
				end
				if move.quake then
					remaining -= QUAKES
				end
				self.rollAt = now + math.max(remaining + ARRIVES - EVADED + rng:NextNumber(-1, 1) * self.skill.timing, 0)
				self.answerUntil = math.max(self.answerUntil, self.rollAt :: number + 0.3)
			end
		end
	elseif not coming and not self.rollAt and now > self.answerUntil - 0.55 then
		if self.answer then
			self.riposte = now + 0.9
		end
		self.answer = nil
	end
	if self.answer == "Roll" and struck and seen.actionId == self.judged and seen.t + now - seen.at < seen.startup + struck.active then
		self.answerUntil = math.max(self.answerUntil, now + 0.6) -- nobody walks back into it before it is over
	end
	if self.rollAt and now >= self.rollAt then
		local yaw = Locomotion.bearing(Locomotion.yawOf(fighter.character.now.frame.LookVector, 0), self.rollWay)
		if not action and arena:request(fighter, { kind = "Roll", yaw = yaw }) then
			self.rolls += 1
			self.rollAt = nil
		elseif now > self.rollAt + 0.25 then
			self.rollAt = nil -- its hands were full, or it has no breath left
		end
	end
	local guarding = action ~= nil and action.kind == "Guard" and not action.releasedAt
	if self.answer == "Guard" and held then
		if not action then
			arena:request(fighter, { kind = "GuardUp" })
		end
		self.legs:steer(Vector3.zero, face)
		return
	elseif guarding then
		arena:request(fighter, { kind = "GuardDown" })
		self.nextAttack = math.min(self.nextAttack, now + 0.12)
	end
	if self.answer == "Roll" then
		self.legs:steer((-direction + across * 0.5).Unit, face)
		return
	end

	if drop and (drop - here).Magnitude > 2 then
		self.legs:steer(((drop - here) * FLAT).Unit, face)
		return
	end

	-- where to be
	local eager = self.style == "Masher" or self.style == "Spammer" or self.style == "Repeater" or self.style == "Varied" or now >= self.nextAttack
	local chance = open or now < self.riposte
	local wait = if self.style == "Spacer" then theirs + 1.6 else theirs + 0.4
	local going = chance or (eager and self.style ~= "Spacer" and self.style ~= "Roller" and self.style ~= "Blocker")
		or now >= self.nextAttack + (if self.style == "Spacer" then 1.6 else 1.1) -- somebody has to begin
	local off = distance - math.max(if going then mine - 0.6 else wait, 2.6)
	local wish = direction * math.clamp(off / 0.8, -0.9, 1)
	if math.abs(off) < 1.5 and self.style ~= "Masher" and self.style ~= "Spammer" and self.style ~= "Repeater" then
		wish += across * 0.35
	end
	if not going and (enemy.character.kit.radius or 0) >= GIANT and (leg or not colossus) then
		wish += across * 0.8 -- nobody stays before something that size
	end
	self.legs:steer(wish, face)

	-- and when to strike
	local facing = fighter.character.now.frame.LookVector:Dot(direction) > 0.85
	if not action and facing and distance <= mine + 0.3 and now >= self.nextAttack and (going or distance < wait - 1) then
		strike(self, arena, seen, distance)
	elseif self.combo > 0 and now >= self.combo and action and action.kind == "Attack" and distance <= mine + 0.5 then
		self.combo = 0
		if held then
			local move = Weapons.get(held).moves[action.move :: string]
			if move and #move.next > 0 then
				local _, pitch = blow(self, seen)
				arena:request(fighter, { kind = "Attack", move = move.next[rng:NextInteger(1, #move.next)], pitch = pitch })
			end
		end
	end
end

return StandIns
