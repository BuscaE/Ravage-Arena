--!strict
-- Somebody is coming in. A blow at arm's length is quicker than any reflex, so what is done about it is decided while they
-- are still on their way: strike into the rush, take a guard, step out, or be caught out. Each is judged once per approach
-- and shows before it matters, so that somebody who stops short, or comes from the side, has beaten it.

local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local Defence = require(script.Parent.Defence)
local Mind = require(script.Parent.Mind)
local Offence = require(script.Parent.Offence)
local Tactics = require(script.Parent.Tactics)

local Approach = {}

local COMING = 3 -- studs/s towards it from which somebody is on their way in
local AGAIN = 1.4 -- seconds until the next approach is judged
local TIME = 0.42 -- until they can strike: later there is no time for an answer, earlier no need for one

-- Is there a blow that would come round just as they arrive, and before the quickest of theirs? A steady body does not ask
-- who is first.
local function timely(self: Mind.Mind, view: Mind.View, coming: number, now: number): boolean
	local lead = if self.fighter.steady >= 1 then math.huge else Offence.lead(view, now)
	local finishing = Tactics.finishable(view.seen)
	for _, s in self.archetype.strikes[view.weapon :: string] or {} do
		local windup = Offence.windup(self, view.weapon :: string, s.move)
		local arrival = view.distance - coming * (windup + 0.06)
		if windup <= lead and not s.wild and (finishing or not s.finish) and arrival >= s.near - 0.4 and arrival <= s.far then
			return true
		end
	end
	return false
end

-- True when it has taken a guard.
function Approach.read(self: Mind.Mind, view: Mind.View, now: number): boolean
	local seen, distance, temper = view.seen, view.distance, self.temper
	local coming = -seen.velocity:Dot(view.direction)
	if coming < COMING or not seen.weapon or seen.action == "Attack" or seen.action == "Stagger" then
		return false
	end
	if view.weapon and now >= self.meetAt and (self.charging or Mind.sized(self, view.target, now)) and timely(self, view, coming, now) then
		self.meetAt = now + AGAIN
		if self.rng:NextNumber() < temper.meet then
			self.punishUntil, self.nextAttack, self.counterUntil = now + 0.5, now, now + 0.4
			self.braceAt = now + 0.5 -- one answer is enough
			return false
		end
	end
	local _, theirs = Weapons.reach(Weapons.get(seen.weapon), 2.5)
	local time = (distance - theirs) / coming
	if now < self.braceAt or time > TIME or distance < theirs - 2 then
		return false
	end
	self.braceAt = now + AGAIN
	local roll = self.rng:NextNumber()
	if roll < temper.brace then
		return Defence.brace(self, view, now)
	elseif roll < temper.brace + temper.backstep then
		self.retreatUntil = now + self.rng:NextNumber(0.35, 0.6)
	elseif roll < temper.brace + temper.backstep + temper.roll and Defence.fresh(self) then
		-- lets them come, and is somewhere else when they arrive
		self.rollAt, self.rollFrom = now + math.max(time, 0), view.target
	end
	return false
end

return Approach
