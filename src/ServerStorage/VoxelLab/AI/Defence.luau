--!strict
-- Answers to what comes: which guard, when to raise it and when to let it go, a roll or a step out of the way, and
-- striking back at a blow that it felt stop on its own guard.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local CombatState = require(Core.CombatState)
local Locomotion = require(Core.Locomotion)
local Vitals = require(Core.Vitals)
local Weapons = require(Core.Weapons)
local Adaptation = require(script.Parent.Adaptation)
local Body = require(script.Parent.Body)
local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Personalities = require(script.Parent.Personalities)
local Tactics = require(script.Parent.Tactics)

local Defence = {}

local GUARD_HOLD = 0.3 -- keeps a guard up this long after the last threat
local GUARD_MOST = 1.8
local PRESSED = 0.8 -- more seconds of it, with the next blow about to come
local STEP = 0.8 -- share of its speed at which it steps back
local LUNGE = 0.6 -- studs by which a blow carries whoever strikes it
local GUARDED = 4.8 -- studs at which a guard covers best
local CAUGHT = 0.8 -- how surely the wrong expectation misleads
local AGAIN = 2 -- seconds within which the same blow counts as the same again
local EVADED = 0.17 -- seconds into a roll at which a blow should arrive: in the middle of what nothing can hit
local HIGH = 0.6 -- the aim of a shield that waits for a slow blow
local SEEN = 0.15 -- the same while the blow is already on its way
local SETS = { 1.6, 2.4 } -- seconds for which it holds it there
local WARNS = 0.3 -- seconds for which it has been seen there when a blow begins that it turns away
local AFTER = { 5, 8 } -- seconds until it tries that again once it has worked: never twice in a row
local SPECIAL = 0.75 -- chance to roll out of an ultimate, for those who are not even better at it
local TAUGHT, FORGETS = 0.35, 14 -- what one blow past its shield teaches it, and seconds until half of that is forgotten
local AMISS = 0.45 -- rad by which a shield is held too high or too low by mistake
local ARRIVES = 0.4 -- share of its active window after which a swing has reached the middle of its arc

-- wrong: chance to take another line than the one that meets the blow; instead: that other is the expected blow's. With a
-- shield there is only one line that matters: then it is held too high or too low.
local function lineFor(self: Mind.Mind, own: Weapons.Weapon, seen: Perception.Seen, wrong: number, instead: string?): (string?, number)
	local guard = own.guard
	if not guard then
		return nil, 0
	end
	local right = Weapons.guardAgainst(own, seen.move :: string, seen.side, if self.fighter.character.now.hand == "LeftArm" then -1 else 1)
	if right and self.rng:NextNumber() >= wrong then
		return right, seen.pitch
	elseif guard.open then
		return right, seen.pitch + (if self.rng:NextNumber() < 0.5 then -AMISS else AMISS)
	elseif instead and guard.lines[instead] then
		return instead, seen.pitch
	end
	local lines = { "Left", "Right", "High" }
	return lines[self.rng:NextInteger(1, 3)], seen.pitch
end

-- Does this blow come round what it guards with, or go through it?
local function gets(own: Weapons.Weapon, seen: Perception.Seen, by: Weapons.Weapon, swing: Weapons.Move): boolean
	return Weapons.open(own, seen.move :: string, seen.side) or not CombatState.holds(own, by, swing)
end

-- Seconds a guard should have been moving when a blow meets it to turn it away: it stands, and has not stood for long.
local function turning(own: Weapons.Weapon): number
	local guard = own.guard :: Weapons.Guard
	return (guard.raise + guard.parryWindow) / 2
end

-- How likely it steps away from that by now: every time teaches it, and it forgets again.
local function learnt(self: Mind.Mind, now: number): number
	return math.min(self.gaps * 0.5 ^ ((now - self.gapsAt) / FORGETS) * TAUGHT, 1) * self.archetype.insight
end

-- Where it waits for a blow it knows: nil if its guard has no line on that side.
local function waitingFor(guard: Weapons.Guard, blow: string): (string?, number)
	local side, height = Adaptation.guard(blow)
	return if guard.lines[side] then side elseif guard.open then guard.default else nil, height
end

-- Has it the legs and the breath to roll?
function Defence.fresh(self: Mind.Mind): boolean
	return self.fighter.status.legs == 2 and Vitals.affords(self.fighter.vitals, Vitals.ROLL)
end

-- Studs by which a step back would leave it out of reach of a blow that is live in `remaining` seconds; less than 0: caught.
local function clearance(self: Mind.Mind, seen: Perception.Seen, swing: Weapons.Move, remaining: number): number
	local here = self.fighter.character.now.frame.Position
	local to = (seen.position - here) * Mind.FLAT
	if to.Magnitude < 1e-3 then
		return -math.huge
	end
	local _, far = Weapons.reach(Weapons.get(seen.actionWeapon :: string), 2.5)
	local time = math.max(remaining, 0) + swing.active * 0.5
	local coming = math.max(-seen.velocity:Dot(to.Unit), 0)
	local params = Locomotion.params(self.fighter.character.kit.name)
	return to.Magnitude - far - LUNGE + (params.walk * params.back * STEP - coming) * time
end

-- Does it turn this blow away on purpose? Only a slow one, and never without having shown it: either its shield has been up high for
-- a while when the blow begins (set), or the blow takes so long that the shield is seen going up before it goes into it. Only a
-- guard that is raised anew turns anything away (Arena), and High is the line for it: in front of the body a heavy blow has
-- touched the iron before.
local function turns(self: Mind.Mind, own: Weapons.Weapon, seen: Perception.Seen, with: Weapons.Weapon, swing: Weapons.Move, remaining: number, now: number): boolean
	local often, guard, action = self.archetype.sets, own.guard, self.fighter.machine.action
	local waited = now < self.setUntil and action ~= nil and action.kind == "Guard" and now - (seen.startup - remaining) - self.guardSince >= WARNS
	self.setUntil, self.anew = 0, false
	if not often or not guard or now < self.setAt or (action and action.kind ~= "Guard") or seen.grown > 1 or not Tactics.slow(seen)
		or not CombatState.holds(own, with, swing, true) or Weapons.open(own, seen.move :: string, seen.side) then
		return false
	end
	local contact = remaining + ARRIVES * swing.active
	local time = contact - turning(own) -- until the shield has to go into it
	if waited then
		if contact < guard.raise then
			return false
		end
	elseif time < SEEN or self.rng:NextNumber() >= often then
		return false
	else
		self.io.request({ kind = "GuardUp", move = "High", pitch = HIGH })
	end
	self.guardLine, self.guardPitch, self.guardAt, self.anew = "High", seen.pitch, now + math.max(time, 0), true
	return true
end

-- A swing coming this way is judged once: guard it, step out of it, or take the chance.
function Defence.answer(self: Mind.Mind, by: any, seen: Perception.Seen, now: number)
	local here = self.fighter.character.now.frame.Position
	local remaining = Tactics.threat(seen, here, now)
	if not remaining then
		return
	end
	local with = Weapons.get(seen.actionWeapon :: string)
	local swing = with.moves[seen.move :: string]
	self.threatAt = now + math.max(remaining, 0) -- the guard stays up past the moment the blow is due
	-- it has been attacked: no more sizing up, and no more respite
	self.respiteUntil = math.min(self.respiteUntil, now)
	self.nextAttack, self.met[by] = math.min(self.nextAttack, now + 0.15), math.min(self.met[by] or math.huge, now + 0.15)
	local temper, roll = self.temper, self.rng:NextNumber()
	local fresh = Defence.fresh(self)
	local action = self.fighter.machine.action
	local guarding = action ~= nil and action.kind == "Guard"
	-- What it has seen often it meets more surely; when it was sure of another blow it is likelier to be caught out.
	local guard, wrong, instead = temper.guard, self.archetype.guardError, nil :: string?
	if self.memory then
		local blow = Adaptation.blow(seen) or ""
		local known = Adaptation.expects(self.memory, by, "Blow", blow, now)
		local likely, sure = Adaptation.likely(self.memory, by, "Blow", now)
		guard, wrong = Adaptation.towards(guard, known), wrong * (1 - known)
		if likely and likely ~= blow then
			wrong, instead = Adaptation.towards(wrong, sure * CAUGHT), (Adaptation.guard(likely))
		end
	end
	-- What no guard stops is got out of, sideways, by everybody who can; whoever only walks on walks on.
	local own = Body.guards(self)
	if own and turns(self, own, seen, with, swing, remaining, now) then
		self.pressed, self.pressedAt, self.lastBlow = Mind.pressure(self, now) + 1, now, seen.move
		return
	end
	local special = swing.ultimate ~= nil or seen.grown > 1
	if special then
		if fresh and roll < (if self.archetype.relentless then 0 else math.max(temper.roll, SPECIAL)) then
			self.rollAt, self.rollFrom, self.rollAside = now + math.max(remaining + ARRIVES * swing.active - EVADED, 0), by, true
		else
			self.retreatUntil = now + math.max(remaining, 0) + 0.3
		end
		return
	end
	-- somebody who strikes and strikes, and always the same way, is known within three blows
	local insight = self.archetype.insight * math.clamp((Mind.pressure(self, now) - 1) / 1.5, 0, 1)
	guard = Adaptation.towards(guard, if self.temper.roll > guard then 0 else insight)
	local dodge = Adaptation.towards(temper.roll, if temper.roll > guard then insight else 0)
	if self.lastBlow == seen.move then
		wrong *= 1 - insight
	end
	local over = now + math.max(remaining, 0) + swing.active -- from then on whoever has struck at nothing is open
	self.pressed, self.pressedAt, self.lastBlow = Mind.pressure(self, now) + 1, now, seen.move
	-- where a step is enough nobody rolls: it costs no breath, and it is back in time
	local step = clearance(self, seen, swing, remaining) > 0
	-- what gets past a shield catches it out until it has seen that a few times; then it steps back, and strikes into the gap
	local past = own ~= nil and (guarding or roll < guard) and gets(own, seen, with, swing)
	local taught = if past then learnt(self, now) else 0
	if past then
		self.gaps, self.gapsAt = self.gaps * 0.5 ^ ((now - self.gapsAt) / FORGETS) + 1, now
	end
	if past and self.rng:NextNumber() < taught then
		if guarding then
			self.io.request({ kind = "GuardDown" })
		end
		self.guardAt, self.retreatUntil = nil, over
		if self.rng:NextNumber() < temper.punish then
			self.punishUntil, self.nextAttack, self.breathUntil, self.stillUntil = over + 0.6, over, now, now
		end
	elseif own and (guarding or roll < guard) then
		self.guardLine, self.guardPitch = lineFor(self, own, seen, wrong, instead)
		local wait = Mind.draw(self.rng, self.archetype.guardDelay)
		if self.rng:NextNumber() < (self.archetype.parry or 0) then
			wait = math.max(wait, remaining + ARRIVES * swing.active - turning(own))
		end
		self.guardAt = if self.guardLine then now + wait else nil
		if self.guardAt and not CombatState.holds(own, with, swing) and CombatState.holds(own, with, swing, true)
			and remaining + swing.active - wait < (own.guard :: Weapons.Guard).parryWindow then
			self.guardAt = nil -- a shield turns no heavy blow away by luck, without having shown it
		end
	elseif fresh and not step and roll < guard + dodge then
		self.rollAt, self.rollFrom = now + math.max(remaining + ARRIVES * swing.active - EVADED, 0), by
	elseif roll < guard + (if fresh or step then dodge else 0) + temper.backstep then
		-- a step out of reach, and a blow into what they leave open
		self.retreatUntil = over
		if self.rng:NextNumber() < Adaptation.towards(temper.punish, insight) then
			self.punishUntil, self.nextAttack, self.breathUntil, self.stillUntil = over + 0.6, over, now, now
		end
	end
end

-- Out of the blow of `rollFrom`: past them into their back, aside, or away.
local function rollNow(self: Mind.Mind, now: number)
	local by = self.rollFrom
	self.rollAt, self.rollFrom = nil, nil
	local track = by and self.tracks[by]
	local known = track and Perception.known(track, now, self.reaction)
	if not known then
		return
	end
	local frame, rng = self.fighter.character.now.frame, self.rng
	local to = (known.position - frame.Position) * Mind.FLAT
	if to.Magnitude < 1e-3 then
		return
	end
	local direction = to.Unit
	local across = Vector3.new(-direction.Z, 0, direction.X) * self.side
	local way = rng:NextNumber()
	-- into their back only if they are still busy with this blow when it is on its feet again and strikes
	local weapon = self.fighter.character.now.weapon
	local strikes = if weapon then self.archetype.strikes[weapon] else nil
	local windup = if strikes then CombatState.windup(Weapons.get(weapon :: string), Weapons.get(weapon :: string).moves[strikes[1].move], false, self.archetype.tempo, self.archetype.tells) else 0
	local theirs = known.weapon and Weapons.get(known.weapon)
	local busy = known.over + (if theirs then theirs.moves[theirs.openers[1]].startup else 0) > now + Locomotion.ROLL.time + windup
	local past = if self.rollAside or not busy then 0 else self.archetype.past or 0
	way = if self.rollAside then 0 else way
	self.rollAside = false
	local gone = way >= past + (1 - past) * 0.6 -- too far off to make anything of it
	local wish = if way < past then direction + across * 0.5 elseif way < past + (1 - past) * 0.6 then across - direction * 0.3 else -direction
	if self.io.request({ kind = "Roll", yaw = Locomotion.bearing(Locomotion.yawOf(frame.LookVector, 0), wish.Unit) }) then
		-- on its feet again it goes for whoever has just struck at nothing
		self.guardAt = nil
		self.nextAttack = now + Locomotion.ROLL.time
		if not gone and busy and rng:NextNumber() < self.temper.punish then
			self.punishUntil = now + Locomotion.ROLL.time + 0.5
		end
	end
end

-- Takes its guard where it can be seen, for a while.
function Defence.show(self: Mind.Mind, view: Mind.View, now: number, time: number)
	local own = Body.guards(self)
	if own and own.guard and self.io.request({ kind = "GuardUp", move = own.guard.default, pitch = -0.1 }) then
		self.guardSince, self.wardUntil = now, now + time
	end
end

-- Now and then, as soon as a blow of the other is over, it raises its shield high, for everybody to see, and waits for a slow one
-- to turn away. Whoever strikes low and quickly instead finds it open.
local function set(self: Mind.Mind, view: Mind.View, own: Weapons.Weapon, now: number): boolean
	local often, seen = self.archetype.sets, view.seen
	local theirs = if seen.action == "Attack" then Weapons.all[seen.actionWeapon or ""] else nil
	local move = theirs and theirs.moves[seen.move or ""]
	if not often or not theirs or not move or seen.actionId == self.setFor or seen.t + now - seen.at < seen.startup + move.active then
		return false
	end
	self.setFor = seen.actionId
	if now < self.setAt or not Tactics.telegraphs(own, theirs) or self.rng:NextNumber() >= often
		or not self.io.request({ kind = "GuardUp", move = "High", pitch = HIGH }) then
		return false
	end
	self.setUntil = now + Mind.draw(self.rng, SETS)
	self.guardSince, self.wardUntil, self.wardAt = now, self.setUntil, self.setUntil + self.rng:NextNumber(0.4, 1)
	return true
end

-- Takes a guard against somebody who is about to strike: the line they are known for, else a guess at what their weapon
-- can do from here. The blade moves over to the right line if it sees the blow in time.
function Defence.brace(self: Mind.Mind, view: Mind.View, now: number): boolean
	local own = Body.guards(self)
	if not own or not own.guard or not view.seen.weapon then
		return false
	end
	local guard = own.guard :: Weapons.Guard
	local openers = Weapons.get(view.seen.weapon :: string).openers
	local hand = if self.fighter.character.now.hand == "LeftArm" then -1 else 1
	local line = Weapons.guardAgainst(own, openers[self.rng:NextInteger(1, #openers)], view.seen.side, hand) or guard.default
	local pitch = -0.12
	local likely, sure = Adaptation.likely(self.memory, view.target, "Blow", now)
	if likely then
		local side, height = waitingFor(guard, likely)
		if side and self.rng:NextNumber() < sure * 1.5 then
			line, pitch = side, height
		end
	end
	if not self.io.request({ kind = "GuardUp", move = line, pitch = pitch }) then
		return false
	end
	self.guardSince, self.wardUntil = now, now + self.rng:NextNumber(0.45, 0.8)
	return true
end

-- Every step: a swing that has just stopped on its own guard is felt in the hands, no reflex between.
function Defence.feel(self: Mind.Mind, now: number)
	local action = self.fighter.machine.action
	if not action or action.kind ~= "Guard" then
		return
	end
	for other, track in self.tracks do
		local theirs = other.character.now.action
		if not theirs or theirs.kind == "Guard" or theirs.kind == "Roll" then
			continue
		end
		local parried = theirs.kind == "Stagger" and theirs.move == "Parried"
		local key = `{other.id}:{theirs.id}`
		if parried and self.archetype.sets and self.held ~= key then
			self.setAt = now + Mind.draw(self.rng, AFTER)
		end
		if (parried or theirs.stopAt) and self.held ~= key and self.judged[other] and other.character.now.actionT < 0.25 + (theirs.stopAt or 0) then
			local apart = (other.character.now.frame.Position - self.fighter.character.now.frame.Position) * Mind.FLAT
			if apart.Magnitude > 9 then
				continue
			end
			self.held, track.felt = key, Perception.look(other, now)
			-- the same blow may bounce off once; the second time it is answered
			self.bounced = if self.bouncedOff == theirs.move and now - self.bouncedAt < AGAIN then self.bounced + 1 else 1
			self.bouncedOff, self.bouncedAt = theirs.move, now
			local answer = Adaptation.towards(self.temper.punish, if self.bounced >= 2 then self.archetype.insight else 0)
			if self.rng:NextNumber() < (if parried then Adaptation.towards(answer, 0.5) else answer) then
				self.punishUntil, self.counterUntil, self.nextAttack, self.breathUntil = now + 0.7, now + 0.6, now, now
			end
		end
	end
end

-- Every step: rolls, or raises the guard that was decided on, when its moment comes.
function Defence.raise(self: Mind.Mind, now: number)
	if self.rollAt and now >= self.rollAt then
		rollNow(self, now)
	end
	local at = self.guardAt
	if not at or now < at then
		return
	end
	self.guardAt = nil
	local action = self.fighter.machine.action
	if action and action.kind ~= "Guard" then
		return
	end
	if self.anew and action and not action.releasedAt then
		self.io.request({ kind = "GuardDown" })
	end
	self.anew = false
	-- a guard covers only its own height, so the same line at another aim is moved too
	if action and action.move == self.guardLine and math.abs(action.pitch - self.guardPitch) <= 0.02 and not action.releasedAt then
		return
	end
	if self.io.request({ kind = "GuardUp", move = self.guardLine, pitch = self.guardPitch }) and not action then
		self.guardSince = now
	end
end

local function watch(self: Mind.Mind): number
	return Personalities.all[self.personality].watch or 1
end

-- While the guard is up: holds it as long as something may come, then lets go, perhaps to strike back.
function Defence.hold(self: Mind.Mind, view: Mind.View, now: number)
	local temper = self.temper
	local action = self.fighter.machine.action
	-- neither at the distance where the tip of a blade gets round a guard, nor chest to chest
	local off = view.distance - GUARDED
	self.state = "Guard"
	if off >= 2.5 then
		self.move = Vector3.new(-view.direction.Z, 0, view.direction.X) * self.side * temper.circle -- circles behind it
	else
		self.move = if math.abs(off) > 0.4 then view.direction * (math.clamp(off, -1, 1) * temper.walk) else Vector3.zero
	end
	local own = Body.guards(self)
	if own and not action.releasedAt and set(self, view, own, now) then
		return
	end
	-- against somebody who strikes and strikes it stays up for the next one, if it has seen through that
	local theirs = view.seen.weapon and select(2, Weapons.reach(Weapons.get(view.seen.weapon), 2.5)) or 0
	local hold = GUARD_HOLD + (if view.distance < theirs then self.archetype.insight * PRESSED * math.min(Mind.pressure(self, now), 1) else 0)
	local enough = now >= self.wardUntil or (now >= self.setUntil and Mind.overdue(self, view.target, now, 0)) -- nobody hides behind it for ever
	if not action.releasedAt and ((enough and now - self.threatAt > hold) or now - self.guardSince > GUARD_MOST * watch(self)) then
		if self.io.request({ kind = "GuardDown" }) and self.rng:NextNumber() < temper.punish then
			self.punishUntil = now + 0.8
			self.nextAttack = now
			self.wardAt = now + 1.5
		end
	end
end

-- Guards while it stands where a blow could come at any moment, with gaps in between that can be read and used.
function Defence.ward(self: Mind.Mind, view: Mind.View, now: number): boolean
	local own = Body.guards(self)
	if not own or not own.guard or not view.seen.weapon then
		return false
	elseif set(self, view, own, now) then
		return true
	elseif now < self.wardAt then
		return false
	end
	local theirs = Weapons.get(view.seen.weapon)
	local _, far = Weapons.reach(theirs, 2.5)
	if view.distance > far + 1.5 then
		return false
	end
	local guard = own.guard :: Weapons.Guard
	local line, pitch, ward = guard.default, -0.1, self.temper.ward -- where most blows are aimed
	local pause = self.rng:NextNumber(0.4, 1) / math.max(ward, 0.15)
	if self.memory then
		-- it waits for the blow it knows, where it knows it to come
		local likely, sure = Adaptation.likely(self.memory, view.target, "Blow", now)
		if likely then
			local side, height = waitingFor(guard, likely)
			if side and self.rng:NextNumber() < sure * 1.5 then
				line, pitch = side, height
			end
			ward, pause = Adaptation.towards(ward, sure), pause * (1 - sure)
		end
	end
	self.wardAt = now + pause
	if self.rng:NextNumber() >= ward then
		return false
	end
	self.wardUntil = now + self.rng:NextNumber(0.6, 1.4) * watch(self)
	self.wardAt = self.wardUntil + pause
	if self.io.request({ kind = "GuardUp", move = line, pitch = pitch }) then
		self.guardSince = now
		return true
	end
	return false
end

return Defence
