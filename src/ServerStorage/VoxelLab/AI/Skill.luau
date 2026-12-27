--!strict
-- How good one opponent is at being what it is. The archetypes are written, and balanced, for an average hand: 0.5. Skill
-- changes what somebody sees, how soon and how surely they answer, how long they rest and how often they blunder. It never
-- changes a body, the damage of a blow or how long a blow is announced: whoever is beaten by a master could see it coming.

local Adaptation = require(script.Parent.Adaptation)
local Archetypes = require(script.Parent.Archetypes)

export type Range = { number }

local Skill = {}

Skill.AVERAGE = 0.5
local QUICKEST = 0.17 -- seconds; no eye is quicker, however good

-- What a value is multiplied by with no skill at all and with all of it; at AVERAGE it is what it was.
local TIMES: { [string]: { number } } = {
	reaction = { 1.45, 0.82 }, reflex = { 1.45, 0.85 }, guardDelay = { 2.5, 0.5 }, guardError = { 2, 0.4 },
	whiff = { 2, 0.75 }, recover = { 2, 0.75 }, respite = { 1.5, 0.7 }, turnRate = { 0.8, 1.15 }, memory = { 0.7, 1.3 },
}
local TEMPER: { [string]: { number } } = {
	cooldown = { 2.6, 0.7 }, patience = { 1.5, 0.8 }, greet = { 1.4, 0.75 }, shaken = { 1.5, 0.7 },
	aggression = { 0.4, 1.3 }, mistake = { 1, 0.4 }, heavy = { 0.2, 1.4 },
}
local BLUNDERS = 0.96 -- share of its blows that somebody without any skill misjudges, whatever it is
local LONGEST = { 4.2, 3 } -- seconds for which it does nothing of its own accord while nobody else is there: a beginner takes longer
local SETS = { 0, 5 } -- how often it turns a slow blow away on purpose: that is what a master is known by
local WATCHES = 5 -- seconds for which even a beginner looks on at most after somebody has lost a limb
local LASTS = 1.5 -- the more, the longer that stays so while skill grows
local FINISHES = 0.15 -- share of the chances to finish somebody that is used without any skill
-- Chances to do the right thing: without skill this share of them is left, with all of it they are raised to this power.
local LEAST, POWER = 0.3, 0.6
local RIGHT = { "guard", "ward", "brace", "backstep", "roll", "meet", "punish", "wary", "probe" }
local FLOURISH = { "chain", "feint" }
-- From this skill on it remembers what its targets do.
local LEARNS, SHARPEST = 0.65, 0.7

local function between(range: { number }, skill: number): number
	return if skill < Skill.AVERAGE then range[1] + (1 - range[1]) * skill / Skill.AVERAGE
		else 1 + (range[2] - 1) * (skill - Skill.AVERAGE) / (1 - Skill.AVERAGE)
end

local function likelier(chance: number, skill: number): number
	if skill < Skill.AVERAGE then
		return chance * (LEAST + (1 - LEAST) * skill / Skill.AVERAGE)
	end
	return chance ^ (1 + (POWER - 1) * (skill - Skill.AVERAGE) / (1 - Skill.AVERAGE))
end

local function shift(of: { [string]: any }, by: { [string]: { number } }, skill: number)
	for key, range in by do
		local value, factor = of[key], between(range, skill)
		of[key] = if type(value) == "table" then { value[1] * factor, value[2] * factor } else value * factor
	end
end

-- The archetype as somebody of this skill plays it. elite: a master of its kind, who learns what others do whatever its
-- skill, turns blows away, and knows the ultimate of its weapon.
function Skill.at(archetype: Archetypes.Archetype, skill: number, elite: boolean?): Archetypes.Archetype
	local s = math.clamp(skill, 0, 1)
	if s == Skill.AVERAGE and not elite then
		return archetype
	end
	local a: any = table.clone(archetype)
	shift(a, TIMES, s)
	for _, key in { "reaction", "reflex" } do
		a[key] = { math.max(a[key][1], QUICKEST), math.max(a[key][2], QUICKEST) }
	end
	a.guardError = math.min(a.guardError, 0.75)
	a.insight = if s < Skill.AVERAGE then a.insight * s / Skill.AVERAGE else likelier(a.insight, s)
	a.care = if a.care then (if s < Skill.AVERAGE then a.care * s / Skill.AVERAGE else likelier(a.care, s)) else nil
	a.rage = likelier(a.rage, s)
	a.longest = LONGEST[1] + (LONGEST[2] - LONGEST[1]) * s
	a.respite = { math.min(a.respite[1], WATCHES), math.min(a.respite[2], WATCHES) }
	a.kills = math.min(FINISHES + (1 - FINISHES) * s / Skill.AVERAGE, 1)
	a.sets = if a.sets then a.sets * between(SETS, s) else nil
	for move, least in a.from or {} do
		if s < least then
			a[move] = nil
		end
	end
	if a.rush then
		a.rush = table.clone(a.rush)
		a.rush.wits = likelier(a.rush.wits, s)
	end
	local temper: any = table.clone(a.temper)
	shift(temper, TEMPER, s)
	temper.mistake += math.max(BLUNDERS - temper.mistake, 0) * (1 - math.min(s / Skill.AVERAGE, 1) ^ LASTS)
	for _, list in { RIGHT, FLOURISH } do
		for _, key in list do
			temper[key] = likelier(temper[key], s)
		end
	end
	a.temper = temper
	local strength = math.clamp((s - LEARNS) / (1 - LEARNS), 0, 1) * SHARPEST
	if elite then
		strength = math.max(strength, SHARPEST)
		a.master = true
		a.parry = math.max(a.parry or 0, 0.35)
	end
	if strength > 0 and not a.adapts then
		a.adapts = { strength = strength } :: Adaptation.Options
	end
	return a
end

return Skill
