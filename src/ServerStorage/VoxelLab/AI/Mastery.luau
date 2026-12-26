--!strict
-- What only somebody does who has mastered more than one weapon: uses an ultimate once it is earned, draws the weapon that
-- suits the other best, and shows that they have been read. Everything here can be seen by the other before it matters.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Vitals = require(Core.Vitals)
local Weapons = require(Core.Weapons)
local Adaptation = require(script.Parent.Adaptation)
local Mind = require(script.Parent.Mind)
local Offence = require(script.Parent.Offence)

local Mastery = {}

-- From which gap an ultimate is worth its meter: near, far, and the pitch it is aimed at. The wave flies far, the dash
-- goes through whoever is a few steps away, and the grown hammer has to be raised where the other cannot break it.
local USE: { [string]: { near: number, far: number, pitch: number } } = {
	AirSlash = { near = 7, far = 20, pitch = -0.1 },
	FlashDash = { near = 5.5, far = 9, pitch = -0.1 },
	Titan = { near = 7, far = 16, pitch = 0 },
}
local SURE = 0.38 -- an expectation from which it has read somebody
local NOD = 0.45 -- seconds it holds up the blade to show it
local THINK_OVER = { 5, 9 } -- seconds between two thoughts about another weapon
local ROOM = 3.5 -- studs beyond the other's reach at which it changes weapons

-- True when it has begun its ultimate.
function Mastery.unleash(self: Mind.Mind, view: Mind.View, now: number): boolean
	local weapon = view.weapon
	local move = weapon and Weapons.get(weapon).ultimate
	local use = move and USE[move]
	if not weapon or not move or not use or not Vitals.full(self.fighter.vitals, weapon) then
		return false
	end
	local seen = view.seen
	-- not into a roll that would carry them out of it, and not into a blow that would break it
	if view.distance < use.near or view.distance > use.far or seen.action == "Roll" or seen.action == "Attack" or not self.tracks[view.target].visible
		or self.heading:Dot(view.direction) < 0.95 then
		return false
	end
	if self.io.request({ kind = "Attack", move = move, pitch = use.pitch }) then
		self.state, self.intent = "Attack", nil
		return true
	end
	return false
end

-- How well a carried weapon suits this fight; 0 is as good as any.
local function suits(self: Mind.Mind, view: Mind.View, weapon: string, now: number): number
	local w = Weapons.get(weapon)
	local heft = w.heft or 0.5
	local memory, target = self.memory, view.target
	local score = if Vitals.full(self.fighter.vitals, weapon) then 2 else 0
	score += (heft - 0.5) * 2 * Adaptation.expects(memory, target, "Answer", "Guard", now) -- weight against a guard
	score += (0.5 - heft) * 2 * Adaptation.expects(memory, target, "Answer", "Roll", now) -- speed against somebody who rolls
	local theirs = view.seen.weapon and Weapons.get(view.seen.weapon)
	if theirs and (theirs.heft or 0.5) > 0.8 then
		score += (0.5 - heft) * 0.8 -- and against somebody slow
	end
	return score
end

-- Draws another of its weapons when that suits better and there is room for it. True when it has begun to.
function Mastery.change(self: Mind.Mind, view: Mind.View, now: number): boolean
	local loadout = self.fighter.loadout
	if now < self.changeAt or not view.weapon or #loadout < 2 then
		return false
	end
	local _, theirs = Weapons.reach(Weapons.get(view.seen.weapon or "Kick"), 2.5)
	if view.distance < theirs + ROOM or view.seen.action == "Attack" then
		return false
	end
	self.changeAt = now + Mind.draw(self.rng, THINK_OVER)
	local best, most = nil :: number?, suits(self, view, view.weapon, now) + 0.25
	for place, weapon in loadout do
		if weapon ~= view.weapon and self.fighter.character:handFor(weapon) then
			local score = suits(self, view, weapon, now) + self.rng:NextNumber(0, 0.3)
			if score > most then
				best, most = place, score
			end
		end
	end
	return best ~= nil and self.io.request({ kind = "Equip", place = best })
end

-- Whoever it has read is told so: it lifts the blade to them once, as soon as nothing of theirs can land meanwhile. Somebody
-- who never lets go of it is told in the pause after their own blow. Time to do something else.
function Mastery.nod(self: Mind.Mind, view: Mind.View, now: number): boolean
	local memory = self.memory
	if not memory or self.nodded[view.target] or not view.weapon then
		return false
	end
	local _, blow = Adaptation.likely(memory, view.target, "Blow", now)
	local _, answer = Adaptation.likely(memory, view.target, "Answer", now)
	local _, theirs = Weapons.reach(Weapons.get(view.seen.weapon or "Kick"), 2.5)
	if math.max(blow, answer) < SURE then
		return false
	elseif Offence.lead(view, now) < NOD then
		if view.seen.action == "Attack" or view.distance >= theirs + 1 then
			return false
		end
		if now >= self.retreatUntil + 2 then
			self.retreatUntil = now + 0.7 -- steps out for it
		end
		return false
	end
	if self.io.request({ kind = "GuardUp", move = "High", pitch = 0.3 }) then
		self.nodded[view.target] = true
		self.guardSince, self.wardUntil = now, now + NOD
		return true
	end
	return false
end

return Mastery
