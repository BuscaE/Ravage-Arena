--!strict
-- What an opponent has learned about somebody by watching them: which blows they use and how high, how they open, and how
-- they answer when struck at. It is told only what its senses have let through, never a request or a state machine.
--
-- Every sighting counts 1 and fades with a half life. What is read is not the share itself but the *expectation*: how far
-- a habit stands out from somebody who does everything equally often, discounted while there are few sightings, and never
-- above CAP. So one blow teaches almost nothing, a habit is learned within half a dozen, varying keeps every expectation
-- near 0, and changing the habit is forgotten within seconds, during which the old expectation is a mistake to exploit.

local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local Perception = require(script.Parent.Perception)

export type Options = {
	strength: number?, -- 0..1, share of the full effect
	halfLife: number?, -- seconds
	cap: number?, -- no expectation gets above this, so no choice shifts further
}
export type Topic = "Blow" | "Opening" | "Weight" | "Answer"
export type Answer = "Guard" | "Roll" | "Away" | "Trade" | "Stand"
type Book = { [string]: { at: number, seen: { [string]: number } } } -- topic -> what was seen, as counts at a time
export type Memory = {
	strength: number, halfLife: number, cap: number,
	of: { [any]: Book }, swung: { [any]: number }, -- by fighter: what is known, and when they last started a blow
}

local Adaptation = {}

local HALF_LIFE, CAP = 22, 0.65
local FEW = 3 -- so many sightings are believed half
-- With how many different things a topic is filled by somebody who has no habits.
local CHOICES: { [string]: number } = { Blow = 4, Opening = 4, Weight = 2, Answer = 3 }
local PAUSE = 2.5 -- a blow after so many seconds without one opens an exchange
local LOW, HIGH = -0.28, 0.02 -- pitch below which a blow is low, above which it is high

function Adaptation.new(options: Options?): Memory
	local o: Options = options or {}
	return { strength = o.strength or 1, halfLife = o.halfLife or HALF_LIFE, cap = o.cap or CAP, of = {}, swung = {} }
end

-- The guard that meets a blow of that name: the side, and the height to hold it at.
local HEIGHTS: { [string]: number } = { Low = -0.42, Middle = -0.14, High = 0.12 }
function Adaptation.guard(blow: string): (string, number)
	local parts = string.split(blow, "/")
	return parts[1], HEIGHTS[parts[2]] or 0
end

-- A blow as the one it comes at sees it: the side it comes from and how high.
function Adaptation.blow(seen: Perception.Seen): (string?, string)
	local weapon = Weapons.all[seen.actionWeapon or ""]
	local move = seen.move
	if not weapon or not move then
		return nil, "Light"
	end
	-- any guard tells the side a move comes from; the longsword knows them all
	local side = Weapons.guardAgainst(Weapons.get("Longsword"), move, seen.side) or move
	local height = if seen.pitch < LOW then "Low" elseif seen.pitch > HIGH then "High" else "Middle"
	return `{side}/{height}`, if weapon.slots and weapon.slots.Heavy == move then "Heavy" else "Light"
end

local function fade(memory: Memory, page: { at: number, seen: { [string]: number } }, now: number)
	local left = 0.5 ^ (math.max(now - page.at, 0) / memory.halfLife)
	page.at = now
	for key, count in page.seen do
		page.seen[key] = if count * left < 0.02 then nil else count * left
	end
end

function Adaptation.learn(memory: Memory, of: any, topic: Topic, what: string, now: number)
	local book = memory.of[of] or {}
	memory.of[of] = book
	local page = book[topic] or { at = now, seen = {} }
	book[topic] = page
	fade(memory, page, now)
	page.seen[what] = (page.seen[what] or 0) + 1
end

-- Saw somebody start a blow.
function Adaptation.watched(memory: Memory, of: any, seen: Perception.Seen, now: number)
	local blow, weight = Adaptation.blow(seen)
	if not blow then
		return
	end
	Adaptation.learn(memory, of, "Blow", blow, now)
	Adaptation.learn(memory, of, "Weight", weight, now)
	if now - (memory.swung[of] or -math.huge) > PAUSE then
		Adaptation.learn(memory, of, "Opening", blow, now)
	end
	memory.swung[of] = now
end

-- 0 = no idea, or no more than chance .. cap * strength = as sure as it gets.
function Adaptation.expects(memory: Memory?, of: any, topic: Topic, what: string, now: number): number
	local book = memory and memory.of[of]
	local page = book and book[topic]
	if not memory or not page then
		return 0
	end
	fade(memory, page, now)
	local total = 0
	for _, count in page.seen do
		total += count
	end
	local count = page.seen[what] or 0
	if total <= 0 then
		return 0
	end
	local even = 1 / CHOICES[topic]
	local habit = math.max((count / total - even) / (1 - even), 0)
	return memory.strength * memory.cap * habit * (total / (total + FEW))
end

-- What it expects most in a topic, and how much.
function Adaptation.likely(memory: Memory?, of: any, topic: Topic, now: number): (string?, number)
	local book = memory and memory.of[of]
	local page = book and book[topic]
	local best: string?, most = nil :: string?, 0
	if page then
		for what in page.seen do
			local e = Adaptation.expects(memory, of, topic, what, now)
			if e > most then
				best, most = what, e
			end
		end
	end
	return best, most
end

function Adaptation.forget(memory: Memory, living: { [any]: boolean })
	for _, map in { memory.of, memory.swung } :: { { [any]: any } } do
		for fighter in map do
			if not living[fighter] then
				map[fighter] = nil
			end
		end
	end
end

-- A chance moved towards certainty by an expectation.
function Adaptation.towards(chance: number, expectation: number): number
	return chance + (1 - chance) * expectation
end

return Adaptation
