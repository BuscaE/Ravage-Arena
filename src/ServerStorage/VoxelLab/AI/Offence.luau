--!strict
-- Its own blows: noticing a chance, choosing the blow, starting it, feinting, going on with a combo, and ending it.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local CombatState = require(Core.CombatState)
local Weapons = require(Core.Weapons)
local Adaptation = require(script.Parent.Adaptation)
local Archetypes = require(script.Parent.Archetypes)
local Body = require(script.Parent.Body)
local Ground = require(script.Parent.Ground)
local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Tactics = require(script.Parent.Tactics)

local Offence = {}

local FLAT = Mind.FLAT
local AIMED = 0.45 -- rad off the target within which a blow is started
local EXACT = 0.2 -- the same for a blow that is meant for one limb; one that has to be quick is turned during its windup
local UNAWARE = 0.3 -- cosine of the angle between somebody's look and it from which they do not see it coming
local HOLDS = 1.2 -- weight up to which somebody can be taken hold of (Grabs)
local PRISES = 14 -- times rather against a guard
local WEIGHED = { 0.7, 1.4 } -- seconds between two thoughts of running somebody down
local PROVED = 3 -- seconds after its first other blow from which it may run somebody down
local MERCY = 2 -- seconds for whoever it has just thrown off their feet: nobody is struck dead lying down
local SIDES, SEEKS, LOOKS = 8, 2.5, 1 -- looks to so many sides for a wall, and runs there for so long; seconds between two looks
local RUN_UP, SEES = 6, 15 -- studs: from a nearer wall it has no lead over whoever comes after it, from one further off its leap falls short
local WAITS = 1 -- seconds beside the wall for them to be far enough off
local ASKS = 0.25 -- seconds between two questions whether the wall is near enough
local GATHERS = 2.5 -- seconds in which it tries to get far enough away for a leap
local BEHIND = 6 -- studs behind them in which a wall makes it a bad idea
local THROWN = { 1.4, 2 } -- seconds it stands and looks after whom it has thrown
local LAPSES = 0.1 -- seconds after a combo could have gone on from which it does not any more, and the turn is given back
local SHOVED = { 0.9, 1.6 } -- seconds between two thoughts of shoving away whoever is too near for its weapon
local SHORT = { 0.8, 1.8 } -- studs by which a misjudged blow falls short
local BESIDE, ROUND = math.cos(AIMED), math.cos(1.3) -- how far to its side somebody is no longer in front of it, and how far round it can strike
local TOO_NEAR = 4 -- studs within which nothing is feinted
local FIRST = 0.03 -- seconds by which a blow has to be earlier than another
local COMING = 3 -- studs/s towards it from which somebody is on their way in
local PLUCK = 0.15 -- how much likelier it dares to go in after every time it did not (Offence.dares)
local HESITATES = 0.8 -- seconds for which it looks for its moment even when it has waited too long already
local STRIDE = 0.6 -- share of its walk that is left while it draws a weapon back, all in all
local ARRIVES = 0.4 -- share of its active window after which a swing has reached the middle of its arc

-- Wraps up a swing that is over.
function Offence.finish(self: Mind.Mind, now: number)
	local swing = self.swing
	if not swing then
		return
	end
	self.swing, self.daring, self.balks = nil, false, 0
	self.careful, self.charging = self.rng:NextNumber() < (self.archetype.care or 0), self.rng:NextNumber() < self.temper.charge
	if self.memory then
		Adaptation.learn(self.memory, swing.target, "Answer", swing.met, now)
	end
	self.io.release()
	local a, temper = self.archetype, self.temper
	local flinch = swing.target.character.now.flinch
	local landed = flinch ~= nil and flinch.at > swing.flinch
	local calm = 1 - self.hurt * (a.anger or 0) -- what is left of its pauses
	self.nextAttack = now + Mind.draw(self.rng, temper.cooldown) * calm
	self.idleSince = now
	self.breathUntil = now + math.min(temper.cooldown[1] * 0.5, a.longest or math.huge) -- no opening cuts this short
	local owed = self.fighter.machine.owed
	if owed and now < owed and self.rng:NextNumber() < temper.punish then
		-- its blow has been broken, and the next one cannot be: it strikes straight back
		self.nextAttack, self.breathUntil, self.stillUntil, self.retreatUntil = now, now, now, now
		self.punishUntil = now + 1.2
		return
	end
	if swing.stopped and self.rng:NextNumber() < temper.flinch then
		self.retreatUntil = now + self.rng:NextNumber(0.3, 0.7) -- a weapon knocked back: give ground
	end
	self.stillUntil = now + Mind.draw(self.rng, if landed then a.recover else a.whiff) * calm
	if landed and swing.fells then
		self.respiteUntil = math.max(self.respiteUntil, now + MERCY)
	end
	if self.throwTo then
		self.throwTo = nil
		self.stillUntil = now + Mind.draw(self.rng, THROWN) -- lets them get up again
		return
	end
	if not landed and not swing.stopped and self.rng:NextNumber() < temper.wary then
		self.retreatUntil = self.stillUntil + self.rng:NextNumber(0.3, 0.6) -- struck at nothing: out of there before the answer comes
	elseif self.rng:NextNumber() < temper.leave then
		self.retreatUntil = self.stillUntil + self.rng:NextNumber(0.4, 0.8)
	end
end

-- Seconds into a blow until which it can be broken off (CombatState): the longer it is shown, the better it deceives.
local function feintable(action: any): number
	local move = Weapons.get(action.weapon).moves[action.move]
	return math.min(move.cancelUntil * math.max(1, action.startup / move.startup), action.startup * 0.6)
end

-- Does it go for the end of somebody who is as good as beaten? Not everybody sees that they are.
local function finishes(self: Mind.Mind, seen: Perception.Seen): boolean
	return not self.spares and Tactics.finishable(seen)
end

-- quick: an answer to something that will not last, and so never a feint.
local function begin(self: Mind.Mind, target: any, plan: { string }, pitch: number, now: number, quick: boolean, yaw: number?, gap: number?): boolean
	local natural = plan[1] == "Kick" or plan[1] == "Bash"
	local weapon = if plan[1] == "Kick" then "Kick" elseif natural then "Shield" else Body.weapon(self) :: string
	if not self.io.ready(weapon, plan[1]) then
		return false
	end
	local move = Weapons.get(weapon).moves[plan[1]]
	local ok = self.io.request({ kind = "Attack", move = plan[1], pitch = pitch })
	local action = self.fighter.machine.action
	if not ok or not action or action.kind ~= "Attack" then
		return false
	end
	move = Weapons.get(weapon).moves[action.move or plan[1]] or move -- without arms a Kick becomes something else
	local flinch = target.character.now.flinch
	-- a feint is for somebody who is known to answer
	local feints = Adaptation.towards(self.temper.feint, math.max(
		Adaptation.expects(self.memory, target, "Answer", "Guard", now), Adaptation.expects(self.memory, target, "Answer", "Roll", now)))
	self.swing = {
		id = action.id, target = target, flinch = if flinch then flinch.at else -1, plan = plan, step = 1, asked = 0, pitch = pitch, yaw = yaw or 0, stopped = false, fells = move.profile.fells == true, met = "Stand", gap = gap,
		feintAt = if not quick and not natural and self.rng:NextNumber() < feints then now + feintable(action) * self.rng:NextNumber(0.6, 0.9) else nil,
	}
	self.heldBack, self.intent = nil, nil
	if not self.proven then
		self.proven, self.rushAt, self.dropAt = true, now + PROVED, now + 2 * PROVED -- it has shown what else it can do
	end
	local grabs = self.archetype.grabs
	if move.grab and grabs then
		self.grabAt = now + Mind.draw(self.rng, grabs)
	end
	return true
end

-- Breaks a started blow off while it still can, and comes again.
local function feint(self: Mind.Mind, view: Mind.View, now: number): boolean
	local swing = self.swing
	if not swing or not swing.feintAt or now < swing.feintAt then
		return false
	end
	swing.feintAt = nil
	if view.distance < TOO_NEAR then
		return false -- whoever stands empty-handed here is struck
	end
	if not self.io.request({ kind = "Feint" }) then
		return false
	end
	self.swing = nil
	self.nextAttack = now + self.rng:NextNumber(0.2, 0.45)
	self.punishUntil = self.nextAttack + 0.6
	return true
end

-- Asks for the next move of the combo shortly before the running one can chain.
local function followUp(self: Mind.Mind, view: Mind.View, finishing: boolean, now: number)
	local swing = self.swing
	local action = self.fighter.machine.action
	local distance = view.distance
	if not swing or not action or action.kind ~= "Attack" then
		return
	end
	swing.stopped = swing.stopped or action.stopAt ~= nil
	if action.id ~= swing.id then -- the combo went on
		swing.id = action.id
		swing.step += 1
	end
	local move = swing.plan[swing.step + 1]
	if not move or swing.asked > swing.step or action.stopAt or now < self.respiteUntil or distance > view.reach + 0.8 then
		return
	end
	if view.seen.look:Dot(-view.direction) < 0 and self.io.crowded(view.target) then
		return -- it has turned to another of us: nobody strikes on into its back
	end
	local running = Weapons.get(action.weapon).moves[action.move :: string]
	local over = now - self.fighter.machine.since - action.startup - running.active
	if over >= math.max(running.chainAt - 0.18, 0.02) and over < running.chainAt + LAPSES then -- late enough to have seen what the last one did
		swing.asked = swing.step + 1
		local pitch = swing.pitch
		local strikes = self.archetype.strikes[action.weapon]
		if strikes then
			local follow = Tactics.strike(strikes, self.rng, finishing, function(s)
				return s.move == move and (s.wild == true) == self.wild and distance >= s.near - 0.3 and distance <= s.far + 0.3
			end)
			if not follow then
				return -- no blow of that kind from here that is not through the middle
			end
			pitch, swing.yaw, swing.gap = follow.pitch, Body.handed(self, follow), (follow.near + follow.far) / 2
		end
		self.io.request({ kind = "Attack", move = move, pitch = pitch })
	end
end

-- How the other is taking the blow, as far as it shows by now. A guard or a roll is remembered over what came later.
local function answerOf(swing: Mind.Swing, view: Mind.View): Adaptation.Answer
	local kind = view.seen.action
	if swing.met == "Guard" or swing.met == "Roll" then
		return swing.met :: any
	elseif kind == "Guard" or kind == "Roll" then
		return kind :: any
	elseif kind == "Attack" then
		return "Trade"
	end
	return if view.distance > view.reach + 1.5 then "Away" else swing.met
end

-- While its own blow is under way.
function Offence.carryOn(self: Mind.Mind, view: Mind.View, now: number)
	if feint(self, view, now) then
		self.state, self.move = "Recover", Vector3.zero
		return
	end
	self.state = "Attack"
	if self.fighter.grip then
		-- it does not look at whom it holds, but where they are to fly
		self.throwTo = self.throwTo or Ground.hurts(self)
		self.face, self.move = self.throwTo, Vector3.zero
		return
	end
	local swing = self.swing
	if swing then
		swing.met = answerOf(swing, view)
		self.face = Mind.turned(view.mark, swing.yaw)
	end
	-- into the blow, but not into the other body: the distance is made while the weapon is drawn back
	local action = self.fighter.machine.action :: any
	if swing and swing.gap then
		local off = view.distance - swing.gap
		local drawn = now - self.fighter.machine.since < action.startup
		self.move = if drawn and math.abs(off) > 0.25 then view.direction * math.clamp(off / 0.7, if self.archetype.relentless then 0 else -1, 1) else Vector3.zero
	else
		self.move = if view.distance > view.reach - 1.2 then view.direction * 0.5 else Vector3.zero
	end
	-- it sees at once what its own blow has just cut off, and does not go on into the rest
	if view.target.status.arms + view.target.status.legs >= view.whole then
		followUp(self, view, finishes(self, view.seen), now)
	end
	local move = Weapons.get(action.weapon).moves[action.move]
	local more = swing ~= nil and swing.asked > swing.step
	if move and not more and now - self.fighter.machine.since > action.startup + move.active + (if swing and swing.plan[swing.step + 1] and not action.stopAt then move.chainAt + LAPSES else 0) then
		self.io.release() -- nothing more comes of it: the next one may get ready while it recovers
	end
end

local function inTheWay(self: Mind.Mind, direction: Vector3, reach: number): boolean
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

-- Does the other stand at its side?
local function beside(self: Mind.Mind, view: Mind.View): boolean
	return self.heading:Dot(view.direction) < BESIDE
end

-- An opening it noticed shortens the wait.
function Offence.chances(self: Mind.Mind, view: Mind.View, now: number)
	local temper, rng = self.temper, self.rng
	local seen, distance = view.seen, view.distance
	local quickest = if view.weapon then Offence.windup(self, view.weapon, Weapons.get(view.weapon).openers[1]) else math.huge
	-- with a blow for whoever is beside it, it does not turn to them first
	if now >= self.stillUntil and distance < view.reach and beside(self, view) and Tactics.beside(self.archetype.strikes[view.weapon or ""]) then
		self.nextAttack = math.min(self.nextAttack, now)
	end
	-- past the point of a long weapon: a shove does not wait for its turn to strike
	local keep = self.archetype.keep
	if keep and view.weapon and distance < math.min(keep, view.kickReach) and now >= self.shoveAt then
		self.shoveAt = now + rng:NextNumber(SHOVED[1], SHOVED[2])
		if rng:NextNumber() < temper.kick then
			self.nextAttack, self.stillUntil = math.min(self.nextAttack, now), math.min(self.stillUntil, now)
		end
	end
	local opening = Tactics.opening(seen, quickest, now - seen.at)
	if not opening and self.archetype.flank and seen.look:Dot(-view.direction) < UNAWARE then
		opening = "unaware" -- it is looking elsewhere
	end
	if opening and now >= self.punishUntil and distance < view.reach + 2.5 then
		local key = `{seen.actionId}:{opening}`
		if self.opened[view.target] ~= key then
			self.opened[view.target] = key
			if rng:NextNumber() < temper.punish then
				self.punishUntil = now + 0.8
				self.nextAttack = math.min(self.nextAttack, now)
			end
		end
	end
end

-- Rested and with nothing to punish: does it go in of its own accord? It asks itself about once a second. As long as others fight
-- whoever it looks at, it may hang back; when it is up to nobody else, every time it does not dare makes the next more likely.
function Offence.dares(self: Mind.Mind, target: any, now: number): boolean
	local bold = self.temper.bold + PLUCK * self.balks
	if bold >= 1 or self.daring or now < self.punishUntil then
		return true
	elseif self.rng:NextNumber() < bold then
		self.daring = true
		return true
	end
	self.balks += if self.io.crowded(target) then 0 else 1
	self.nextAttack = now + self.rng:NextNumber(0.7, 1.3)
	return false
end

-- Does it take hold of them now, and how much rather than strike? It is the answer to a guard, and else a rare surprise.
local function grabs(self: Mind.Mind, view: Mind.View, now: number): boolean | number
	if not self.archetype.grabs or now < self.grabAt or (view.target.character.kit.weight or 1) > HOLDS then
		return false
	end
	local guards = if view.seen.action == "Guard" and not view.seen.lowered then 1 else Adaptation.expects(self.memory, view.target, "Answer", "Guard", now)
	return 1 + guards * PRISES
end

-- Ready to leap, and too near for it: a beast that runs makes room first, and gives that up after a while.
function Offence.gathers(self: Mind.Mind, view: Mind.View, now: number): boolean
	local a = self.archetype
	local r = a.rush
	if not r or not a.runs or now < self.rushAt or view.distance >= r.near or not self.io.ready(view.weapon or "", r.move) then
		return false
	end
	local since = self.gathers or now
	self.gathers = since
	if now - since > GATHERS or self.fighter.status.locomotion ~= "Normal" then
		self.gathers, self.rushAt = nil, now + r.every[1] / 2
		return false
	end
	return true
end

-- Runs down, or leaps on, somebody who keeps away from it. Whoever has a wall behind them is a trap: it takes wits to see that.
function Offence.rush(self: Mind.Mind, view: Mind.View, now: number): boolean
	local r = self.archetype.rush
	if not r or not view.weapon or now < self.rushAt or view.distance < r.near or view.distance > r.far
		or not self.tracks[view.target].visible or self.heading:Dot(view.direction) < math.cos(AIMED) then
		return false
	end
	self.rushAt = now + self.rng:NextNumber(WEIGHED[1], WEIGHED[2])
	local eye = Perception.eye(self.fighter)
	if not self.io.visible(eye, eye + view.direction * (view.distance + BEHIND)) and self.rng:NextNumber() < r.wits then
		return false
	end
	if self.rng:NextNumber() < self.temper.aggression and begin(self, view.target, { r.move }, 0, now, true) then
		self.rushAt, self.gathers = now + Mind.draw(self.rng, r.every), nil
		self.state = "Attack"
		return true
	end
	return false
end

-- Up a wall, and down on whoever has not kept an eye on it. It looks round for a wall, runs there, and waits a moment for them
-- to be far enough off. True: that is what it does now.
function Offence.perch(self: Mind.Mind, view: Mind.View, now: number): boolean
	local d, climb = self.archetype.drop, self.io.climb
	if not d or not climb or now < self.dropAt or view.weapon == nil then
		return false
	end
	local way = self.wall
	if not way then
		self.dropAt = now + LOOKS
		if self.fighter.status.locomotion ~= "Normal" then
			return false
		end
		local eye, first = Perception.eye(self.fighter), self.rng:NextInteger(1, SIDES)
		for i = 1, SIDES do
			local to = Mind.turned(view.direction, (first + i) * 360 / SIDES)
			if to:Dot(view.direction) < 0.1 and self.io.visible(eye, eye + to * RUN_UP) and not self.io.visible(eye, eye + to * SEES) then
				way = to
				break
			end
		end
		if not way then
			return false
		end
		self.wall, self.wallBy, self.dropAt, self.perched = way, now + SEEKS, now, false
	end
	if now > self.wallBy then
		self.wall, self.dropAt = nil, now + d.every[1] / 2
		return false
	end
	if now >= self.climbAt then
		self.climbAt = now + ASKS
		-- a wall too near to them is passed by
		local at = if view.distance >= d.near - 2 and view.distance <= d.far then climb(d.move) else nil
		local there = at ~= nil and at:Dot(view.direction) < 0.3
		if there and not self.perched then
			self.wallBy = math.min(self.wallBy, now + WAITS)
		end
		self.perched = there
	end
	if self.perched and view.distance >= d.near and self.heading:Dot(view.direction) > math.cos(AIMED)
		and self.io.claim(view.target) and begin(self, view.target, { d.move }, 0, now, true) then
		self.wall, self.dropAt = nil, now + Mind.draw(self.rng, d.every)
		self.state = "Attack"
		return true
	end
	self.state = "Retreat"
	self.move, self.face = if self.perched then Vector3.zero else (way :: Vector3) * (self.archetype.runs or 1), if self.perched then view.direction else way
	self.goal = view.here + (way :: Vector3) * SEES
	return true
end

-- Will the next blow be a misjudged one? With a weapon that can be swung beside somebody it goes there, whatever they do
-- meanwhile; with any other it falls short, unless they step into it.
local function blunder(self: Mind.Mind, strikes: { Archetypes.Strike })
	self.sloppy, self.wild = 0, false
	self.spares = self.rng:NextNumber() >= (self.archetype.kills or 1)
	if self.rng:NextNumber() < self.temper.mistake then
		self.wild = Tactics.wild(strikes)
		self.sloppy = if self.wild then 0 else self.rng:NextNumber(SHORT[1], SHORT[2])
	end
end

-- The blow is chosen before the distance is: it decides where to stand.
function Offence.intend(self: Mind.Mind, view: Mind.View, turn: boolean, now: number)
	local strikes = if view.weapon then self.archetype.strikes[view.weapon] else nil
	local finishing = finishes(self, view.seen)
	local intent, aside = self.intent, beside(self, view)
	if strikes and turn and not intent then
		blunder(self, strikes)
	end
	if strikes and turn and (not intent or (intent.beside ~= nil and intent.beside ~= aside) or now >= self.intentUntil or not table.find(strikes, intent) or (intent.finish and not finishing)) then
		self.intent = Tactics.strike(strikes, self.rng, finishing or self.rng:NextNumber() < self.temper.heavy, function(s)
			return if (s.wild == true) ~= self.wild or (s.beside ~= nil and s.beside ~= aside) then false elseif s.grab then grabs(self, view, now) else true
		end)
		self.intentUntil = now + 2.5
	elseif not strikes then
		self.intent = nil
	end
end

-- Makes room with what the body itself strikes with: the shield as long as it has one, else a foot.
local function kick(self: Mind.Mind, view: Mind.View, now: number): boolean
	if self.fighter.status.plates.Shield and self.fighter.status.limbs.LeftArm then
		return begin(self, view.target, { "Bash" }, -0.1, now, true)
	end
	return begin(self, view.target, { "Kick" }, Tactics.pitch(view.hip, view.distance, view.seen.height, 0.5), now, true)
end

-- Out from behind its guard: shoves away whoever has got past the point of its weapon.
function Offence.push(self: Mind.Mind, view: Mind.View, now: number): boolean
	local keep = self.archetype.keep
	if not keep or not view.weapon or view.distance >= math.min(keep, view.kickReach) or now < math.max(self.shoveAt, self.threatAt) or not self.io.claim(view.target) then
		return false
	end
	self.shoveAt = now + Mind.draw(self.rng, SHOVED)
	return self.rng:NextNumber() < self.temper.kick and kick(self, view, now)
end

-- Seconds from the first motion of one of its blows until it is live.
function Offence.windup(self: Mind.Mind, weapon: string, move: string): number
	local w = Weapons.get(weapon)
	return CombatState.windup(w, w.moves[move], false, self.archetype.tempo, self.archetype.tells)
end

-- The longest windup with which its own blow would still be there first, if the other strikes as soon as they can.
function Offence.lead(view: Mind.View, now: number): number
	local seen = view.seen
	if not seen.weapon then
		return math.huge
	end
	local weapon = Weapons.get(seen.weapon)
	local _, theirs = Weapons.reach(weapon, 2.5)
	local t = seen.t + now - seen.at
	if seen.action == "Attack" and seen.move and not seen.stopped then
		local move = Weapons.get(seen.actionWeapon :: string).moves[seen.move]
		if move and t < seen.startup + move.active and view.distance < theirs + 1 then
			return seen.startup - t - FIRST -- that blow is on its way
		end
	end
	local coming = math.max(-seen.velocity:Dot(view.direction), 0.1)
	local free = if seen.action and seen.over < math.huge then math.max(seen.over - now, 0) else 0
	return math.max(free, math.max(view.distance - theirs, 0) / coming) + weapon.moves[weapon.openers[1]].startup - FIRST
end

local function combo(self: Mind.Mind, weapon: string, first: string?): { string }
	return Tactics.combo(weapon, first, self.archetype.blows, self.temper.chain, self.rng, function(move)
		return Body.able(self, weapon, move)
	end)
end

-- The blow it has in mind, or one that fits better, if the distance is right for it.
local function place(self: Mind.Mind, view: Mind.View, strikes: { Archetypes.Strike }, intent: Archetypes.Strike, urgent: boolean, impatient: boolean, now: number): boolean
	local rng = self.rng
	local seen = view.seen
	local distance = view.distance - self.sloppy -- a misjudged blow is a good one, for somebody who stands nearer
	local closing = math.max(-seen.velocity:Dot(view.direction), 0)
	local moves = Weapons.get(view.weapon :: string).moves
	local lead = if self.careful and not impatient then Offence.lead(view, now) else math.huge
	local aside = beside(self, view)
	local function fits(s: Archetypes.Strike): boolean
		local windup, active = Offence.windup(self, view.weapon :: string, s.move), moves[s.move].active
		if windup > lead or (s.wild == true) ~= self.wild or (s.beside ~= nil and s.beside ~= aside) or (s.grab and s ~= intent and not grabs(self, view, now)) then
			return false
		end
		-- where the other will be when the blow arrives, if it keeps coming; and how much nearer it can get itself
		local arrival = distance - closing * (windup + ARRIVES * active)
		local stride = if closing > COMING then 0 else view.pace * STRIDE * windup -- whoever comes running is let come
		-- somebody already close is struck with the close blows, however fast they are still coming
		local low = if distance < 4.5 then math.max(arrival, distance - 0.5) else arrival
		if not Body.able(self, view.weapon :: string, s.move) then
			return false
		end
		-- beyond that the same blow goes through the middle
		return low >= s.near - 0.6 and arrival - stride <= s.far
	end
	local chosen: Archetypes.Strike? = if fits(intent) then intent else nil
	if not chosen and (urgent or distance < intent.near) then
		chosen = Tactics.strike(strikes, rng, finishes(self, seen), fits)
		if chosen and not chosen.beside and self.heading:Dot(Mind.turned(view.mark, Body.handed(self, chosen))) < math.cos(if urgent then AIMED else EXACT) then
			self.intent, chosen = chosen, nil -- turns to it first
		end
	end
	if not chosen then
		return false
	end
	local plan = combo(self, view.weapon :: string, chosen.move)
	local pitch = chosen.pitch + rng:NextNumber(-0.03, 0.03)
	return begin(self, view.target, plan, pitch, now, urgent, Body.handed(self, chosen), (chosen.near + chosen.far) / 2 + self.sloppy)
end

-- Its turn: strikes if it can and wants to. True when a blow has begun.
function Offence.strike(self: Mind.Mind, view: Mind.View, punishing: boolean, now: number): boolean
	local a, temper, rng = self.archetype, self.temper, self.rng
	local seen, distance, weapon = view.seen, view.distance, view.weapon
	local strikes, intent = if weapon then a.strikes[weapon] else nil, self.intent
	local range = if weapon then view.reach else view.kickReach
	local line = if intent then Mind.turned(view.mark, Body.handed(self, intent)) else view.direction
	self.face = line
	local clear = self.tracks[view.target].visible and self.io.visible(Perception.eye(self.fighter), Perception.eye(view.target))
	local guarded = seen.action == "Guard" and not seen.lowered
	local kicking = (distance < a.crowd or guarded or not weapon or self.shoves) and distance <= view.kickReach
	if self.heldBack == nil and distance <= range + 0.3 then
		self.heldBack = now
	end
	local impatient = self.heldBack ~= nil and now - self.heldBack > temper.patience
	local ready = not seen.action and seen.weapon ~= nil
	local urgent = punishing or impatient or Mind.overdue(self, view.target, now, HESITATES)
	local aimed = self.heading:Dot(line) >= (if intent and intent.beside then ROUND else math.cos(if intent and not urgent then EXACT else AIMED))
	if not aimed or not clear or inTheWay(self, view.direction, range) then
		return false
	end
	if self.careful and not impatient then
		if now < self.threatAt then
			return false -- something is coming, and would be there first
		elseif ready and not (kicking and a.keep) and distance < select(2, Weapons.reach(Weapons.get(seen.weapon :: string), 2.5)) - 0.4 then
			self.retreatUntil = now + rng:NextNumber(0.25, 0.45)
			self.nextAttack = self.retreatUntil
			return false
		end
	end
	local eager = temper.aggression * (if view.hopping then 0.6 else 1)
	local kicks = if guarded then Adaptation.towards(temper.kick, Adaptation.expects(self.memory, view.target, "Answer", "Guard", now)) else temper.kick
	if kicking and (not weapon or self.shoves or rng:NextNumber() < kicks) then
		if kick(self, view, now) then
			self.state = "Attack"
			return true
		end
	elseif self.shoves and not urgent then
		return false -- first to where the foot reaches
	elseif strikes and intent and (urgent or rng:NextNumber() < eager) then
		if place(self, view, strikes, intent, urgent, impatient, now) then
			self.state = if punishing then "Punish" else "Attack"
			return true
		end
	elseif not strikes and weapon and distance <= view.reach + self.sloppy and (urgent or rng:NextNumber() < eager) then
		local pitch = Tactics.pitch(view.shoulder, distance, seen.height, Tactics.part(rng, seen.legs < 2)) + rng:NextNumber(-0.08, 0.08)
		local plan = combo(self, weapon)
		if #plan > 0 and begin(self, view.target, plan, pitch, now, urgent) then
			self.state = if punishing then "Punish" else "Attack"
			return true
		end
	end
	return false
end

return Offence
