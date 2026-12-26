--!strict
-- What an opponent is: its body, weapons, senses, tempo and blows, as data. How it chooses among them is its temper, which
-- a personality shifts (Personalities). Distances in studs, times in seconds, angles in radians;
-- chances are per opportunity, not per step. Ranges are { low, high } and are drawn again each time.

local Adaptation = require(script.Parent.Adaptation)
local Personalities = require(script.Parent.Personalities)

export type Range = Personalities.Range
export type Combo = { weight: number, moves: { string } }
export type Aim = { head: number, legs: number, error: number } -- shares of swings aimed there, and aim scatter
-- A blow as it is meant: what move, how high (pitch), how far off the other's middle the body is turned (degrees,
-- negative = to its own right; mirrored when the weapon is in the left hand), and the gap at which its outer part
-- arrives. `finish` blows go through the middle, the rest take an arm or a leg (measured against the Player kit,
-- test L "maiming"). A `shin` cut takes both legs from close up: it is only opened with, from far enough, against
-- somebody who is not coming in fast.
export type Strike = { move: string, pitch: number, yaw: number, near: number, far: number, weight: number, finish: boolean?, shin: boolean? }
export type Archetype = {
	kit: string,
	tempo: number, -- its windups take this many times as long, so that they can be read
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
	past: number?, -- share of its rolls that go past the other, into their back; the rest go aside or away
	whiff: Range, -- stands still this long after a swing that hit nothing
	recover: Range, -- and this long after one that landed
	combos: { Combo }, -- of its own weapon; another weapon is used by its openers and follow-ups
	strikes: { [string]: { Strike } }, -- by weapon; a weapon not listed is swung by `combos` and `aim`
	respite: Range, -- watches this long after somebody loses a limb, so that they can use what is left
	aim: Aim,
}

local function strike(move: string, pitch: number, yaw: number, near: number, far: number, weight: number, finish: boolean?): Strike
	return { move = move, pitch = pitch, yaw = yaw, near = near, far = far, weight = weight, finish = finish }
end

local function shin(move: string, pitch: number, yaw: number, near: number, far: number, weight: number): Strike
	local cut = strike(move, pitch, yaw, near, far, weight)
	cut.shin = true
	return cut
end

local LONGSWORD = {
	strike("Chop", -0.3, -14, 4, 6.6, 4), -- an arm
	strike("Slash", -0.6, -35, 4.6, 5.7, 2), -- a leg
	strike("Backslash", -0.6, -35, 4, 5.2, 2), -- a leg
	strike("Slash", -0.2, 0, 5.9, 6.6, 2), -- an arm, with the tip
	strike("Backslash", -0.2, 0, 5.4, 6.2, 2),
	strike("Slash", -0.3, 0, 4, 5.5, 2, true),
	strike("Backslash", -0.2, 20, 4, 5.5, 1, true),
	strike("Chop", 0, 0, 4, 5.2, 2, true),
}

local KATANA = {
	strike("Kesa", -0.4, 0, 6, 6.5, 3), -- an arm or a leg, with the tip
	strike("Rise", -0.2, 0, 6, 6.5, 2), -- an arm
	strike("Rise", 0, -20, 5.7, 6, 2), -- an arm
	shin("Rise", -0.4, -35, 4.6, 5.5, 4), -- a leg
	shin("Kesa", -0.5, -35, 5, 5.5, 2), -- a leg
	shin("Crosscut", -0.6, -35, 6, 6.5, 1), -- a leg
	strike("Kesa", -0.2, 0, 4, 5.5, 2, true),
	strike("Rise", -0.2, -20, 4, 5, 1, true),
	strike("Crosscut", -0.4, 0, 4, 5.5, 2, true),
}

local Archetypes: { [string]: Archetype } = {
	Raider = {
		kit = "Raider", tempo = 1.6, weapon = "Longsword", loadout = { "Longsword", "Katana" }, personality = "Balanced",
		reaction = { 0.2, 0.34 }, reflex = { 0.18, 0.24 }, sight = 60, fov = 1.75, hearing = 10, memory = 5, turnRate = 4.5,
		guardError = 0.2, guardDelay = { 0, 0.02 }, crowd = 2.4, whiff = { 0, 0.2 }, recover = { 0, 0 },
		temper = {
			bold = 1, aggression = 0.3, cooldown = { 1.4, 2.8 }, patience = 3.5, greet = { 0.5, 1.3 }, meet = 0.6, punish = 0.6, chain = 0.55,
			feint = 0.18, heavy = 0.08, mistake = 0.15, kick = 0.35, guard = 0.75, ward = 0.55, brace = 0.6, backstep = 0.1, roll = 0, wary = 0.6,
			flinch = 0.6, shaken = { 0.4, 0.9 }, preferred = 2.4, yield = 0.8, walk = 0.95, circle = 0.6, probe = 0.4,
		},
		combos = {
			{ weight = 3, moves = { "Slash", "Backslash" } },
			{ weight = 2, moves = { "Backslash", "Slash" } },
			{ weight = 1, moves = { "Slash", "Backslash", "Chop" } },
			{ weight = 2, moves = { "Slash" } },
			{ weight = 3, moves = { "Chop" } }, -- the longest windup, the easiest to read
		},
		strikes = { Longsword = LONGSWORD, Katana = KATANA }, respite = { 3, 4.5 },
		aim = { head = 0.1, legs = 0.3, error = 0.08 },
	},
	Brute = {
		kit = "Brute", tempo = 1.25, weapon = "Hammer", loadout = { "Hammer", "Longsword" }, personality = "Balanced",
		reaction = { 0.28, 0.4 }, reflex = { 0.3, 0.4 }, sight = 55, fov = 1.4, hearing = 9, memory = 7, turnRate = 2.6,
		guardError = 0.35, guardDelay = { 0.05, 0.15 }, crowd = 2.6, whiff = { 0.9, 1.5 }, recover = { 0.5, 1 },
		temper = {
			bold = 1, aggression = 0.45, cooldown = { 3, 4.6 }, patience = 2.5, greet = { 0.4, 1 }, meet = 1, punish = 0.3, chain = 0.6,
			feint = 0.05, heavy = 0.08, mistake = 0.2, kick = 0.6, guard = 0.08, ward = 0.05, brace = 0.05, backstep = 0, roll = 0, wary = 0,
			flinch = 0.05, shaken = { 0.4, 0.9 }, preferred = -0.8, yield = 0.7, walk = 0.55, circle = 0.3, probe = 0,
		},
		combos = {
			{ weight = 3, moves = { "Swing" } },
			{ weight = 2, moves = { "Smash" } },
			{ weight = 1, moves = { "Swing", "Smash" } },
		},
		strikes = {
			Hammer = { -- gaps at the start of the windup: the step into the blow is in them
				strike("Swing", -0.2, -20, 2.8, 3.4, 8), -- an arm
				strike("Swing", -0.6, -20, 3.2, 3.6, 3), -- a leg
				strike("Swing", -0.4, -20, 7, 8, 2), -- an arm, with the far end
				strike("Swing", -0.2, 20, 7, 8, 2),
				strike("Smash", -0.6, 14, 4, 6, 2), -- the rare, slow one: an arm
				strike("Swing", 0, 0, 4.5, 7, 2, true),
				strike("Smash", 0, 0, 4.5, 6, 2, true),
			},
			Longsword = LONGSWORD,
			Katana = KATANA,
		},
		respite = { 3, 4.5 },
		aim = { head = 0.1, legs = 0.3, error = 0.09 },
	},
}

return Archetypes
