--!strict
-- Answers to what comes: which guard, when to raise it and when to let it go, or a step out of the way.

local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Tactics = require(script.Parent.Tactics)

local Defence = {}

local GUARD_HOLD = 0.3 -- keeps a guard up this long after the last threat
local GUARD_MOST = 1.8

local function lineFor(self: Mind.Mind, weapon: string, seen: Perception.Seen): string?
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
function Defence.answer(self: Mind.Mind, seen: Perception.Seen, weapon: string?, now: number)
	local here = self.fighter.character.now.frame.Position
	local remaining = Tactics.threat(seen, here, now)
	if not remaining then
		return
	end
	self.threatAt = now + math.max(remaining, 0) -- the guard stays up past the moment the blow is due
	self.nextAttack = math.min(self.nextAttack, now + 0.15) -- it has been attacked: no more sizing up
	local temper, roll = self.temper, self.rng:NextNumber()
	local action = self.fighter.machine.action
	local guarding = action ~= nil and action.kind == "Guard"
	if weapon and (guarding or roll < temper.guard) then
		self.guardLine = lineFor(self, weapon, seen)
		self.guardPitch = seen.pitch
		self.guardAt = if self.guardLine then now + Mind.draw(self.rng, self.archetype.guardDelay) else nil
	elseif roll < temper.guard + temper.backstep then
		self.retreatUntil = now + math.max(remaining, 0) + 0.3
	end
end

-- Every step: raises the guard that was decided on when its moment comes.
function Defence.raise(self: Mind.Mind, now: number)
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

-- While the guard is up: holds it as long as something may come, then lets go, perhaps to strike back.
function Defence.hold(self: Mind.Mind, view: Mind.View, now: number)
	local temper = self.temper
	local action = self.fighter.machine.action
	self.state, self.move = "Guard", if view.distance > view.reach - 0.5 then view.direction * temper.walk else Vector3.zero
	if not action.releasedAt and ((now >= self.wardUntil and now - self.threatAt > GUARD_HOLD) or now - self.guardSince > GUARD_MOST) then
		if self.io.request({ kind = "GuardDown" }) and self.rng:NextNumber() < temper.punish then
			self.punishUntil = now + 0.8
			self.nextAttack = now
			self.wardAt = now + 1.5
		end
	end
end

-- Guards on the way in, before there is anything to react to.
function Defence.ward(self: Mind.Mind, view: Mind.View, now: number): boolean
	local own = view.weapon and Weapons.get(view.weapon)
	if not own or not own.guard or not view.seen.weapon or now < self.wardAt then
		return false
	end
	local theirs = Weapons.get(view.seen.weapon)
	local _, far = Weapons.reach(theirs, 2.5)
	if view.distance > far + 1.5 then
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

return Defence
