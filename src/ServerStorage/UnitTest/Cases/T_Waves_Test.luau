--!strict
-- What comes in an endless run, over many seeds: it is never nothing, never the same idea twice in a row, never somebody
-- too early, and it never stands still.

local Lab = game:GetService("ServerStorage").VoxelLab
local Archetypes = require(Lab.AI.Archetypes)
local Personalities = require(Lab.AI.Personalities)
local Difficulty = require(Lab.Modes.Difficulty)
local Waves = require(Lab.Modes.Waves)

local SEEDS, LAST = 25, 50

local function names(fight: Waves.Fight): string
	local out = {}
	for _, c in fight.comers do
		table.insert(out, `{c.kind}{if c.elite then "*" else ""}/{c.personality or "-"}/{string.format("%.3f", c.skill)}`)
	end
	return `{fight.title}: {table.concat(out, ", ")}`
end

local function price(fight: Waves.Fight): number
	local sum = 0
	for _, c in fight.comers do
		sum += Waves.KINDS[c.kind].price * (if c.elite then 1.5 else 1)
	end
	return sum
end

local function each(see: (difficulty: string, seed: number, wave: number, source: Waves.Source) -> ())
	for _, difficulty in Difficulty.ORDER do
		for seed = 1, SEEDS do
			local source = Waves.new(difficulty, seed)
			for wave = 1, LAST do
				see(difficulty, seed, wave, source)
			end
		end
	end
end

return function(t: any)
	local expect = t.expect
	t.test("waves: never empty, only kinds that exist and may come, nothing beyond its limit", function()
		local n = 0
		each(function(difficulty, seed, wave, source)
			local profile = Difficulty.all[difficulty]
			for players = 1, 4 do
				local f = source(wave, players)
				local where = `{difficulty}, seed {seed}, wave {wave}, {players} players: {names(f)}`
				n += 1
				expect.truthy(#f.comers >= 1 and #f.comers <= 7 + 3 * (players - 1) + profile.more(wave), where)
				expect.truthy(f.together >= 1 and f.together <= 6, where)
				expect.truthy(f.attackers >= 1 and f.attackers <= 3, where)
				expect.truthy(f.entrances >= 1 and f.entrances <= 4, where)
				for i, c in f.comers do
					expect.truthy(Archetypes[c.kind], where)
					expect.truthy(wave >= profile.unlock[c.kind], where)
					expect.truthy(c.personality ~= "Cowardly" or (wave > 3 and i > 1), where)
					expect.truthy(c.skill >= 0 and c.skill <= 1, where)
					expect.truthy(c.personality == nil or Personalities.all[c.personality], where)
				end
				expect.equal(f.boss, Waves.KINDS[f.comers[1].kind].great == true, where)
				expect.equal(f.last, wave % profile.rotate == 0, where)
			end
		end)
		return `{n} fights`
	end)

	t.test("waves: no theme twice in a row, except where only one can come", function()
		local again, n = 0, 0
		each(function(difficulty, seed, wave, source)
			if wave == 1 then return end
			local f, before = source(wave, 1), source(wave - 1, 1)
			n += 1
			if f.theme == before.theme then
				expect.truthy(wave <= 5, `{difficulty}, seed {seed}, wave {wave}: {f.theme} again`)
				again += 1
			end
		end)
		return `{again} of {n}, all in the first five waves`
	end)

	t.test("waves: the same run is the same however often it is asked, two runs are not", function()
		local same, n = 0, 0
		for _, difficulty in Difficulty.ORDER do
			local first, other = Waves.new(difficulty, 7), Waves.new(difficulty, 8)
			local jumped = Waves.new(difficulty, 7)
			expect.equal(names(jumped(LAST, 1)), names(first(LAST, 1)), "a wave asked for without the ones before it")
			for wave = 1, LAST do
				local a = names(first(wave, 1))
				expect.equal(names(first(wave, 1)), a, "asked twice")
				expect.equal(names(Waves.new(difficulty, 7)(wave, 1)), a, "a new source of the same run")
				local kinds = {}
				for i, source in { first, other } do
					local list = {}
					for _, c in source(wave, 1).comers do table.insert(list, c.kind) end
					kinds[i] = table.concat(list, " ")
				end
				n += 1
				same += if kinds[1] == kinds[2] then 1 else 0
			end
		end
		local report = string.format("%d of %d waves have the same company in two runs", same, n)
		expect.truthy(same / n < 0.3, report)
		return report
	end)

	t.test("waves: more players, the same idea and more of it", function()
		local sums, n = { 0, 0, 0, 0 }, 0
		each(function(difficulty, seed, wave, source)
			local one = source(wave, 1)
			n += 1
			for players = 1, 4 do
				local f = source(wave, players)
				expect.equal(f.title, one.title, `{difficulty}, seed {seed}, wave {wave}`)
				expect.truthy(f.together >= one.together, "stand at once")
				sums[players] += price(f)
			end
		end)
		local report = string.format("worth %.1f, %.1f, %.1f and %.1f on average", sums[1] / n, sums[2] / n, sums[3] / n, sums[4] / n)
		expect.truthy(sums[2] > sums[1] * 1.3 and sums[3] > sums[2] * 1.1 and sums[4] > sums[3] * 1.05, report)
		return report
	end)

	t.test("waves: every kind that may come is introduced in time, great opponents every five waves", function()
		local worst, least, fifth = 0, math.huge, {}
		for _, difficulty in Difficulty.ORDER do
			local profile = Difficulty.all[difficulty]
			for seed = 1, SEEDS do
				local source, met = Waves.new(difficulty, seed), {} :: { [string]: number }
				local greats = {}
				for wave = 1, LAST do
					local f = source(wave, 1)
					for _, c in f.comers do met[c.kind] = met[c.kind] or wave end
					if f.boss and wave <= profile.full then table.insert(greats, wave) end
				end
				for kind, first in profile.unlock do
					if Archetypes[kind] then
						local late = (met[kind] or math.huge) - first
						worst = math.max(worst, late)
						expect.truthy(late <= (if Waves.KINDS[kind].great then 10 else 6), `{difficulty}, seed {seed}: {kind} may come from wave {first} on and came in wave {met[kind]}`)
					end
				end
				for i, wave in greats do
					expect.equal(wave, 5 * i, `{difficulty}, seed {seed}: a great opponent closes every arena`)
					local first, before = source(wave, 1).comers[1].kind, if i > 1 then source(wave - 5, 1).comers[1].kind else nil
					expect.truthy(first ~= before, `{difficulty}, seed {seed}, wave {wave}: the {first} again`)
				end
				expect.equal(#greats, profile.full // 5, difficulty)
				fifth[source(5, 1).comers[1].kind] = true
				-- whoever has played for ten minutes has seen a monster and four kinds of men
				local seen = 0
				for kind, wave in met do seen += if wave <= 8 and not Waves.KINDS[kind].great then 1 else 0 end
				least = math.min(least, seen)
			end
		end
		expect.truthy(fifth.Ravager and fifth.Stalker, "the first great one is not always the same")
		expect.truthy(least >= 4, `only {least} kinds of men in eight waves`)
		return `at most {worst} waves late; at least {least} kinds of men in the first eight waves`
	end)

	-- Beyond the last limit: always a little more, so little that one wave does not show it, and never more bodies at once.
	t.test("waves: a run that goes on for ever goes on getting harder, slowly and everywhere equally", function()
		local rows = {}
		for _, difficulty in Difficulty.ORDER do
			local profile = Difficulty.all[difficulty]
			local full = profile.full
			expect.truthy(profile.purse(full + 1) - profile.purse(full) < 0.05 * profile.purse(full), `{difficulty}: one wave shows it`)
			local worth, comers, greats = {}, {}, {}
			for part = 0, 4 do -- twenty waves each, the last ones 200 waves on
				local from = full + (if part == 4 then 200 else 20 * part)
				local sum, many, great = 0, 0, 0
				for seed = 1, 10 do
					local source, before = Waves.new(difficulty, seed), nil :: string?
					for wave = from, from + 19 do
						local f = source(wave, 1)
						sum += price(f)
						many += #f.comers
						if f.boss then
							great += 1
							expect.truthy(f.comers[1].kind ~= before, `{difficulty}, seed {seed}, wave {wave}: the {f.comers[1].kind} again`)
							before = f.comers[1].kind
						end
						expect.truthy(f.together <= 6 and f.attackers <= 3, "never more at once")
					end
				end
				worth[part + 1], comers[part + 1], greats[part + 1] = sum / 200, many / 200, great / 10
			end
			for part = 2, 5 do
				expect.truthy(worth[part] > worth[part - 1], `{difficulty}: worth {worth[part - 1]}, then {worth[part]}`)
			end
			expect.truthy(greats[5] > greats[1] + 1, `{difficulty}: great ones no more often`)
			table.insert(rows, string.format("%s from wave %d: worth %.1f, %.1f, %.1f, %.1f ... %.1f; %.1f to %.1f come; %.1f to %.1f great ones in 20 waves", difficulty, full, worth[1], worth[2], worth[3], worth[4], worth[5], comers[1], comers[5], greats[1], greats[5]))
		end
		return table.concat(rows, "; ")
	end)

	t.test("difficulty: each is harder than the one before, and everything grows", function()
		local before: Difficulty.Profile? = nil
		for _, name in Difficulty.ORDER do
			local p = Difficulty.all[name]
			for _, key in { "purse", "skill", "great", "elite", "together", "attackers", "danger", "more", "greats" } do
				local rises = (p :: any)[key]
				for wave = 1, 100 do
					expect.truthy(rises(wave + 1) >= rises(wave), `{name}: {key} falls after wave {wave}`)
					if before then
						expect.truthy(rises(wave) >= (before :: any)[key](wave) - 1e-9, `{name}: {key} is lower than in the easier one in wave {wave}`)
					end
				end
				if table.find({ "purse", "more", "greats", "attackers" }, key) then -- the others are at their very end on Hard
					local grown = rises(p.full + 5) - rises(p.full)
					expect.truthy(math.abs(grown - 5 * Difficulty.BEYOND[key]) < 1e-6, `{name}: {key} grows by {grown} in five waves`)
				end
			end
			expect.truthy(p.skill(1000) <= 1 and p.danger(1000) <= 1 and p.together(1000) <= 6 and p.elite(1000) < 1 and p.attackers(1000) <= 3, name)
			for kind, first in p.unlock do
				if before then expect.truthy(first <= before.unlock[kind], `{name}: {kind} comes later than in the easier one`) end
			end
			before = p
		end
	end)
end
