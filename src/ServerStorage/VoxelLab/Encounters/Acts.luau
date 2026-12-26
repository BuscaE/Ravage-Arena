--!strict
-- What the player fights, in which order: acts of waves, each act with a great opponent at its end. Only names here; what
-- they are is in AI/Archetypes. A name that has no archetype yet is left out, and so is a wave that is empty or the same as
-- the one before it because of that: the game can always be played and grows as opponents are finished.

export type Act = { title: string, waves: { { string } }, boss: { string } } -- boss: the first of these that exists
export type Fight = { act: number, title: string, wave: number, waves: number, kinds: { string }, boss: boolean, others: { string } }
-- others: who comes along when more are wanted than are named

local Encounters = require(script.Parent.Encounters)
local Gates = require(script.Parent.Gates)

local Acts = {}

-- One question at a time (the roster in docs/ravage-plan.md), then two of them at once, then somebody who asks it louder.
Acts.LIST = {
	{
		title = "The Pit",
		waves = { { "Gladiator" }, { "Raider" }, { "Gladiator", "Raider" }, { "Assassin" }, { "Raider", "Assassin" } },
		boss = { "Ravager", "Brute" },
	},
	{
		title = "The Iron Gate",
		waves = { { "Sentinel" }, { "Brute" }, { "Sentinel", "Assassin" }, { "Executioner" }, { "Brute", "Gladiator" } },
		boss = { "Stalker", "Champion" },
	},
	{
		title = "The Throne",
		waves = { { "Executioner", "Assassin" }, { "Sentinel", "Raider", "Gladiator" }, { "Champion" }, { "Brute", "Executioner" } },
		boss = { "Colossus" },
	},
} :: { Act }

-- More players meet more opponents, a little fewer than one more for each, because they also get in each other's way.
Acts.MORE = 0.75
-- A great opponent is enough for two; then others come with it.
Acts.BESIDE_BOSS = 0.34
Acts.TOGETHER = 5 -- opponents that stand at the same time
Acts.ROUNDS = 3 -- after so many times through all acts it does not get any harder

-- Every kind that is named anywhere.
function Acts.kinds(list: { Act }): { string }
	local seen: { [string]: boolean }, out: { string } = {}, {}
	for _, act in list do
		for _, kinds in { act.boss, table.unpack(act.waves) } do
			for _, kind in kinds do
				if not seen[kind] then
					seen[kind] = true
					table.insert(out, kind)
				end
			end
		end
	end
	return out
end

-- All fights from the first to the last, with what there is of them. Never empty as long as one kind exists.
function Acts.fights(list: { Act }, exists: (kind: string) -> boolean): { Fight }
	local fights: { Fight } = {}
	for number, act in list do
		local own: { Fight } = {}
		local last = ""
		local function add(kinds: { string }, boss: boolean)
			local key = table.concat(kinds, ",")
			if #kinds > 0 and (key ~= last or boss) then
				if boss and key == last then
					table.remove(own) -- it is the end of the act, not the wave before it as well
				end
				table.insert(own, { act = number, title = act.title, wave = 0, waves = 0, kinds = kinds, boss = boss, others = kinds })
				last = key
			end
		end
		for _, kinds in act.waves do
			local there: { string } = {}
			for _, kind in kinds do
				if exists(kind) then
					table.insert(there, kind)
				end
			end
			add(there, false)
		end
		for _, kind in act.boss do
			if exists(kind) then
				add({ kind }, true)
				break
			end
		end
		for i, fight in own do
			fight.wave, fight.waves = i, #own
			if fight.boss then
				fight.others = own[1].kinds -- there is only one of it
			end
			table.insert(fights, fight)
		end
	end
	return fights
end

-- Who comes in this fight for so many players, in the order in which they enter. round: how often all acts have been won.
function Acts.muster(fight: Fight, players: number, round: number): { string }
	local more = math.max(0, players - 1) * (if fight.boss then Acts.BESIDE_BOSS else Acts.MORE)
	local out = table.clone(fight.kinds)
	for i = 1, math.floor(more + 0.25) + math.clamp(round, 0, Acts.ROUNDS) do
		table.insert(out, fight.others[(i - 1) % #fight.others + 1])
	end
	return out
end

-- The acts as a source of fights for Encounters, until Modes/Waves is there.
function Acts.source(exists: (kind: string) -> boolean): Encounters.Source
	local fights = Acts.fights(Acts.LIST, exists)
	return function(wave: number, players: number): Encounters.Fight
		local fight, round = fights[(wave - 1) % #fights + 1], (wave - 1) // #fights
		local comers: { Encounters.Comer } = {}
		for i, kind in Acts.muster(fight, players, round) do
			comers[i] = { kind = kind }
		end
		return {
			wave = wave, title = fight.title, comers = comers, boss = fight.boss, together = Acts.TOGETHER, last = fight.boss,
			entrances = Gates.many(fight.act, round, #comers),
		}
	end
end

return Acts
