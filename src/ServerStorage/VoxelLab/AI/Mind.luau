--!strict
-- What one opponent has on its mind: the state every other AI module reads and writes, and nothing that decides. The
-- modules share it so that each can stay a list of plain functions: Senses, Targeting, Body, Approach, Defence, Offence,
-- Mastery, Footwork, Watch; Brain puts them in order.

local Adaptation = require(script.Parent.Adaptation)
local Archetypes = require(script.Parent.Archetypes)
local Perception = require(script.Parent.Perception)
local Personalities = require(script.Parent.Personalities)

export type State = "Idle" | "Alert" | "Approach" | "Circle" | "Attack" | "Guard" | "Punish" | "Retreat" | "Disarmed" | "Recover" | "Dead"
-- How dangerous a place is, as Hazards says it: level 0..1; way and out: which way leads out and how many studs; due: seconds
-- until it strikes, nil for a trap that rests.
export type Danger = { level: number, way: Vector3, out: number, due: number?, trap: any }
export type Io = {
	request: (intent: any) -> (boolean, string?),
	visible: (from: Vector3, to: Vector3) -> boolean,
	ready: (weapon: string, move: string) -> boolean, -- is its own move off cooldown
	claim: (target: any) -> boolean, -- may it go for this one now, or do others have the turn
	release: (pausing: boolean?) -> (), -- pausing: only if it stays unready for a while
	quiet: (target: any) -> number, -- seconds for which none of the others has struck at it
	crowded: (target: any) -> boolean, -- others are on the same target: nobody strikes from behind it then
	spread: (target: any) -> (number, number), -- the side to go to, away from the others on it, and how much (0..1)
	targets: () -> { any },
	allies: () -> { any },
	drops: () -> { any },
	climb: ((move: string) -> Vector3?)?, -- the way to a wall beside it that this move can go up; costs rays
	danger: ((position: Vector3, radius: number, seconds: number) -> Danger?)?, -- nil: the ground is only ground
	guide: ((wish: Vector3, to: Vector3) -> Vector3)?, -- turns a wish to go somewhere into the way that leads there; nil: straight on
}
export type Swing = { id: number, target: any, flinch: number, plan: { string }, step: number, asked: number, pitch: number, yaw: number, stopped: boolean, feintAt: number?, met: Adaptation.Answer,
	fells: boolean, -- throws whoever it hits off their feet
	gap: number?, -- where it wants the other to be when the blade comes round; it steps in or back during the windup
}
export type Mind = {
	fighter: any, archetype: Archetypes.Archetype, rng: Random, io: Io,
	personality: string, temper: Personalities.Temper, hurt: number, -- how it chooses now, and the wounds that was drawn up for
	memory: Adaptation.Memory?, -- nil: it does not learn
	state: State,
	-- senses
	tracks: { [any]: Perception.Track }, target: any?,
	reaction: number, reactionAt: number,
	noticed: { { by: any, seen: Perception.Seen, due: number } }, -- swings seen starting, understood when due
	judged: { [any]: string }, opened: { [any]: string }, -- fighter -> the last swing and opening weighed
	limbs: { [any]: number }, met: { [any]: number }, -- fighter -> the arms and legs it was last seen with; when it will have been sized up
	flinchAt: number, attacker: any?, attackerUntil: number,
	-- body
	heading: Vector3, face: Vector3?, move: Vector3, -- where it looks, wants to look, and walks (0..1 of full speed)
	drawAt: number, pickupAt: number,
	-- attack
	swing: Swing?, nextAttack: number, heldBack: number?, stillUntil: number, punishUntil: number, respiteUntil: number, breathUntil: number,
	idleSince: number, -- its last blow, or when it first took the measure of somebody
	sloppy: number, -- studs by which it takes the other to be nearer than they are, for the next attack
	spares: boolean, -- does not go for the end with the next attack, though it could
	wild: boolean, -- the next attack goes beside them: a blunder of somebody whose weapon has such a blow (Strikes)
	intent: Archetypes.Strike?, intentUntil: number, meetAt: number, shoveAt: number, grabAt: number, rushAt: number, gathers: number?, proven: boolean,
	behind: number, -- seconds for which its target has been beside or behind it, see Footwork
	shown: number?, -- when it first stood where others see it and nothing holds it
	wall: Vector3?, wallBy: number, climbAt: number, perched: boolean, dropAt: number, -- the way to a wall it wants to leap from, and until when; when it next asks for one there, whether it stands there, when it next thinks of it
	 throwTo: Vector3?, daring: boolean, -- has made up its mind to go in
	balks: number, -- how often it has not dared to, since its last blow
	charging: boolean, -- goes in at a run, not at a walk
	careful: boolean, -- does not begin a slow blow where a quick one would be there first
	pressed: number, pressedAt: number, lastBlow: string?, -- how many blows have come lately (fading), and the last of them
	-- defence
	gaps: number, gapsAt: number, -- blows of late that its shield did not hold, and when the last one came
	guardAt: number?, guardLine: string?, guardPitch: number, guardSince: number, threatAt: number, wardUntil: number, wardAt: number,
	anew: boolean, -- the guard that is due has to be a new one
	setFor: number, -- the last blow after which it has thought of doing so
	setAt: number, setUntil: number, -- from when it may wait for a slow blow with its shield high again, and until when it does
	changeAt: number, nodded: { [any]: boolean }, -- when it thinks about another weapon; who has been shown that they are read
	braceAt: number, rollAt: number?, rollFrom: any?, rollAside: boolean, -- when the next approach is judged; a roll that is due, and out of whose blow
	bounced: number, bouncedOff: string?, bouncedAt: number, -- how often the same blow has bounced off its guard in a row
	held: string?, counterUntil: number, -- the last swing it felt on its own guard, and how long it may strike back out of it
	-- ground
	warned: { [any]: number }, plansAt: number, cornered: boolean, shoves: boolean, -- trap -> when it has understood that it is about to strike; when it next thinks of using one; the other has one at their back; and it goes in to shove them there
	-- on which side it went round a trap last, until when it stays on that, when and where it last looked whether it gets anywhere,
	-- how many sides led nowhere, since when and when last a trap was in its way, and until when it walks over what rests because there is no other way
	round: number, roundAt: number, roundSince: number, roundFrom: Vector3, tried: number, metSince: number, metAt: number, crossesUntil: number,
	snout: number?, -- the foremost cell of its head, as long as it has that
	side: number, sideAt: number, retreatUntil: number, probeAt: number, probeUntil: number,
	-- nobody about
	post: Vector3, idle: boolean, waitUntil: number, looks: number, spot: Vector3?, lastAt: Vector3?,
	goal: Vector3?, -- the place its walking is about, as far as it knows: the other, a lost weapon, a spot to stroll to
}
-- One target as it appears at one decision.
export type View = {
	target: any, seen: Perception.Seen,
	here: Vector3, direction: Vector3, distance: number, -- to where it probably is by now
	mark: Vector3, -- direction to where it will be when a blow arrives
	weapon: string?, reach: number, kickReach: number,
	pace: number, -- studs/s it can walk at
	hopping: boolean, whole: number, -- own legs; the limbs the target shows
	hip: number, shoulder: number,
}

local Mind = {}

Mind.FLAT = Vector3.new(1, 0, 1)

function Mind.new(fighter: any, archetype: Archetypes.Archetype, rng: Random, io: Io, personality: string?, learns: Adaptation.Options?): Mind
	local flinch = fighter.character.now.flinch
	local character = personality or archetype.personality
	local temper = Personalities.temper(archetype.temper, character, 0)
	return {
		fighter = fighter, archetype = archetype, rng = rng, io = io,
		personality = character, temper = temper, hurt = 0,
		memory = if learns then Adaptation.new(learns) else nil,
		state = "Idle", tracks = {}, target = nil,
		reaction = Mind.draw(rng, archetype.reaction), reactionAt = 0,
		noticed = {}, judged = {}, opened = {}, limbs = {}, met = {},
		flinchAt = if flinch then flinch.at else -1, attacker = nil, attackerUntil = 0,
		heading = fighter.character.now.frame.LookVector, face = nil, move = Vector3.zero, drawAt = 0, pickupAt = 0,
		swing = nil, nextAttack = 0, heldBack = nil, stillUntil = 0, punishUntil = 0, respiteUntil = 0, breathUntil = 0, idleSince = math.huge,
		sloppy = 0, wild = false, spares = false, intent = nil, intentUntil = 0, meetAt = 0, shoveAt = 0, grabAt = 0, rushAt = math.huge, gathers = nil, proven = false, behind = 0, shown = nil, wall = nil, wallBy = 0, climbAt = 0, perched = false, dropAt = math.huge, throwTo = nil, daring = false, balks = 0,
		charging = temper.charge >= 1, careful = rng:NextNumber() < (archetype.care or 0), pressed = 0, pressedAt = 0, lastBlow = nil,
		gaps = 0, gapsAt = 0,
		guardAt = nil, guardLine = nil, guardPitch = 0, guardSince = 0, threatAt = 0, wardUntil = 0, wardAt = 0, setAt = 0, setUntil = 0, setFor = 0, anew = false,
		changeAt = 0, nodded = {},
		braceAt = 0, rollAt = nil, rollFrom = nil, rollAside = false, held = nil, counterUntil = 0, bounced = 0, bouncedOff = nil, bouncedAt = 0,
		warned = {}, plansAt = 0, cornered = false, shoves = false,
		side = if rng:NextNumber() < 0.5 then -1 else 1, sideAt = 0, round = 1, roundAt = 0, roundSince = 0, roundFrom = Vector3.zero, tried = 0, metSince = 0, metAt = -math.huge, crossesUntil = 0, retreatUntil = 0, probeAt = 0, probeUntil = 0,
		post = fighter.character.now.frame.Position, idle = false, waitUntil = 0, looks = 0, spot = nil, lastAt = nil, goal = nil,
	}
end

function Mind.draw(rng: Random, range: Personalities.Range): number
	return rng:NextNumber(range[1], range[2])
end

local PRESSED = 1.4 -- seconds in which half of it is forgotten that a blow has come

-- How many blows have come its way lately, as far as it still minds.
function Mind.pressure(self: Mind, now: number): number
	return self.pressed * 0.5 ^ ((now - self.pressedAt) / PRESSED)
end

-- Has it taken the measure of this one? Before that it does not attack.
function Mind.sized(self: Mind, target: any, now: number): boolean
	local shows = self.archetype.shows
	if shows and now < (self.shown or now) + shows then
		return false -- everybody gets a look at it first
	end
	return now >= (self.met[target] or math.huge)
end

local LONGEST = 3.6 -- seconds for which it does nothing of its own accord, for an average hand (Skill)

-- Whoever is struck at by nobody else is not left waiting for ever, whatever keeps this one back: its nature shows in how it
-- comes. A great opponent takes its time. more: seconds on top of that.
function Mind.overdue(self: Mind, target: any, now: number, more: number): boolean
	return now >= self.idleSince + (self.archetype.longest or LONGEST) + more and not self.archetype.shows
		and (not self.io.crowded(target) or self.io.quiet(target) >= LONGEST + more)
end

-- Does it hold its shield high, waiting for a slow blow (Defence)?
function Mind.set(self: Mind, now: number): boolean
	local action = self.fighter.machine.action
	return now < self.setUntil and action ~= nil and action.kind == "Guard"
end

function Mind.turned(v: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, math.rad(degrees), 0) * v
end

-- Lets go of everything held about fighters who are dead or gone, so that their bodies can be collected.
function Mind.forget(self: Mind, living: { [any]: boolean })
	for _, map in { self.tracks, self.met, self.judged, self.opened, self.limbs, self.nodded } :: { { [any]: any } } do
		for fighter in map do
			if not living[fighter] then
				map[fighter] = nil
			end
		end
	end
	if self.memory then
		Adaptation.forget(self.memory, living)
	end
	if self.attacker and not living[self.attacker] then
		self.attacker = nil
	end
	if self.rollFrom and not living[self.rollFrom] then
		self.rollAt, self.rollFrom = nil, nil
	end
	if self.target and not living[self.target] then
		self.target = nil
	end
end

return Mind
