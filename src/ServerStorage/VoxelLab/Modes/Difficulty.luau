--!strict
-- Easy, Normal, Hard: every number that makes a run easier or harder, and nothing else decides about that. All three get
-- harder with every wave until each of their limits is reached, and from then on (`full`) a little more with every wave, without
-- end and equally fast (BEYOND). What grows is who comes, how many, how good they are and how dangerous the ground is; never
-- what a body withstands or what a blow does.
-- The numbers are set by simulated runs (tools/ai/runs.luau).

export type Rising = (wave: number) -> number
export type Profile = {
	title: string, about: string, -- for the menu
	breath: number, -- seconds of rest before a wave
	rotate: number, -- waves in one arena
	purse: Rising, -- what a wave for one player may cost (Waves.KINDS has the prices)
	skill: Rising, -- how good they are, 0..1 (AI/Skill); below 0 for the first waves: as bad as can be
	great: Rising, -- how good a great opponent is: a scale of its own, whoever is new to the game meets the first one in wave 5
	alone: number, -- up to this wave a great opponent comes alone, however much is left in the purse
	elite: Rising, -- share of masters among them
	together: Rising, -- how many stand at once against one player
	attackers: Rising, -- how many go in at one player at the same time
	danger: Rising, -- of the arena, 0..1; below 0.1 it comes without traps (the first arena of an easy run), from 0.25 on always with some
	unlock: { [string]: number }, -- the first wave in which a kind may come
	tempers: { [string]: { number } }, -- personality -> how often in the first wave, and once skill has reached its most
	-- worked out below:
	full: number, -- the wave in which the last of its limits is reached
	more: Rising, -- how many more than a theme says come one after the other
	greats: Rising, -- chance of a great opponent in the middle of an arena, besides the one that closes it
}

local function rises(first: number, growth: number, most: number): Rising
	return function(wave: number): number
		return math.min(first + growth * (wave - 1), most)
	end
end
-- first, and from the named wave on second
local function turns(first: number, wave: number, second: number): Rising
	return function(now: number): number
		return if now < wave then first else second
	end
end

local Difficulty = {}

Difficulty.ORDER = { "Easy", "Normal", "Hard" }

Difficulty.all = {
	Easy = {
		title = "Easy", about = "Few at a time, long breaths, and a monster every fifth wave. It still gets hard.",
		breath = 14, rotate = 5,
		purse = rises(2, 0.5, 10), skill = rises(-0.12, 0.024, 0.8), great = rises(-0.12, 0.03, 0.8), alone = 10, elite = rises(-0.36, 0.02, 0.3),
		together = rises(1, 0.12, 4), attackers = turns(1, 1, 1), danger = rises(0.05, 0.04, 0.5),
		unlock = { Gladiator = 1, Raider = 2, Assassin = 4, Brute = 6, Sentinel = 7, Executioner = 9, Champion = 12, Ravager = 5, Stalker = 5, Colossus = 10 },
		tempers = { Balanced = { 5, 2 }, Cowardly = { 2, 0.5 }, Defensive = { 2, 1 }, Aggressive = { 0, 1 }, Tactical = { 0, 1 }, Berserker = { 0, 1 } },
	},
	Normal = {
		title = "Normal", about = "The arena as it is meant to be.",
		breath = 10, rotate = 5,
		purse = rises(2, 0.6, 12), skill = rises(-0.05, 0.045, 0.95), great = rises(0.06, 0.035, 0.9), alone = 5, elite = rises(-0.22, 0.02, 0.5),
		together = rises(1.5, 0.2, 5), attackers = turns(1, 1, 1), danger = rises(0.25, 0.035, 0.8),
		unlock = { Gladiator = 1, Raider = 2, Assassin = 3, Brute = 4, Sentinel = 6, Executioner = 8, Champion = 11, Ravager = 5, Stalker = 5, Colossus = 10 },
		tempers = { Balanced = { 5, 1 }, Cowardly = { 1, 0.3 }, Defensive = { 1.5, 1 }, Aggressive = { 0.5, 1.5 }, Tactical = { 0.5, 2 }, Berserker = { 0, 1.5 } },
	},
	Hard = {
		title = "Hard", about = "Better opponents sooner, more of them at once, hardly a breath.",
		breath = 7, rotate = 5,
		purse = rises(2.4, 0.8, 15), skill = rises(0.08, 0.07, 1), great = rises(0.2, 0.045, 1), alone = 5, elite = rises(-0.04, 0.03, 0.7),
		together = rises(2, 0.3, 6), attackers = turns(1, 15, 2), danger = rises(0.3, 0.055, 1),
		unlock = { Gladiator = 1, Raider = 1, Assassin = 3, Brute = 4, Sentinel = 6, Executioner = 7, Champion = 9, Ravager = 5, Stalker = 5, Colossus = 10 },
		tempers = { Balanced = { 3, 0.5 }, Cowardly = { 0, 0 }, Defensive = { 1, 0.7 }, Aggressive = { 2, 2 }, Tactical = { 1, 3 }, Berserker = { 0.5, 2 } },
	},
} :: { [string]: any }

-- What every wave after `full` adds, on every difficulty, and where even that ends. So little that nobody notices it from one
-- wave to the next: ten waves are worth two opponents' price, one more who comes, and a third great one in every other arena.
Difficulty.BEYOND = { purse = 0.2, more = 0.08, greats = 0.02, skill = 0.003, great = 0.003, elite = 0.004, together = 0.05, attackers = 0.02 } :: { [string]: number }
local MOST: { [string]: number } = { greats = 0.6, skill = 1, great = 1, elite = 0.9, together = 6, attackers = 3 }

local EVER = 1000 -- a wave in which everything has long reached its limit
for _, profile in Difficulty.all do
	profile.more, profile.greats, profile.full = rises(0, 0, 0), rises(0, 0, 0), 1
	for key in Difficulty.BEYOND do
		while profile[key](profile.full) < profile[key](EVER) do
			profile.full += 1
		end
	end
	for key, growth in Difficulty.BEYOND do
		local before: Rising = profile[key]
		profile[key] = function(wave: number): number
			return math.min(before(wave) + growth * math.max(wave - profile.full, 0), math.max(before(wave), MOST[key] or math.huge))
		end
	end
end

return Difficulty :: { ORDER: { string }, all: { [string]: Profile }, BEYOND: { [string]: number } }
