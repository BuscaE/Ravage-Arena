--!strict
-- Its own blows: noticing a chance, choosing the blow, starting it, feinting, going on with a combo, and ending it.

local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local Adaptation = require(script.Parent.Adaptation)
local Archetypes = require(script.Parent.Archetypes)
local Body = require(script.Parent.Body)
local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Tactics = require(script.Parent.Tactics)

local Offence = {}

local FLAT = Mind.FLAT
local AIMED = 0.45 -- rad off the target within which a blow is started
local CHARGING = 6.3 -- studs/s towards it: faster than somebody who is only walking up

-- Wraps up a swing that is over.
function Offence.finish(self: Mind.Mind, now: number)
	local swing = self.swing
	if not swing then
		return
	end
	self.swing, self.daring = nil, false
	if self.memory then
		Adaptation.learn(self.memory, swing.target, "Answer", swing.met, now)
	end
	self.io.release()
	local a, temper = self.archetype, self.temper
	local flinch = swing.target.character.now.flinch
	local landed = flinch ~= nil and flinch.at > swing.flinch
	self.nextAttack = now + Mind.draw(self.rng, temper.cooldown)
	self.breathUntil = now + temper.cooldown[1] * 0.5 -- no opening cuts this short
	if swing.stopped and self.rng:NextNumber() < temper.flinch then
		self.retreatUntil = now + self.rng:NextNumber(0.3, 0.7) -- a weapon knocked back: give ground
	end
	self.stillUntil = now + Mind.draw(self.rng, if landed then a.recover else a.whiff)
end

local function begin(self: Mind.Mind, target: any, plan: { string }, pitch: number, now: number, yaw: number?): boolean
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
	-- a feint is for somebody who is known to answer
	local feints = Adaptation.towards(self.temper.feint, math.max(
		Adaptation.expects(self.memory, target, "Answer", "Guard", now), Adaptation.expects(self.memory, target, "Answer", "Roll", now)))
	self.swing = {
		id = action.id, target = target, flinch = if flinch then flinch.at else -1, plan = plan, step = 1, asked = 0, pitch = pitch, yaw = yaw or 0, stopped = false, met = "Stand",
		feintAt = if plan[1] ~= "Kick" and self.rng:NextNumber() < feints then now + 0.05 else nil,
	}
	self.heldBack, self.intent = nil, nil
	self.sloppy = if self.rng:NextNumber() < self.temper.mistake then self.rng:NextNumber(0.6, 1.6) else 0
	return true
end

-- Breaks a started blow off while it still can, and comes again.
local function feint(self: Mind.Mind, now: number): boolean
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
			pitch, swing.yaw = follow.pitch, Body.handed(self, follow.yaw)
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
	if feint(self, now) then
		self.state, self.move = "Recover", Vector3.zero
		return
	end
	self.state = "Attack"
	local swing = self.swing
	if swing then
		swing.met = answerOf(swing, view)
		self.face = Mind.turned(view.mark, swing.yaw)
	end
	-- steps in behind the blow, but not into the other body
	local weapon = (self.fighter.machine.action :: any).weapon
	self.move = if view.distance > view.reach - 1.2 and not self.archetype.strikes[weapon] then view.direction * 0.5 else Vector3.zero
	-- it sees at once what its own blow has just cut off, and does not go on into the rest
	if view.target.status.arms + view.target.status.legs >= view.whole then
		followUp(self, view, Tactics.finishable(view.seen), now)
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

-- Chances that shorten the wait: an opening it noticed, somebody rushing in who is met before they arrive.
function Offence.chances(self: Mind.Mind, view: Mind.View, now: number)
	local a, temper, rng = self.archetype, self.temper, self.rng
	local seen, distance = view.seen, view.distance
	local opening = Tactics.opening(seen)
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
	local coming = -seen.velocity:Dot(view.direction)
	local charged = a.charge ~= nil and coming > CHARGING and distance < view.reach + 5
	if seen.weapon and (charged or coming > 3 and distance < view.reach + 2) and now >= self.meetAt then
		self.meetAt = now + 2
		if rng:NextNumber() < temper.meet then
			self.punishUntil, self.nextAttack = now + 0.8, now
		end
	end
end

-- Rested and with nothing to punish: does it go in of its own accord? It asks itself about once a second.
function Offence.dares(self: Mind.Mind, now: number): boolean
	local bold = self.temper.bold
	if bold >= 1 or self.daring or now < self.punishUntil then
		return true
	elseif self.rng:NextNumber() < bold then
		self.daring = true
		return true
	end
	self.nextAttack = now + self.rng:NextNumber(0.7, 1.3)
	return false
end

-- The blow is chosen before the distance is: it decides where to stand.
function Offence.intend(self: Mind.Mind, view: Mind.View, turn: boolean, now: number)
	local strikes = if view.weapon then self.archetype.strikes[view.weapon] else nil
	local finishing = Tactics.finishable(view.seen)
	local intent = self.intent
	if strikes and turn and (not intent or now >= self.intentUntil or not table.find(strikes, intent) or (intent.finish and not finishing)) then
		self.intent = Tactics.strike(strikes, self.rng, finishing or self.rng:NextNumber() < self.temper.heavy)
		self.intentUntil = now + 2.5
	elseif not strikes then
		self.intent = nil
	end
end

local function kick(self: Mind.Mind, view: Mind.View, now: number): boolean
	return begin(self, view.target, { "Kick" }, Tactics.pitch(view.hip, view.distance, view.seen.height, 0.5), now)
end

-- The blow it has in mind, or one that fits better, if the distance is right for it.
local function place(self: Mind.Mind, view: Mind.View, strikes: { Archetypes.Strike }, intent: Archetypes.Strike, urgent: boolean, now: number): boolean
	local a, rng = self.archetype, self.rng
	local seen, distance = view.seen, view.distance
	-- where the other will be when the blow arrives, if it keeps coming
	local closing = math.max(-seen.velocity:Dot(view.direction), 0)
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
	if not chosen and (urgent or distance < intent.near) then
		chosen = Tactics.strike(strikes, rng, Tactics.finishable(seen), fits)
		if chosen and self.heading:Dot(Mind.turned(view.mark, Body.handed(self, chosen.yaw))) < math.cos(0.2) then
			self.intent, chosen = chosen, nil -- turns to it first
		end
	end
	if not chosen then
		return false
	end
	local plan = { chosen.move }
	local next = Weapons.get(view.weapon :: string).moves[chosen.move].next
	if #next > 0 and rng:NextNumber() < self.temper.chain then
		table.insert(plan, next[rng:NextInteger(1, #next)])
	end
	local pitch = chosen.pitch + rng:NextNumber(-0.03, 0.03)
	return begin(self, view.target, plan, pitch, now, Body.handed(self, chosen.yaw))
end

-- Its turn: strikes if it can and wants to. True when a blow has begun.
function Offence.strike(self: Mind.Mind, view: Mind.View, punishing: boolean, now: number): boolean
	local a, temper, rng = self.archetype, self.temper, self.rng
	local seen, distance, weapon = view.seen, view.distance, view.weapon
	local strikes, intent = if weapon then a.strikes[weapon] else nil, self.intent
	local range = if weapon then view.reach else view.kickReach
	local line = if intent then Mind.turned(view.mark, Body.handed(self, intent.yaw)) else view.direction
	self.face = line
	local aimed = self.heading:Dot(line) >= math.cos(if intent then 0.2 else AIMED)
	local clear = self.tracks[view.target].visible and self.io.visible(Perception.eye(self.fighter), Perception.eye(view.target))
	local guarded = seen.action == "Guard" and not seen.lowered
	local kicking = (distance < a.crowd or guarded or not weapon) and distance <= view.kickReach
	if self.heldBack == nil and distance <= range + 0.3 then
		self.heldBack = now
	end
	local impatient = self.heldBack ~= nil and now - self.heldBack > temper.patience
	if not aimed or not clear or inTheWay(self, view.direction, range) then
		return false
	end
	local urgent = punishing or impatient
	local eager = temper.aggression * (if view.hopping then 0.6 else 1)
	local kicks = if guarded then Adaptation.towards(temper.kick, Adaptation.expects(self.memory, view.target, "Answer", "Guard", now)) else temper.kick
	if kicking and (not weapon or rng:NextNumber() < kicks) then
		if kick(self, view, now) then
			self.state = "Attack"
			return true
		end
	elseif strikes and intent and (urgent or rng:NextNumber() < eager) then
		if place(self, view, strikes, intent, urgent, now) then
			self.state = if punishing then "Punish" else "Attack"
			return true
		end
	elseif not strikes and weapon and distance <= view.reach + self.sloppy and (urgent or rng:NextNumber() < eager) then
		local share = Tactics.part(a.aim, rng, seen.legs < 2)
		local pitch = Tactics.pitch(view.shoulder, distance, seen.height, share) + rng:NextNumber(-a.aim.error, a.aim.error)
		if begin(self, view.target, Tactics.combo(a, weapon, temper.chain, rng), pitch, now) then
			self.state = if punishing then "Punish" else "Attack"
			return true
		end
	end
	return false
end

return Offence
