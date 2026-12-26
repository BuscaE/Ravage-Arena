--!strict
-- Whom to fight, and how that one stands to it at this moment.

local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Tactics = require(script.Parent.Tactics)

local Targeting = {}

local FLAT = Mind.FLAT

function Targeting.choose(self: Mind.Mind, now: number): (any?, Perception.Seen?)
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

function Targeting.view(self: Mind.Mind, target: any, seen: Perception.Seen, weapon: string?): Mind.View
	local fighter = self.fighter
	local here = fighter.character.now.frame.Position
	local body = Tactics.body(fighter)
	local lead = seen.velocity * FLAT * math.min(self.reaction, 0.3) * 0.7
	local to = (seen.position + lead - here) * FLAT
	local distance = to.Magnitude
	local direction = if distance > 1e-3 then to / distance else self.heading
	-- a blow takes time to arrive: it is laid on where a moving body will be by then, not where it was seen
	local ahead = (seen.position + seen.velocity * FLAT * 0.5 * (self.reaction + (if self.archetype.tempo > 1.4 then 0.45 else 0.65)) - here) * FLAT
	local radius = Tactics.body(target).radius - 0.5
	return {
		target = target, seen = seen, here = here, direction = direction, distance = distance,
		mark = if ahead.Magnitude > 1 then ahead.Unit else direction,
		weapon = weapon, reach = Tactics.reach(body, weapon) + radius,
		-- legs keep two bodies 2.2 apart, so a kick is always worth trying from just beyond that
		kickReach = math.max(Tactics.reach(body, "Kick") + radius, 2.4),
		hopping = fighter.status.locomotion == "Hop", whole = seen.arms + seen.legs, hip = body.hip, shoulder = body.shoulder,
	}
end

return Targeting
