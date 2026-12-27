--!strict
-- Who comes in which wave of an endless run. Pure: the seed of the run and the number of the wave decide, so the same wave
-- can be asked for again, and with more players it is the same idea with more of them in it.
-- A wave has a purse that grows (Difficulty) and a theme, which says who goes together. A theme never comes twice in a row,
-- and whoever may come for the first time does so soon, at best on their own, because every kind asks a question of its own.
-- A great opponent closes every arena. Late in a run another one may come in the middle of it.
-- What the theme leaves in the purse makes masters of some and all of them a little better.

local Archetypes = require(script.Parent.Parent.AI.Archetypes)
local Difficulty = require(script.Parent.Difficulty)

export type Comer = { kind: string, personality: string?, skill: number, elite: boolean }
export type Fight = {
	wave: number, theme: string, title: string,
	comers: { Comer }, -- in the order in which they come, never empty
	boss: boolean, -- comers[1] is a great opponent
	entrances: number, -- how many gates it uses
	together: number, attackers: number, -- how many stand at once, and go in at one player at the same time
	last: boolean, -- after it the arena changes
}
export type Source = (wave: number, players: number) -> Fight
type Kind = { price: number, front: boolean?, quick: boolean?, great: boolean? }
type Idea = { theme: string, title: string, first: string?, new: { [string]: boolean }, came: { string } }
type Theme = {
	titles: { string }, weight: number,
	roles: { string }, -- of one after the other, from the start again: front, quick, any, other (none that is there), same
	least: number, most: number, -- how many it takes, and how many one player gets
	dear: boolean?, -- rather a dear one than many
	temper: string?, -- how they rather are
	spread: boolean?, -- from as many sides as there are of them
}

local Waves = {}

-- Prices follow what each of them wins against an average hand (docs/ravage-plan.md, bouts).
Waves.KINDS = {
	Gladiator = { price = 1, front = true },
	Raider = { price = 1.6, quick = true },
	Assassin = { price = 1.7, quick = true },
	Sentinel = { price = 2.2, front = true },
	Brute = { price = 2.4, front = true },
	Executioner = { price = 2.6, front = true },
	Champion = { price = 4, quick = true },
	Ravager = { price = 4.5, great = true },
	Stalker = { price = 5, great = true },
	Colossus = { price = 8, great = true },
} :: { [string]: Kind }

Waves.THEMES = {
	Duel = { titles = { "A Duel", "One of Them" }, weight = 1.5, roles = { "any" }, least = 1, most = 1, dear = true },
	Pair = { titles = { "A Pair", "Side by Side" }, weight = 1.5, roles = { "any", "other" }, least = 2, most = 2, dear = true },
	ShieldAndKnife = { titles = { "Shield and Knife", "The Wall and What Hides Behind It" }, weight = 1.5, roles = { "front", "quick" }, least = 2, most = 5 },
	Pack = { titles = { "The Pack", "All of One Kind" }, weight = 1.2, roles = { "any", "same" }, least = 3, most = 6 },
	Hunt = { titles = { "The Hunt", "From All Sides" }, weight = 1, roles = { "quick" }, least = 2, most = 5, temper = "Aggressive", spread = true },
	Company = { titles = { "The Company", "Everybody at Once" }, weight = 1, roles = { "front", "quick", "any" }, least = 4, most = 7 },
} :: { [string]: Theme }
local ORDER = { "Duel", "Pair", "ShieldAndKnife", "Pack", "Hunt", "Company" } -- a table's own order is not the same twice
local NEWCOMER, GREAT = "Newcomer", "Great"
local ESCORT: Theme = { titles = {}, weight = 0, roles = { "any" }, least = 1, most = 2 }

local EVERY = 5 -- waves from one great opponent to the next; the arena changes after it (Difficulty.rotate)
local MIDDLE = 3 -- the wave of an arena in which another one may come, late in a run (Difficulty.greats)
local NEW = 4 -- times rather somebody who has not been there yet, when they come among others
local MORE = 0.75 -- of a purse for every further player: they also get in each other's way
local MASTER = 0.5 -- share of its price that a master costs more
local BETTER = 0.06 -- most skill that is bought with what is left
local BESIDE = 0.6 -- share of what a great opponent leaves in the purse that goes to those who come with it
local FIRST = 0.08 -- how much worse than the rest somebody is whose question is new: it is asked before it is pressed
local UNEVEN = 0.07 -- how far one is better or worse than the rest
local EASY = 3 -- waves in which nobody hangs back: whoever has just begun would think that nothing happens
local MOST = 6 -- bodies at once, whatever else is said (frame time)
local TWO_GREAT = 1.9 -- times the price of one in the purse from which two may come

local KINDS: { string } = {}
for kind in Waves.KINDS do
	table.insert(KINDS, kind)
end
table.sort(KINDS)

local function draw<T>(rng: Random, from: { T }, weight: (T) -> number): T?
	local sum = 0
	for _, x in from do
		sum += weight(x)
	end
	local at = rng:NextNumber() * sum
	for _, x in from do
		at -= weight(x)
		if at < 0 then
			return x
		end
	end
	return from[#from]
end

-- Those who may come in this wave.
local function allowed(profile: Difficulty.Profile, wave: number, great: boolean): { string }
	local out = {}
	for _, kind in KINDS do
		if Archetypes[kind] and (Waves.KINDS[kind].great == true) == great and wave >= (profile.unlock[kind] or math.huge) then
			table.insert(out, kind)
		end
	end
	return out
end

local function has(list: { string }, kind: string): boolean
	return table.find(list, kind) ~= nil
end

-- How many of a theme one player gets. more: late in a run (Difficulty.more); a pair stays a pair.
local function mostOf(theme: Theme, more: number): number
	return theme.most + (if theme.least < theme.most then math.floor(more) else 0)
end

-- Fills a theme from a purse, rather with those who are `new`. Returns the kinds and what is left.
local function fill(theme: Theme, purse: number, kinds: { string }, players: number, rng: Random, more: number, new: { [string]: boolean }?): ({ string }, number)
	local out: { string }, left = {}, purse
	local most = mostOf(theme, more) + (players - 1) * math.ceil(theme.most / 3)
	while #out < most do
		local role = theme.roles[#out % #theme.roles + 1]
		if role == "any" and #out > 0 and has(theme.roles, "same") then
			role = "same"
		end
		local fits = {}
		-- so many still have to come that this one may not take it all
		local missing = math.max(theme.least - #out - 1, 0)
		for _, kind in kinds do
			local k = Waves.KINDS[kind]
			local right = role == "any" or (role == "front" and k.front) or (role == "quick" and k.quick)
				or (role == "other" and (#kinds == 1 or not has(out, kind))) or (role == "same" and kind == out[1])
			local rest = if has(theme.roles, "same") then k.price * missing else missing
			if right and k.price + rest <= left + 1e-6 then
				table.insert(fits, kind)
			end
		end
		local kind = draw(rng, fits, function(x)
			local price = Waves.KINDS[x].price
			return (if theme.dear then price ^ 2 else 1) * (if new and new[x] then NEW else 1)
		end)
		if not kind then
			break
		end
		table.insert(out, kind)
		left -= Waves.KINDS[kind].price
	end
	return out, left
end

-- timid: somebody who circles and waits may come. Not to whoever has nobody else to look at, and not to somebody new.
local function temperOf(profile: Difficulty.Profile, along: number, rng: Random, rather: string?, timid: boolean): string
	local names = {}
	for name in profile.tempers do
		if timid or name ~= "Cowardly" then
			table.insert(names, name)
		end
	end
	table.sort(names)
	return draw(rng, names, function(name)
		local range = profile.tempers[name]
		return range[1] + (range[2] - range[1]) * along + (if name == rather then 4 else 0)
	end) or "Balanced"
end

-- The waves of one run.
function Waves.new(difficulty: string, seed: number): Source
	local profile = assert(Difficulty.all[difficulty], `there is no difficulty {difficulty}`)
	-- of the waves so far; does not depend on who plays. new: who had not been there before it, came: who came
	local themes: { Idea } = {}

	local function rngOf(wave: number, salt: number): Random
		return Random.new((seed % 1e6) * 1013 + wave * 31 + salt)
	end

	-- Those who may come and have not come yet, and of them the one that has waited longest.
	local function newcomers(wave: number, great: boolean): ({ [string]: boolean }, string?)
		local new: { [string]: boolean }, first: string? = {}, nil
		for _, kind in allowed(profile, wave, great) do
			local met = false
			for _, t in themes do
				met = met or has(t.came, kind)
			end
			if not met then
				new[kind] = true
				first = if not first or profile.unlock[kind] < profile.unlock[first] then kind else first
			end
		end
		return new, first
	end

	local function themeOf(wave: number): Idea
		local rng = rngOf(wave, 1)
		local before = themes[wave - 1]
		local more = profile.more(wave)
		local great = wave % EVERY == 0 or (wave % EVERY == MIDDLE and rngOf(wave, 4):NextNumber() < profile.greats(wave))
		local new, longest = newcomers(wave, great)
		if great then
			local greats = allowed(profile, wave, true)
			local last: Idea? = nil
			for w = wave - 1, 1, -1 do
				if themes[w].theme == GREAT then
					last = themes[w]
					break
				end
			end
			local kind = draw(rng, greats, function(x: string): number
				return if last and last.first == x or longest and not new[x] then 0 else 1
			end) or greats[1]
			return { theme = GREAT, title = `The {kind}`, first = kind, new = new, came = { kind } }
		end
		if longest and (not before or before.theme ~= NEWCOMER) then
			return { theme = NEWCOMER, title = `The {longest}`, first = longest, new = new, came = { longest } }
		end
		local purse, kinds = profile.purse(wave), allowed(profile, wave, false)
		local dearest = 0
		for _, kind in kinds do
			dearest = math.max(dearest, Waves.KINDS[kind].price)
		end
		local fits = {}
		for _, name in ORDER do
			local theme = Waves.THEMES[name]
			local out = fill(theme, purse, kinds, 1, rngOf(wave, 2), more, new)
			if (not before or before.theme ~= name) and #out >= theme.least and purse <= mostOf(theme, more) * dearest * 1.6 then
				table.insert(fits, name)
			end
		end
		local name: string = draw(rng, fits, function(x: string): number
			return Waves.THEMES[x].weight
		end) or "Duel"
		local titles = Waves.THEMES[name].titles
		return { theme = name, title = titles[rng:NextInteger(1, #titles)], first = nil, new = new, came = (fill(Waves.THEMES[name], purse, kinds, 1, rngOf(wave, 2), more, new)) }
	end

	return function(wave: number, players: number): Fight
		for w = #themes + 1, wave do
			themes[w] = themeOf(w)
		end
		local t = themes[wave]
		local kinds = allowed(profile, wave, false)
		local purse, more = profile.purse(wave) * (1 + MORE * (math.max(players, 1) - 1)), profile.more(wave)
		local rng = rngOf(wave, 2)
		local theme = Waves.THEMES[t.theme]
		local first = t.first or "Gladiator" -- only a newcomer and a great opponent have one
		local who: { string }, left: number
		if t.theme == GREAT then
			local price = Waves.KINDS[first].price
			who, left = { first }, purse - price
			local other = allowed(profile, wave, true)
			local second: string? = if left >= price * (TWO_GREAT - 1) and #other > 1 and wave > 2 * EVERY
				then draw(rng, other, function(x: string): number
					return if x == first or Waves.KINDS[x].price > left then 0 else 1
				end) else nil
			if second and second ~= first and Waves.KINDS[second].price <= left then
				table.insert(who, second)
				left -= Waves.KINDS[second].price
			elseif wave > profile.alone or players > 1 then
				-- the first one comes alone; later there is somebody beside it, so that it is not only a matter of patience
				local budget = left * BESIDE
				local beside, rest = fill(ESCORT, budget, kinds, players, rng, more)
				table.move(beside, 1, #beside, #who + 1, who)
				left -= budget - rest
			end
		elseif t.theme == NEWCOMER then
			-- first of all, and the smallest there is after it, if the purse has something left: a wave of one is soon over
			who, left = { first }, purse - Waves.KINDS[first].price
			if left >= Waves.KINDS.Gladiator.price then
				local beside, rest = fill(ESCORT, left, { "Gladiator" }, players, rng, more)
				table.move(beside, 1, #beside, #who + 1, who)
				left = rest
			end
		else
			who, left = fill(theme, purse, kinds, players, rng, more, t.new)
			if #who == 0 then
				who = { "Gladiator" }
			end
		end

		-- what is left makes masters, and then everybody better
		local share, spent = profile.elite(wave), 0
		local comers: { Comer } = {}
		local along = math.clamp((profile.skill(wave) - profile.skill(1)) / math.max(profile.skill(profile.full) - profile.skill(1), 1e-6), 0, 1)
		for i, kind in who do
			local cost = Waves.KINDS[kind].price * MASTER
			spent += Waves.KINDS[kind].price
			local elite = share > 0 and not Waves.KINDS[kind].great and (i > 1 or t.theme ~= NEWCOMER) and rng:NextNumber() < share * (if left >= cost then 1 else 0.4)
			left -= if elite then cost else 0
			table.insert(comers, {
				kind = kind, elite = elite, skill = 0,
				personality = if Waves.KINDS[kind].great then nil else temperOf(profile, along, rng, theme and theme.temper, #who > 1 and i > 1 and wave > EASY),
			})
		end
		local better = math.clamp(left / spent, 0, 1) * BETTER
		for i, c in comers do
			local great = Waves.KINDS[c.kind].great
			local skill = (if great then profile.great(wave) else profile.skill(wave) + better) - (if i == 1 and t.theme == NEWCOMER then FIRST else 0)
			c.skill = math.clamp(skill + rng:NextNumber(-UNEVEN, UNEVEN) * (if great then 0.5 else 1), 0, 1)
		end
		return {
			wave = wave, theme = t.theme, title = t.title, comers = comers, boss = t.theme == GREAT,
			entrances = math.clamp(if theme and theme.spread then #comers else math.ceil(#comers / 2), 1, 4),
			together = math.clamp(math.floor(profile.together(wave)) + players - 1, 1, MOST),
			attackers = math.floor(profile.attackers(wave) + rngOf(wave, 3):NextNumber()), -- one and a half: every other wave two
			last = wave % profile.rotate == 0,
		}
	end
end

return Waves
