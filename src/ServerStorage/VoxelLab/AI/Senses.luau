--!strict
-- What reaches an opponent: whom it sees and hears (Perception), blows on its own body, and swings as they start.

local Adaptation = require(script.Parent.Adaptation)
local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Tactics = require(script.Parent.Tactics)

local Senses = {}

local SET = 0.6 -- how surely it expects a slow blow while it holds its shield high for one
local EARLY = 0.6 -- share of the reflex time that a certain expectation would save

function Senses.observe(self: Mind.Mind, now: number)
	local a = self.archetype
	if now >= self.reactionAt then
		self.reactionAt = now + self.rng:NextNumber(1, 3)
		self.reaction = Mind.draw(self.rng, a.reaction)
	end
	Perception.observe(self.tracks, self.fighter, self.io.targets(), self.heading, {
		sight = a.sight, fov = a.fov, hearing = a.hearing, memory = a.memory, visible = self.io.visible,
	}, now)
end

-- Being struck is felt at once; who did it is a guess from what was noticed before.
function Senses.feel(self: Mind.Mind, now: number)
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
	self.respiteUntil = 0 -- whoever strikes on after losing a limb has had their respite
	-- the more often somebody strikes, the surer the answer
	local rage = self.archetype.rage
	rage += (if rage > 0 then 1 - rage else 0) * math.clamp((Mind.pressure(self, now) - 1) / 1.5, 0, 1)
	if self.rng:NextNumber() < rage then
		-- struck: whoever stays to do it again gets the answer
		self.nextAttack, self.breathUntil, self.stillUntil = now, now, now
		self.punishUntil = now + 1
	elseif self.rng:NextNumber() < self.temper.flinch then
		self.retreatUntil = now + Mind.draw(self.rng, self.temper.shaken)
	end
end

-- Every step: the start of a swing by somebody in sight is noticed at once and understood a reflex later. Waiting for
-- the next decision would add more than a windup has to spare.
function Senses.notice(self: Mind.Mind, now: number, understood: (by: any, seen: Perception.Seen) -> ())
	for other, track in self.tracks do
		local action = other.character.now.action
		if track.visible and action and action.kind == "Attack" then
			local key = `{action.id}:{action.move}`
			if self.judged[other] ~= key then
				self.judged[other] = key
				local seen = Perception.look(other, now)
				-- a blow it was waiting for is read sooner
				local expected = if self.memory then Adaptation.expects(self.memory, other, "Blow", Adaptation.blow(seen) or "", now) else 0
				if Mind.set(self, now) and Tactics.slow(seen) then
					expected = math.max(expected, SET)
				end
				table.insert(self.noticed, { by = other, seen = seen, due = now + Mind.draw(self.rng, self.archetype.reflex) * (1 - EARLY * expected) })
			end
		end
	end
	for i = #self.noticed, 1, -1 do
		local n = self.noticed[i]
		if now >= n.due then
			table.remove(self.noticed, i)
			understood(n.by, n.seen)
			if self.memory then
				Adaptation.watched(self.memory, n.by, n.seen, now)
			end
		end
	end
end

return Senses
