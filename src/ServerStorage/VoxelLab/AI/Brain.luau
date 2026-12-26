--!strict
-- One opponent's mind: an explicit state, decided a few times a second from what Perception lets it know, and a
-- steering wish that is followed every step. It acts only through `io.request` (Arena:request) and its legs, so it is
-- bound by the same rules as a player. Its own body it knows at once; others only as they looked a reaction ago.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local Weapons = require(Core.Weapons)
local Archetypes = require(script.Parent.Archetypes)
local Perception = require(script.Parent.Perception)
local Personalities = require(script.Parent.Personalities)
local Tactics = require(script.Parent.Tactics)

export type State = "Idle" | "Alert" | "Approach" | "Circle" | "Attack" | "Guard" | "Punish" | "Retreat" | "Disarmed" | "Recover" | "Dead"
export type Io = {
	request: (intent: any) -> (boolean, string?),
	visible: (from: Vector3, to: Vector3) -> boolean,
	ready: (weapon: string, move: string) -> boolean, -- is its own move off cooldown
	claim: (target: any) -> boolean, -- may it go for this one now, or do others have the turn
	release: () -> (),
	crowded: (target: any) -> boolean, -- others are on the same target: nobody strikes from behind it then
	targets: () -> { any },
	allies: () -> { any },
	drops: () -> { any },
}
type Swing = { id: number, target: any, flinch: number, plan: { string }, step: number, asked: number, pitch: number, yaw: number, stopped: boolean, feintAt: number? }

local Brain = {}
Brain.__index = Brain

local FLAT = Vector3.new(1, 0, 1)
local AIMED = 0.45 -- rad off the target within which a blow is started
local GUARD_HOLD = 0.3 -- keeps a guard up this long after the last threat
local GUARD_MOST = 1.8
local CHARGING = 6.3 -- studs/s towards it: faster than somebody who is only walking up
local DROP_SEARCH = 35
-- with nobody about
local FIRST_WAIT = { 3.2, 4.2 }
local WAIT = { 1.5, 2.8 }
local SWEEP = { 1.9, 2.5 } -- rad turned at a time, always the same way round, so that nothing stays behind it
local CALM_TURN = 1.6 -- rad/s
local ROAM = 6 -- studs from its post
local STROLL = 0.3

type Fields = {
	fighter: any, archetype: Archetypes.Archetype, rng: Random, io: Io,
	personality: string, temper: Personalities.Temper, hurt: number, -- how it chooses now, and the wounds that was drawn up for
	state: State, tracks: { [any]: Perception.Track }, target: any?,
	reaction: number, reactionAt: number,
	heading: Vector3, face: Vector3?, move: Vector3,
	swing: Swing?, nextAttack: number, heldBack: number?, stillUntil: number, retreatUntil: number, punishUntil: number,
	respiteUntil: number, limbs: { [any]: number }, -- fighter -> the arms and legs it was last seen with
	side: number, sideAt: number,
	met: { [any]: boolean }, sloppy: number, -- extra studs the next attack is started from
	judged: { [any]: string }, opened: { [any]: string }, -- fighter -> the last swing and opening weighed
	 guardAt: number?, guardLine: string?, guardPitch: number, guardSince: number, threatAt: number, wardUntil: number, wardAt: number, meetAt: number, probeAt: number, probeUntil: number, drawAt: number, breathUntil: number,
	intent: Archetypes.Strike?, intentUntil: number,
	post: Vector3, idle: boolean, waitUntil: number, looks: number, spot: Vector3?, lastAt: Vector3?,
	noticed: { { seen: Perception.Seen, due: number } },
	flinchAt: number, attacker: any?, attackerUntil: number, pickupAt: number,
}
export type Brain = typeof(setmetatable({} :: Fields, Brain))

local function turned(v: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, math.rad(degrees), 0) * v
end

local function draw(rng: Random, range: Archetypes.Range): number
	return rng:NextNumber(range[1], range[2])
end

function Brain.new(fighter: any, archetype: Archetypes.Archetype, rng: Random, io: Io, personality: string?): Brain
	local flinch = fighter.character.now.flinch
	local character = personality or archetype.personality
	return setmetatable({
		fighter = fighter, archetype = archetype, rng = rng, io = io,
		personality = character, temper = Personalities.temper(archetype.temper, character, 0), hurt = 0,
		state = "Idle" :: State, tracks = {}, target = nil,
		reaction = draw(rng, archetype.reaction), reactionAt = 0,
		heading = fighter.character.now.frame.LookVector, face = nil, move = Vector3.zero,
		swing = nil, nextAttack = 0, heldBack = nil, stillUntil = 0, retreatUntil = 0, punishUntil = 0, respiteUntil = 0, limbs = {},
		side = if rng:NextNumber() < 0.5 then -1 else 1, sideAt = 0,
		intent = nil, intentUntil = 0,
		post = fighter.character.now.frame.Position, idle = false, waitUntil = 0, looks = 0, spot = nil, lastAt = nil,
		noticed = {}, met = {}, sloppy = 0, judged = {}, opened = {}, guardAt = nil, guardLine = nil, guardPitch = 0, guardSince = 0, threatAt = 0, wardUntil = 0, wardAt = 0, meetAt = 0, probeAt = 0, probeUntil = 0, drawAt = 0, breathUntil = 0,
		flinchAt = if flinch then flinch.at else -1, attacker = nil, attackerUntil = 0, pickupAt = 0,
	} :: Fields, Brain)
end

-- Wounds change how it chooses, at once: its own body it knows.
local function takeStock(self: Brain)
	local body, status = self.fighter.character, self.fighter.status
	local hurt = Personalities.hurt(1 - body.structure.grid.count / body.voxels, 4 - status.arms - status.legs)
	if math.abs(hurt - self.hurt) > 0.02 then
		self.hurt, self.temper = hurt, Personalities.temper(self.archetype.temper, self.personality, hurt)
	end
end

-- The held weapon if the body can still use it.
local function weaponOf(self: Brain): string?
	local c = self.fighter.character
	local weapon = c.now.weapon
	return if weapon and c:holding() then weapon else nil
end

local function choose(self: Brain, now: number): (any?, Perception.Seen?)
	local best, bestSeen, bestScore = nil, nil :: Perception.Seen?, -math.huge
	local here = self.fighter.character.now.frame.Position
	for other, track in self.tracks do
		local seen = Perception.known(track, now, self.reaction)
		if seen and seen.alive then
			local score = -(seen.position - here).Magnitude
			if track.visible then
				score += 8
			end
			if other == self.attacker and now < self.attackerUntil then
				score += 6
			end
			if other == self.target then
				score += 2
			end
			if score > bestScore then
				best, bestSeen, bestScore = other, seen, score
			end
		end
	end
	return best, bestSeen
end

-- Being struck is felt at once; who did it is a guess from what was noticed before.
local function feel(self: Brain, now: number)
	local state = self.fighter.character.now
	local flinch = state.flinch
	if not flinch or flinch.at <= self.flinchAt then
		return
	end
	self.flinchAt = flinch.at
	local here, nearest = state.frame.Position, 9
	local by = nil
	for other, track in self.tracks do
		local latest = track.history[#track.history]
		local distance = (latest.position - here).Magnitude
		if distance < nearest then
			by, nearest = other, distance
		end
	end
	if by then
		self.attacker, self.attackerUntil = by, now + 4
	else
		-- turn against the push
		self.face = state.frame:VectorToWorldSpace(Vector3.new(math.sin(flinch.yaw), 0, -math.cos(flinch.yaw)))
		self.idle, self.waitUntil, self.spot = true, now + 2, nil
	end
	if self.rng:NextNumber() < self.temper.flinch then
		self.retreatUntil = now + draw(self.rng, self.temper.shaken)
	end
end

local function lineFor(self: Brain, weapon: string, seen: Perception.Seen): string?
	local own = Weapons.get(weapon)
	local right = Weapons.guardAgainst(own, seen.move :: string, seen.side, if self.fighter.character.now.hand == "LeftArm" then -1 else 1)
	if not own.guard then
		return nil
	end
	if right and self.rng:NextNumber() >= self.archetype.guardError then
		return right
	end
	local lines = { "Left", "Right", "High" }
	return lines[self.rng:NextInteger(1, 3)]
end

-- A swing coming this way is judged once: guard it, step out of it, or take the chance.
local function defend(self: Brain, seen: Perception.Seen, weapon: string?, now: number)
	local here = self.fighter.character.now.frame.Position
	local remaining = Tactics.threat(seen, here, now)
	if not remaining then
		return
	end
	self.threatAt = now + math.max(remaining, 0) -- the guard stays up past the moment the blow is due
	self.nextAttack = math.min(self.nextAttack, now + 0.15) -- it has been attacked: no more sizing up
	local a, temper, roll = self.archetype, self.temper, self.rng:NextNumber()
	local action = self.fighter.machine.action
	local guarding = action ~= nil and action.kind == "Guard"
	if weapon and (guarding or roll < temper.guard) then
		self.guardLine = lineFor(self, weapon, seen)
		self.guardPitch = seen.pitch
		self.guardAt = if self.guardLine then now + draw(self.rng, a.guardDelay) else nil
	elseif roll < temper.guard + temper.backstep then
		self.retreatUntil = now + math.max(remaining, 0) + 0.3
	end
end

local function raiseGuard(self: Brain, now: number)
	local at = self.guardAt
	if not at or now < at then
		return
	end
	self.guardAt = nil
	local action = self.fighter.machine.action
	if action and action.kind ~= "Guard" then
		return
	end
	-- a guard covers only its own height, so the same line at another aim is moved too
	if action and action.move == self.guardLine and math.abs(action.pitch - self.guardPitch) <= 0.02 and not action.releasedAt then
		return
	end
	if self.io.request({ kind = "GuardUp", move = self.guardLine, pitch = self.guardPitch }) and not action then
		self.guardSince = now
	end
end

-- Guards on the way in, before there is anything to react to.
local function ward(self: Brain, seen: Perception.Seen, distance: number, weapon: string?, now: number): boolean
	local own = weapon and Weapons.get(weapon)
	if not own or not own.guard or not seen.weapon or now < self.wardAt then
		return false
	end
	local theirs = Weapons.get(seen.weapon)
	local _, far = Weapons.reach(theirs, 2.5)
	if distance > far + 1.5 then
		return false
	end
	self.wardAt = now + self.rng:NextNumber(1.5, 3.5)
	if self.rng:NextNumber() >= self.temper.ward then
		return false
	end
	self.wardUntil = now + self.rng:NextNumber(0.6, 1.4)
	if self.io.request({ kind = "GuardUp", move = (own.guard :: Weapons.Guard).default, pitch = -0.1 }) then -- where most blows are aimed
		self.guardSince = now
		return true
	end
	return false
end

local function endSwing(self: Brain, now: number)
	local swing = self.swing
	if not swing then
		return
	end
	self.swing = nil
	self.io.release()
	local flinch = swing.target.character.now.flinch
	local landed = flinch ~= nil and flinch.at > swing.flinch
	self.nextAttack = now + draw(self.rng, self.temper.cooldown)
	self.breathUntil = now + self.temper.cooldown[1] * 0.5 -- no opening cuts this short
	if swing.stopped and self.rng:NextNumber() < self.temper.flinch then
		self.retreatUntil = now + self.rng:NextNumber(0.3, 0.7) -- a weapon knocked back: give ground
	end
	self.stillUntil = now + draw(self.rng, if landed then self.archetype.recover else self.archetype.whiff)
end

local function begin(self: Brain, target: any, plan: { string }, pitch: number, now: number, yaw: number?): boolean
	local weapon = if plan[1] == "Kick" then "Kick" else self.fighter.character.now.weapon :: string
	if not self.io.ready(weapon, plan[1]) then
		return false
	end
	local ok = self.io.request({ kind = "Attack", move = plan[1], pitch = pitch })
	local action = self.fighter.machine.action
	if not ok or not action or action.kind ~= "Attack" then
		return false
	end
	local flinch = target.character.now.flinch
	self.swing = { id = action.id, target = target, flinch = if flinch then flinch.at else -1, plan = plan, step = 1, asked = 0, pitch = pitch, yaw = yaw or 0, stopped = false,
		feintAt = if plan[1] ~= "Kick" and self.rng:NextNumber() < self.temper.feint then now + 0.05 else nil,
	}
	self.heldBack, self.intent = nil, nil
	self.sloppy = if self.rng:NextNumber() < self.temper.mistake then self.rng:NextNumber(0.6, 1.6) else 0
	return true
end

-- Breaks a started blow off while it still can, and comes again.
local function feint(self: Brain, now: number): boolean
	local swing = self.swing
	if not swing or not swing.feintAt or now < swing.feintAt then
		return false
	end
	swing.feintAt = nil
	if not self.io.request({ kind = "Feint" }) then
		return false
	end
	self.swing = nil
	self.nextAttack = now + self.rng:NextNumber(0.2, 0.45)
	self.punishUntil = self.nextAttack + 0.6
	return true
end

-- Strikes are written for the right hand: the left swings them the other way round.
local function handed(self: Brain, yaw: number): number
	return if self.fighter.character.now.hand == "LeftArm" then -yaw else yaw
end

-- Asks for the next move of the combo shortly before the running one can chain.
local function followUp(self: Brain, distance: number, reach: number, finishing: boolean, now: number)
	local swing = self.swing
	local action = self.fighter.machine.action
	if not swing or not action or action.kind ~= "Attack" then
		return
	end
	swing.stopped = swing.stopped or action.stopAt ~= nil
	if action.id ~= swing.id then -- the combo went on
		swing.id = action.id
		swing.step += 1
	end
	local move = swing.plan[swing.step + 1]
	if not move or swing.asked > swing.step or action.stopAt or now < self.respiteUntil or distance > reach + 0.8 then
		return
	end
	local running = Weapons.get(action.weapon).moves[action.move :: string]
	if now - self.fighter.machine.since >= action.startup + running.active + math.max(running.chainAt - 0.18, 0.02) then -- late enough to have seen what the last one did
		swing.asked = swing.step + 1
		local pitch = swing.pitch
		local strikes = self.archetype.strikes[action.weapon]
		if strikes then
			local follow = Tactics.strike(strikes, self.rng, finishing, function(s)
				return not s.shin and s.move == move and distance >= s.near - 0.3 and distance <= s.far + 0.3
			end)
			if not follow then
				return -- no blow of that kind from here that is not through the middle
			end
			pitch, swing.yaw = follow.pitch, handed(self, follow.yaw)
		end
		self.io.request({ kind = "Attack", move = move, pitch = pitch })
	end
end

local function inTheWay(self: Brain, direction: Vector3, distance: number, reach: number): boolean
	local here = self.fighter.character.now.frame.Position
	for _, ally in self.io.allies() do
		if ally ~= self.fighter and ally.status.alive then
			local to = (ally.character.now.frame.Position - here) * FLAT
			-- a swing sweeps half a circle and does not ask whose body it meets
			if to.Magnitude < reach + 0.5 and to.Magnitude > 1e-3 and to.Unit:Dot(direction) > -0.1 then
				return true
			end
		end
	end
	return false
end

-- Takes another carried weapon in hand when it has none it can use.
local function rearm(self: Brain, now: number): boolean
	local c = self.fighter.character
	if self.fighter.machine.action or c.now.weapon or now < self.drawAt then
		return false
	end
	local best: number?
	for place, weapon in self.fighter.loadout do
		if c:handFor(weapon) and (not best or place < best) then
			best = place
		end
	end
	if not best then
		return false
	end
	self.drawAt = now + 0.5
	return (self.io.request({ kind = "Equip", place = best }))
end

-- Nearest weapon lying in sight that this body could still hold.
local function findDrop(self: Brain): Vector3?
	local c = self.fighter.character
	if c.now.weapon then
		return nil
	end
	local eye = Perception.eye(self.fighter)
	local best, nearest = nil :: Vector3?, DROP_SEARCH
	for _, drop in self.io.drops() do
		local handle = drop.model.PrimaryPart
		if handle and c:handFor(drop.weapon) then
			local distance = (handle.CFrame.Position - c.now.frame.Position).Magnitude
			if distance < nearest and self.io.visible(eye, handle.CFrame.Position + Vector3.yAxis * 0.5) then
				best, nearest = handle.CFrame.Position, distance
			end
		end
	end
	return best
end

local function fetch(self: Brain, at: Vector3, now: number)
	local c = self.fighter.character
	local to = (at - c.now.frame.Position) * FLAT
	self.state = "Disarmed"
	self.face = if to.Magnitude > 0.1 then to.Unit else self.face
	if (at - c.now.frame.Position).Magnitude <= Config.PickupReach - 1 then
		self.move = Vector3.zero
		if not self.fighter.machine.action and now >= self.pickupAt then
			self.pickupAt = now + 0.5
			self.io.request({ kind = "Pickup" })
		end
	else
		self.move = to.Unit
	end
end

local function fight(self: Brain, target: any, seen: Perception.Seen, now: number)
	local a, temper, rng = self.archetype, self.temper, self.rng
	local fighter = self.fighter
	local here = fighter.character.now.frame.Position
	local weapon = weaponOf(self)
	local body = Tactics.body(fighter)
	local hopping = fighter.status.locomotion == "Hop"

	local lead = seen.velocity * FLAT * math.min(self.reaction, 0.3) * 0.7
	local to = (seen.position + lead - here) * FLAT
	local distance = to.Magnitude
	local direction = if distance > 1e-3 then to / distance else self.heading
	self.face = direction
	-- a blow takes time to arrive: it is laid on where a moving body will be by then, not where it was seen
	local ahead = (seen.position + seen.velocity * FLAT * 0.5 * (self.reaction + (if a.tempo > 1.4 then 0.45 else 0.65)) - here) * FLAT
	local mark = if ahead.Magnitude > 1 then ahead.Unit else direction
	local radius = Tactics.body(target).radius - 0.5
	local reach = Tactics.reach(body, weapon) + radius
	-- legs keep two bodies 2.2 apart, so a kick is always worth trying from just beyond that
	local kickReach = math.max(Tactics.reach(body, "Kick") + radius, 2.4)

	local action = fighter.machine.action
	local whole = seen.arms + seen.legs
	if whole < (self.limbs[target] or whole) then
		self.respiteUntil = now + draw(rng, a.respite)
		self.retreatUntil, self.punishUntil = now + 0.7, 0
	end
	self.limbs[target] = whole

	if action and action.kind == "Guard" then
		self.state, self.move = "Guard", if distance > reach - 0.5 then direction * temper.walk else Vector3.zero
		if not action.releasedAt and ((now >= self.wardUntil and now - self.threatAt > GUARD_HOLD) or now - self.guardSince > GUARD_MOST) then
			if self.io.request({ kind = "GuardDown" }) and rng:NextNumber() < temper.punish then
				self.punishUntil = now + 0.8
				self.nextAttack = now
				self.wardAt = now + 1.5
			end
		end
		return
	elseif action and action.kind == "Attack" then
		if feint(self, now) then
			self.state, self.move = "Recover", Vector3.zero
			return
		end
		self.state = "Attack"
		local swing = self.swing
		if swing then
			self.face = turned(mark, swing.yaw)
		end
		-- steps in behind the blow, but not into the other body
		self.move = if distance > reach - 1.2 and not a.strikes[action.weapon] then direction * 0.5 else Vector3.zero
		-- it sees at once what its own blow has just cut off, and does not go on into the rest
		if target.status.arms + target.status.legs >= whole then
			followUp(self, distance, reach, Tactics.finishable(seen), now)
		end
		return
	elseif action then
		self.state, self.move = "Recover", Vector3.zero
		return
	end

	local opening = Tactics.opening(seen)
	if opening and now >= self.punishUntil and distance < reach + 2.5 then
		local key = `{seen.actionId}:{opening}`
		if self.opened[target] ~= key then
			self.opened[target] = key
			if rng:NextNumber() < temper.punish then
				self.punishUntil = now + 0.8
				self.nextAttack = math.min(self.nextAttack, now)
			end
		end
	end
	-- somebody rushing in is met before they arrive
	local coming = -seen.velocity:Dot(direction)
	local charged = a.charge ~= nil and coming > CHARGING and distance < reach + 5
	if seen.weapon and (charged or coming > 3 and distance < reach + 2) and now >= self.meetAt then
		self.meetAt = now + 2
		if rng:NextNumber() < temper.meet then
			self.punishUntil, self.nextAttack = now + 0.8, now
		end
	end
	local punishing = now < self.punishUntil

	local rested = now >= self.respiteUntil and now >= self.nextAttack and now >= self.stillUntil and now >= self.breathUntil
	if not self.met[target] then
		self.met[target] = true
		self.nextAttack = math.max(self.nextAttack, now + draw(rng, temper.greet))
		rested = false
	end
	local turn = rested and self.io.claim(target)
	-- the blow is chosen before the distance is: it decides where to stand
	local strikes = if weapon then a.strikes[weapon] else nil
	local finishing = Tactics.finishable(seen)
	local intent = self.intent
	if strikes and turn and (not intent or now >= self.intentUntil or not table.find(strikes, intent) or (intent.finish and not finishing)) then
		intent = Tactics.strike(strikes, rng, finishing or rng:NextNumber() < temper.heavy)
		self.intent, self.intentUntil = intent, now + 2.5
	elseif not strikes then
		intent, self.intent = nil, nil
	end
	local range = if weapon then reach else kickReach
	local wanted = range + temper.preferred
	if not weapon then
		wanted = kickReach - 0.3
	end
	if turn and intent then
		wanted = (intent.near + intent.far) / 2 + 0.2
	elseif turn then
		wanted = range + self.sloppy - (if weapon then math.max(0.9, -temper.preferred) else 0.3)
	elseif rested then
		wanted += 2.5 -- others have the turn
	end
	if not turn and weapon then
		if now >= self.probeAt then
			self.probeAt = now + rng:NextNumber(1.5, 3.5)
			if rng:NextNumber() < temper.probe then
				self.probeUntil = now + 0.4
			end
		end
		if now < self.probeUntil then
			wanted = range - 0.1
		end
	end
	if hopping and not turn then
		wanted += 1.2 -- on one leg it waits further off, but still has to step in to strike
	end

	if not (punishing and turn) and ward(self, seen, distance, weapon, now) then
		self.state = "Guard"
		return
	end

	if turn and not self.guardAt then
		local line = if intent then turned(mark, handed(self, intent.yaw)) else direction
		self.face = line
		local aimed = self.heading:Dot(line) >= math.cos(if intent then 0.2 else AIMED)
		local clear = self.tracks[target].visible and self.io.visible(Perception.eye(fighter), Perception.eye(target))
		local guarded = seen.action == "Guard" and not seen.lowered
		local kicking = (distance < a.crowd or guarded or not weapon) and distance <= kickReach
		if self.heldBack == nil and distance <= range + 0.3 then
			self.heldBack = now
		end
		local impatient = self.heldBack ~= nil and now - self.heldBack > temper.patience
		if aimed and clear and not inTheWay(self, direction, distance, range) then
			if kicking and (not weapon or rng:NextNumber() < temper.kick) then
				local pitch = Tactics.pitch(body.hip, distance, seen.height, 0.5)
				if begin(self, target, { "Kick" }, pitch, now) then
					self.state = "Attack"
					return
				end
			elseif strikes and intent and (punishing or impatient or rng:NextNumber() < temper.aggression * (if hopping then 0.6 else 1)) then
				-- where the other will be when the blow arrives, if it keeps coming
				local closing = math.max(-seen.velocity:Dot(direction), 0)
				local arrival = if a.charge and closing > CHARGING
					then distance - closing * a.charge
					else distance - math.min(closing * (if a.tempo > 1.4 then 0.8 else 0.7), if a.tempo > 1.4 then 5 else 1)
				local function fits(s: Archetypes.Strike): boolean
					-- somebody already close is struck with the close blows, however fast they are still coming
					local low = if distance < 4.5 then math.max(arrival, distance - 0.5) else arrival
					if s.shin and (closing > 2 or arrival < 5.1) then
						return false
					end
					-- beyond that the same blow goes through the middle
					return low >= s.near - 0.6 and arrival <= s.far + 0.2
				end
				local chosen: Archetypes.Strike? = if fits(intent) then intent else nil
				if not chosen and (punishing or impatient or distance < intent.near) then
					chosen = Tactics.strike(strikes, rng, finishing, fits)
					if chosen and self.heading:Dot(turned(mark, handed(self, chosen.yaw))) < math.cos(0.2) then
						self.intent, chosen = chosen, nil -- turns to it first
					end
				end
				if chosen then
					local plan = { chosen.move }
					local next = Weapons.get(weapon :: string).moves[chosen.move].next
					if #next > 0 and rng:NextNumber() < temper.chain then
						table.insert(plan, next[rng:NextInteger(1, #next)])
					end
					local pitch = chosen.pitch + rng:NextNumber(-0.03, 0.03)
					if begin(self, target, plan, pitch, now, handed(self, chosen.yaw)) then
						self.state = if punishing then "Punish" else "Attack"
						return
					end
				end
			elseif not strikes and weapon and distance <= reach + self.sloppy and (punishing or impatient or rng:NextNumber() < temper.aggression * (if hopping then 0.6 else 1)) then
				local share = Tactics.part(a.aim, rng, seen.legs < 2)
				local pitch = Tactics.pitch(body.shoulder, distance, seen.height, share) + rng:NextNumber(-a.aim.error, a.aim.error)
				if begin(self, target, Tactics.combo(a, weapon, temper.chain, rng), pitch, now) then
					self.state = if punishing then "Punish" else "Attack"
					return
				end
			end
		end
	elseif not turn then
		self.io.release()
	end

	if now < self.stillUntil then
		self.state, self.move = "Recover", Vector3.zero
		return
	end
	local behind = not turn and self.io.crowded(target) and seen.look:Dot(-direction) < 0.2
	if behind then
		-- come round to where it can be seen
		self.side = if seen.look:Dot(Vector3.new(-direction.Z, 0, direction.X)) >= 0 then 1 else -1
	elseif now >= self.sideAt then
		self.sideAt = now + rng:NextNumber(1.2, 3.5)
		self.side = -self.side
	end
	local off = distance - wanted
	local retreating = now < self.retreatUntil
	local radial = direction * math.clamp(off / 1.2, -0.7, 1) * temper.walk
	local strafe = Vector3.new(-direction.Z, 0, direction.X) * self.side * temper.circle * math.clamp(1.6 - math.abs(off) / 1.5, 0, 1)
	if retreating then
		self.state, self.move = "Retreat", -direction * 0.8 + strafe
	else
		self.state = if punishing and turn then "Punish" elseif off > 1 then "Approach" else "Circle"
		self.move = if punishing and turn then direction * math.clamp(off, -0.7, 1) else radial + strafe
	end
	-- stands clear of an ally's swing
	for _, ally in self.io.allies() do
		local theirs = ally ~= fighter and ally.status.alive and ally.machine.action
		if theirs and theirs.kind == "Attack" then
			local from = (here - ally.character.now.frame.Position) * FLAT
			if from.Magnitude < reach + 1.5 and from.Magnitude > 1e-3 then
				self.move = from.Unit
			end
		end
	end
	if not weapon then
		self.state = "Disarmed"
	end
end

-- Lets go of everything held about fighters who are dead or gone, so that their bodies can be collected.
function Brain.forget(self: Brain, living: { [any]: boolean })
	for _, map in { self.tracks, self.met, self.judged, self.opened, self.limbs } :: { { [any]: any } } do
		for fighter in map do
			if not living[fighter] then
				map[fighter] = nil
			end
		end
	end
	if self.attacker and not living[self.attacker] then
		self.attacker = nil
	end
	if self.target and not living[self.target] then
		self.target = nil
	end
end

-- Every step: the start of a swing by somebody in sight is noticed at once and understood a reflex later. Waiting for
-- the next decision would add more than a windup has to spare.
function Brain.react(self: Brain, now: number)
	local fighter = self.fighter
	if not fighter.status.alive or not fighter.character.active then
		return
	end
	for other, track in self.tracks do
		local action = other.character.now.action
		if track.visible and action and action.kind == "Attack" then
			local key = `{action.id}:{action.move}`
			if self.judged[other] ~= key then
				self.judged[other] = key
				table.insert(self.noticed, { seen = Perception.look(other, now), due = now + draw(self.rng, self.archetype.reflex) })
			end
		end
	end
	for i = #self.noticed, 1, -1 do
		local n = self.noticed[i]
		if now >= n.due then
			table.remove(self.noticed, i)
			defend(self, n.seen, weaponOf(self), now)
		end
	end
	raiseGuard(self, now)
end

-- Nobody in sight: it waits, looks round in slow sweeps and now and then strolls to another spot near its post. It
-- knows nothing of where anybody is beyond what it last sensed.
local function watch(self: Brain, now: number)
	local rng = self.rng
	local here = self.fighter.character.now.frame.Position
	self.state = "Idle"
	if not self.idle then
		self.idle, self.spot, self.looks = true, nil, 0
		self.waitUntil = now + draw(rng, FIRST_WAIT)
		self.move = Vector3.zero
		local last = self.lastAt
		local to = if last then (last - here) * FLAT else Vector3.zero
		self.face = if to.Magnitude > 0.5 then to.Unit else self.heading
		return
	end
	local spot = self.spot
	if spot then
		local to = (spot - here) * FLAT
		if to.Magnitude > 1 and now < self.waitUntil then
			self.face, self.move = to.Unit, to.Unit * STROLL
			return
		end
		self.spot, self.waitUntil = nil, now + draw(rng, WAIT)
	end
	self.move = Vector3.zero
	if now < self.waitUntil then
		return
	end
	self.looks += 1
	if self.looks % 3 == 0 then
		local angle = rng:NextNumber(0, 2 * math.pi)
		self.spot = self.post + Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(2, ROAM)
		self.waitUntil = now + 4 -- gives up on a spot it cannot get to
	else
		local angle = draw(rng, SWEEP)
		local h = self.heading
		self.face = Vector3.new(h.X * math.cos(angle) - h.Z * math.sin(angle), 0, h.X * math.sin(angle) + h.Z * math.cos(angle))
		self.waitUntil = now + angle / CALM_TURN + draw(rng, WAIT)
	end
end

function Brain.think(self: Brain, now: number)
	local fighter = self.fighter
	if not fighter.status.alive or not fighter.character.active then
		self.state, self.move, self.face = "Dead", Vector3.zero, nil
		self.io.release()
		return
	end
	takeStock(self)
	local a = self.archetype
	if now >= self.reactionAt then
		self.reactionAt = now + self.rng:NextNumber(1, 3)
		self.reaction = draw(self.rng, a.reaction)
	end
	Perception.observe(self.tracks, fighter, self.io.targets(), self.heading, {
		sight = a.sight, fov = a.fov, hearing = a.hearing, memory = a.memory, visible = self.io.visible,
	}, now)
	feel(self, now)
	local swing = self.swing
	local action = fighter.machine.action
	if swing and not (action and action.kind == "Attack") then
		endSwing(self, now)
	end

	local target, seen = choose(self, now)
	self.target = target
	if target and seen then
		self.idle, self.lastAt = false, seen.position
	end

	local weapon = weaponOf(self)
	if not weapon then
		if rearm(self, now) then
			self.state, self.move = "Recover", Vector3.zero
			return
		end
		local drop = findDrop(self)
		-- not across an enemy who is in striking distance
		if drop and (not seen or (seen.position - fighter.character.now.frame.Position).Magnitude > 4 or seen.weapon == nil) then
			self.idle = false
			fetch(self, drop, now)
			return
		end
	end

	if target and seen then
		if self.tracks[target].visible then
			fight(self, target, seen, now)
		else
			-- gone from sight: go and look where it was, never swing at the memory
			self.io.release()
			local to = (seen.position - fighter.character.now.frame.Position) * FLAT
			self.state = "Alert"
			self.face = if to.Magnitude > 0.5 then to.Unit else Vector3.new(self.heading.Z, 0, -self.heading.X)
			self.move = if to.Magnitude > 2 then to.Unit * self.temper.walk else Vector3.zero
		end
	else
		self.io.release()
		watch(self, now)
	end
	if action and action.kind == "Guard" and not action.releasedAt and (not seen or not target) then
		self.io.request({ kind = "GuardDown" })
	end
end

-- Every step: turns toward the wished facing no faster than the body can. Returns what the legs are told.
function Brain.steer(self: Brain, dt: number): (Vector3, Vector3)
	local face = self.face
	if face and face.Magnitude > 1e-3 then
		local from = math.atan2(self.heading.X, self.heading.Z)
		local to = math.atan2(face.X, face.Z)
		local difference = (to - from + math.pi) % (2 * math.pi) - math.pi
		local action = self.fighter.machine.action
		local rate = if self.idle then math.min(self.archetype.turnRate, CALM_TURN) else self.archetype.turnRate
		if action and action.kind == "Attack" then
			rate *= 0.35 -- a committed blow barely follows
		end
		local yaw = from + math.clamp(difference, -rate * dt, rate * dt)
		self.heading = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	end
	local move = self.move
	if move.Magnitude > 1 then
		move = move.Unit
	end
	return move, self.heading
end

return Brain
