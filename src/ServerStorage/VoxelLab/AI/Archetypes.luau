--!strict
-- What an opponent is: its body, weapons, senses, tempo and blows, as data. How it chooses among them is its temper, which
-- a personality shifts (Personalities). Distances in studs, times in seconds, angles in radians;
-- chances are per opportunity, not per step. Ranges are { low, high } and are drawn again each time.

local Adaptation = require(script.Parent.Adaptation)
local Personalities = require(script.Parent.Personalities)
local Strikes = require(script.Parent.Strikes)

export type Range = Personalities.Range
export type Strike = Strikes.Strike
export type Archetype = {
	kit: string,
	tempo: number, -- its windups take this many times as long, so that they can be read
	tells: { light: number, heavy: number, chain: number }, -- and at least so many seconds (CombatState.Tells)
	steady: number?, -- cubic studs of wound that break its blow; nil: as its body says
	weapon: string, -- the one it fights with, and in hand at the start
	loadout: { string }, -- all it carries, `weapon` first
	personality: string, -- unless the spawn names one
	temper: Personalities.Temper, -- its inclinations before the personality has its say
	adapts: Adaptation.Options?, -- nil: it learns nothing about anybody
	reaction: Range, -- everything seen is this old
	reflex: Range, -- age at which a drawn-back weapon is read for the guard: anticipation is quicker than judgement
	sight: number, fov: number, -- fov is the half angle
	hearing: number, memory: number,
	turnRate: number, -- rad/s
	guardError: number, -- chance that the guard takes the wrong line
	guardDelay: Range,
	crowd: number, -- closer than this it kicks or backs off
	care: number?, -- chance not to begin a slow blow where a quick one would be there first; drawn for every attack
	insight: number, -- how well it deals with somebody who strikes and strikes, and always the same way
	rage: number, -- chance to strike back at once when it is struck
	keep: number?, -- closer than this its weapon is no use: it makes room
	past: number?, -- share of its rolls that go past the other, into their back; the rest go aside or away
	whiff: Range, -- stands still this long after a swing that hit nothing
	recover: Range, -- and this long after one that landed
	grabs: Range?, -- seconds between two times it takes hold of somebody, if its weapon has a blow for that; nil: never
	-- how it runs down, or leaps on, whoever keeps away from it: from how far off, seconds between two times, and the chance to
	-- see that there is a wall behind them and it would only strike that
	rush: { move: string, near: number, far: number, every: Range, wits: number }?,
	-- how it goes up a wall and comes down on whoever is that far off; seconds between two times
	drop: { move: string, near: number, far: number, every: Range }?,
	from: { [string]: number }?, -- the skill it takes for the hardest it can do: rush, grabs, drop
	shows: number?, -- strikes nobody before it has been in their sight for so many seconds
	runs: number?, -- how many times its walk it can run; it runs to where it wants to be, and turns its back for that
	kills: number?, -- chance to see that somebody can be finished, and to do it; nil: always (Skill)
	wheels: number?, -- how many times as fast it turns in the end if somebody stays beside or behind it
	stiff: number?, -- share of its turnRate that is left meanwhile and once a blow has been struck: whoever is beside it then stays there
	blows: number, -- most blows in one attack
	strikes: { [string]: { Strike } }, -- by weapon; one that is not listed is swung by its openers and follow-ups
	respite: Range, -- watches this long after somebody loses a limb, so that they can use what is left
	bow: Range?, -- stops to be admired this long when a blow has taken a limb: its weakness
	flank: number?, -- 0..1: comes in on a curve, and goes at once for somebody who looks elsewhere
	relentless: boolean?, -- never gives ground
	anger: number?, -- share of its pauses that it loses with its wounds
	master: boolean?, -- chooses among its weapons, uses ultimates, shows that it has read somebody (Mastery)
	longest: number?, -- seconds for which it does nothing of its own accord while nobody else is there (set by Skill)
	sets: number?, -- chance to turn a slow blow away on purpose, and to show with its shield up high that it waits for one
	parry: number?, -- chance to time a guard so that it turns the blow away, if there is time
}

-- What a player must be given to see a blow, decide and be heard by the server: from 0.52 s on, a roll still saves a
-- quarter of a second after the blow is first seen at a ping of 160 ms (tools/dodge.sh). Only the Assassin is quicker.
local TELLS = { light = 0.52, heavy = 0.65, chain = 0.3 }

local Archetypes: { [string]: Archetype } = {
	-- The basics: he guards, leaves gaps, strikes in short clear series, and stops to be admired when one has bitten.
	Gladiator = {
		kit = "Gladiator", tempo = 2, tells = { light = 0.62, heavy = 0.75, chain = 0.45 }, weapon = "Gladius", loadout = { "Gladius" }, personality = "Balanced",
		reaction = { 0.3, 0.44 }, reflex = { 0.24, 0.32 }, sight = 60, fov = 1.6, hearing = 10, memory = 5, turnRate = 3.6,
		guardError = 0.35, guardDelay = { 0.02, 0.12 }, crowd = 2.3, whiff = { 0.7, 1.1 }, recover = { 0.5, 0.9 }, blows = 2, bow = { 0.9, 1.4 },
		insight = 0.35, rage = 0.1,
		temper = {
			bold = 1, aggression = 0.25, cooldown = { 2.6, 4.2 }, patience = 3.5, greet = { 1.8, 2.8 }, charge = 0, meet = 0.05, punish = 0.15, chain = 0.4,
			feint = 0.05, heavy = 0.03, mistake = 0.2, kick = 0.2, guard = 0.4, ward = 0.45, brace = 0.2, backstep = 0.1, roll = 0.08, wary = 0.2, leave = 0.3,
			flinch = 0.6, shaken = { 0.4, 0.9 }, preferred = 2.6, yield = 0.7, walk = 0.85, circle = 0.5, probe = 0.4,
		},
		strikes = Strikes, respite = { 3, 4.5 },
	},
	-- The measure of everything: a swordsman who reads an approach and strikes back.
	Raider = {
		kit = "Raider", tempo = 1.6, tells = TELLS, weapon = "Longsword", loadout = { "Longsword", "Katana" }, personality = "Balanced",
		reaction = { 0.2, 0.34 }, reflex = { 0.18, 0.24 }, sight = 60, fov = 1.75, hearing = 10, memory = 5, turnRate = 4.5,
		guardError = 0.2, guardDelay = { 0, 0.02 }, crowd = 2.4, whiff = { 0, 0.2 }, recover = { 0, 0 }, blows = 2, care = 0.8,
		insight = 0.7, rage = 0.25,
		temper = {
			bold = 1, aggression = 0.3, cooldown = { 1.4, 2.8 }, patience = 3.5, greet = { 1.2, 2.2 }, charge = 0, meet = 0.6, punish = 0.75, chain = 0.55,
			feint = 0.18, heavy = 0.08, mistake = 0.15, kick = 0.35, guard = 0.75, ward = 0.55, brace = 0.6, backstep = 0.1, roll = 0, wary = 0.6, leave = 0.1,
			flinch = 0.6, shaken = { 0.4, 0.9 }, preferred = 2.4, yield = 0.8, walk = 0.95, circle = 0.6, probe = 0.4,
		},
		strikes = Strikes, respite = { 3, 4.5 },
	},
	-- Never where he was: in on a curve, two or three cuts, out again. He has the breath for three rolls.
	Assassin = {
		kit = "Assassin", tempo = 1.6, tells = { light = 0.46, heavy = 0.65, chain = 0.3 }, weapon = "TwinBlades", loadout = { "TwinBlades" }, personality = "Balanced",
		reaction = { 0.2, 0.3 }, reflex = { 0.18, 0.24 }, sight = 60, fov = 1.9, hearing = 14, memory = 6, turnRate = 6,
		guardError = 0.3, guardDelay = { 0, 0.03 }, crowd = 2.2, whiff = { 0, 0.1 }, recover = { 0, 0.05 }, blows = 3, care = 1, past = 0.4, flank = 0.8,
		insight = 0.8, rage = 0,
		temper = {
			bold = 1, aggression = 0.35, cooldown = { 1.6, 3 }, patience = 2.5, greet = { 1.2, 2.4 }, charge = 0.4, meet = 0.05, punish = 0.65, chain = 0.85,
			feint = 0.2, heavy = 0.08, mistake = 0.1, kick = 0.35, guard = 0.12, ward = 0, brace = 0.1, backstep = 0.35, roll = 0.55, wary = 1, leave = 0.9,
			flinch = 0.8, shaken = { 0.5, 1 }, preferred = 4.5, yield = 1, walk = 1, circle = 1, probe = 0.6,
		},
		strikes = Strikes, respite = { 2.5, 4 },
	},
	Brute = {
		kit = "Brute", tempo = 1.7, tells = TELLS, steady = 1.5, weapon = "Hammer", loadout = { "Hammer", "Longsword" }, personality = "Balanced",
		reaction = { 0.28, 0.4 }, reflex = { 0.3, 0.4 }, sight = 55, fov = 1.4, hearing = 9, memory = 7, turnRate = 2.6,
		guardError = 0.35, guardDelay = { 0.05, 0.15 }, crowd = 2.6, whiff = { 0.9, 1.5 }, recover = { 0.5, 1 }, stiff = 0.35, blows = 2,
		insight = 0.2, rage = 0.35,
		temper = {
			bold = 1, aggression = 0.45, cooldown = { 3, 4.6 }, patience = 2.5, greet = { 0.8, 1.5 }, charge = 0, meet = 0.4, punish = 0.3, chain = 0.35,
			feint = 0.05, heavy = 0.08, mistake = 0.2, kick = 0.6, guard = 0.08, ward = 0.05, brace = 0.05, backstep = 0, roll = 0, wary = 0, leave = 0,
			flinch = 0.05, shaken = { 0.4, 0.9 }, preferred = -0.8, yield = 0.7, walk = 0.6, circle = 0.3, probe = 0,
		},
		strikes = Strikes, respite = { 3, 4.5 },
	},
	-- A wall with a point: he keeps the distance at which only his spear reaches, and shoves whoever gets past it.
	Sentinel = {
		kit = "Sentinel", tempo = 1.45, tells = TELLS, weapon = "Spear", loadout = { "Spear" }, personality = "Balanced",
		reaction = { 0.22, 0.34 }, reflex = { 0.2, 0.28 }, sight = 60, fov = 1.6, hearing = 10, memory = 6, turnRate = 3.4,
		guardError = 0.15, guardDelay = { 0, 0.03 }, sets = 0.12, crowd = 4.2, keep = 4.6, whiff = { 0.1, 0.3 }, recover = { 0.1, 0.3 }, blows = 2, care = 0.5,
		insight = 0.8, rage = 0.2,
		temper = {
			bold = 1, aggression = 0.35, cooldown = { 1.2, 2.4 }, patience = 3, greet = { 1, 1.8 }, charge = 0, meet = 0.8, punish = 0.6, chain = 0.45,
			feint = 0.15, heavy = 0.1, mistake = 0.08, kick = 0.75, guard = 0.8, ward = 0.75, brace = 0.6, backstep = 0.1, roll = 0, wary = 0.5, leave = 0.4,
			flinch = 0.3, shaken = { 0.3, 0.6 }, preferred = 0.6, yield = 1, walk = 0.75, circle = 0.35, probe = 0.3,
		},
		strikes = Strikes, respite = { 3, 4.5 },
	},
	-- He does not hurry and he does not stop. The blade is slow and very long; the place to be is inside it.
	Executioner = {
		kit = "Executioner", tempo = 1.2, tells = { light = 0.8, heavy = 0.8, chain = 0.55 }, steady = 1.5, weapon = "Cleaver", loadout = { "Cleaver" }, personality = "Balanced",
		reaction = { 0.26, 0.38 }, reflex = { 0.3, 0.4 }, sight = 60, fov = 1.5, hearing = 9, memory = 9, turnRate = 2.4,
		guardError = 0.35, guardDelay = { 0.05, 0.15 }, crowd = 2.4, whiff = { 0, 0 }, recover = { 0, 0 }, blows = 2, relentless = true,
		insight = 0, rage = 0.6,
		temper = {
			bold = 1, aggression = 0.5, cooldown = { 1.2, 2 }, patience = 1.5, greet = { 0.3, 0.6 }, charge = 0, meet = 0.8, punish = 0.5, chain = 0.5,
			feint = 0.04, heavy = 0.35, mistake = 0.1, kick = 0.35, guard = 0.05, ward = 0, brace = 0, backstep = 0, roll = 0, wary = 0, leave = 0,
			flinch = 0, shaken = { 0, 0 }, preferred = -2, yield = 0, walk = 0.5, circle = 0.1, probe = 0,
		},
		strikes = Strikes, respite = { 2, 3 },
	},
	-- A wall of meat that walks at you. In front of him the fists come down, beside him the arm comes round; he turns slowly,
	-- and after either he stands there and his arms are within reach. Every one he loses makes him rest less.
	Ravager = {
		kit = "Ravager", tempo = 1, tells = { light = 0.7, heavy = 0.9, chain = 0.5 }, steady = 4, weapon = "RavagerFists", loadout = {}, personality = "Balanced",
		reaction = { 0.28, 0.4 }, reflex = { 0.3, 0.4 }, sight = 110, fov = 1.5, hearing = 12, memory = 9, turnRate = 1.5,
		guardError = 0, guardDelay = { 0, 0 }, crowd = 0, whiff = { 0.6, 1 }, recover = { 0.45, 0.8 }, stiff = 0.15, wheels = 2.2, blows = 2, relentless = true, anger = 0.9,
		insight = 0, rage = 0.7,
		temper = {
			bold = 1, aggression = 0.6, cooldown = { 0.6, 1.1 }, patience = 1.5, greet = { 0.5, 1 }, charge = 0, meet = 0.5, punish = 0.6, chain = 0.6,
			feint = 0, heavy = 0, mistake = 0, kick = 0.5, guard = 0, ward = 0, brace = 0, backstep = 0, roll = 0, wary = 0, leave = 0,
			flinch = 0, shaken = { 0, 0 }, preferred = -2, yield = 0, walk = 0.8, circle = 0, probe = 0,
		},
		rush = { move = "Ram", near = 12, far = 20, every = { 10, 16 }, wits = 0.35 }, grabs = { 11, 17 }, from = { rush = 0.1, grabs = 0.1 }, shows = 3,
		strikes = Strikes, respite = { 1.2, 2 },
	},
	-- A hunter: circles where nobody reaches it, leaps, rakes with its claws, and is gone again. It turns its back to run and is
	-- open for a moment after every leap; on three legs it leaps no more.
	Stalker = {
		kit = "Stalker", tempo = 1, tells = { light = 0.7, heavy = 0.8, chain = 0.55 }, steady = 1.5, weapon = "StalkerClaws", loadout = {}, personality = "Balanced",
		reaction = { 0.22, 0.32 }, reflex = { 0.25, 0.35 }, sight = 110, fov = 3.1, hearing = 14, memory = 9, turnRate = 6.5,
		guardError = 0, guardDelay = { 0, 0 }, crowd = 0, whiff = { 0.5, 0.8 }, recover = { 0.25, 0.5 }, blows = 2, flank = 0.8, runs = 2, anger = 0.4,
		insight = 0, rage = 0.3,
		temper = {
			bold = 1, aggression = 0.7, cooldown = { 3.2, 5.2 }, patience = 1.2, greet = { 0.8, 1.4 }, charge = 0.6, meet = 0.2, punish = 0.25, chain = 0.25,
			feint = 0, heavy = 0.1, mistake = 0, kick = 0, guard = 0, ward = 0, brace = 0, backstep = 0.5, roll = 0, wary = 0.95, leave = 0.9,
			flinch = 0.6, shaken = { 0.5, 1 }, preferred = 5.5, yield = 1, walk = 1, circle = 0.9, probe = 0.3,
		},
		rush = { move = "Pounce", near = 9, far = 14, every = { 4, 7 }, wits = 0.5 },
		drop = { move = "Drop", near = 12, far = 20, every = { 14, 24 } }, from = { drop = 0.2 }, shows = 3,
		strikes = Strikes, respite = { 2.5, 3.5 },
	},
	-- As slow as it is large. Nobody stays before it: the way is round it, to a leg, and off again before the foot comes down.
	Colossus = {
		kit = "Colossus", tempo = 1, tells = { light = 0.95, heavy = 1.1, chain = 0.75 }, steady = 8, weapon = "ColossusFists", loadout = {}, personality = "Balanced",
		reaction = { 0.32, 0.45 }, reflex = { 0.35, 0.45 }, sight = 140, fov = 1.6, hearing = 14, memory = 12, turnRate = 1.1,
		guardError = 0, guardDelay = { 0, 0 }, crowd = 0, whiff = { 2, 2.8 }, recover = { 1.2, 1.8 }, stiff = 0.2, wheels = 2, blows = 1, relentless = true, anger = 0.5,
		insight = 0, rage = 0.1,
		temper = {
			bold = 1, aggression = 0.7, cooldown = { 3, 4.6 }, patience = 1.5, greet = { 0.8, 1.4 }, charge = 0, meet = 0.3, punish = 0.4, chain = 0,
			feint = 0, heavy = 0, mistake = 0, kick = 0, guard = 0, ward = 0, brace = 0, backstep = 0, roll = 0, wary = 0, leave = 0,
			flinch = 0, shaken = { 0, 0 }, preferred = -2, yield = 0, walk = 1, circle = 0, probe = 0,
		},
		shows = 3,
		strikes = Strikes, respite = { 1.5, 2.5 },
	},
	-- Everything the others can do, and he learns. He turns away what he has seen too often and earns his ultimates.
	Champion = {
		kit = "Champion", tempo = 1.5, tells = TELLS, steady = 0.5, weapon = "Longsword", loadout = { "Longsword", "Katana", "Hammer" }, personality = "Balanced",
		adapts = { strength = 1 },
		reaction = { 0.18, 0.28 }, reflex = { 0.17, 0.22 }, sight = 70, fov = 1.8, hearing = 12, memory = 8, turnRate = 5,
		guardError = 0.1, guardDelay = { 0, 0.02 }, crowd = 2.4, whiff = { 0, 0.15 }, recover = { 0, 0 }, blows = 3, care = 0.8, past = 0.25, master = true, parry = 0.6,
		insight = 0.9, rage = 0.4,
		temper = {
			bold = 1, aggression = 0.4, cooldown = { 1, 2.2 }, patience = 2.5, greet = { 1.2, 2 }, charge = 0.2, meet = 0.65, punish = 0.9, chain = 0.7,
			feint = 0.25, heavy = 0.15, mistake = 0.05, kick = 0.4, guard = 0.65, ward = 0.6, brace = 0.7, backstep = 0.05, roll = 0.25, wary = 0.7, leave = 0.2,
			flinch = 0.3, shaken = { 0.3, 0.6 }, preferred = 2.6, yield = 1, walk = 1, circle = 0.7, probe = 0.6,
		},
		strikes = Strikes, respite = { 2, 3 },
	},
}

return Archetypes
