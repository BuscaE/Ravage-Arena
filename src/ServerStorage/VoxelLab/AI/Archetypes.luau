--!strict
-- What makes one opponent fight unlike another, as data. Distances in studs, times in seconds, angles in radians;
-- chances are per opportunity, not per step. Ranges are { low, high } and are drawn again each time.

export type Range = { number }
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
	reaction: Range, -- everything seen is this old
	reflex: Range, -- age at which a drawn-back weapon is read for the guard: anticipation is quicker than judgement
	sight: number, fov: number, -- fov is the half angle
	hearing: number, memory: number,
	turnRate: number, -- rad/s
	walk: number, circle: number, -- share of top speed when closing in and when circling
	preferred: number, -- gap kept beyond the own reach while waiting (negative: inside it)
	aggression: number, -- chance per decision to start an attack that is possible
	cooldown: Range, -- rest after an attack
	greet: Range, -- sizes a newcomer up this long before the first blow
	mistake: number, -- share of attacks started from too far off
	patience: number, -- seconds of holding back before it attacks anyway
	meet: number, -- chance to strike at somebody who rushes in
	ward: number, -- chance to raise the guard before anything comes, when stepping into danger
	guard: number, -- chance to answer a swing it noticed with a guard
	guardError: number, -- chance that the guard takes the wrong line
	guardDelay: Range,
	backstep: number, -- chance to answer a swing by stepping out of it
	punish: number, -- chance to use an opening it noticed
	crowd: number, -- closer than this it kicks or backs off
	kick: number, -- chance to kick when crowded or facing a guard
	flinch: number, -- chance to give ground when hit
	charge: number?, -- meets somebody charging in from further off, reckoning with this many seconds of their run
	whiff: Range, -- stands still this long after a swing that hit nothing
	recover: Range, -- and this long after one that landed
	combos: { Combo }, -- of its own weapon; another weapon is used by its openers and follow-ups
	chain: number, -- chance to go on with a combo at each link
	feint: number, -- share of attacks broken off early to draw an answer
	probe: number, -- chance, now and then while waiting, to step to the edge of its reach and back
	strikes: { [string]: { Strike } }, -- by weapon; a weapon not listed is swung by `combos` and `aim`
	respite: Range, -- watches this long after somebody loses a limb, so that they can use what is left
	heavy: number, -- chance to bring a finishing blow against somebody still whole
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
		kit = "Raider", tempo = 1.6, weapon = "Longsword", loadout = { "Longsword", "Katana" },
		reaction = { 0.2, 0.34 }, reflex = { 0.18, 0.24 }, sight = 60, fov = 1.75, hearing = 10, memory = 5,
		turnRate = 4.5, walk = 0.8, circle = 0.45,
		preferred = 1.2, aggression = 0.3, cooldown = { 1.4, 2.8 }, patience = 3.5, greet = { 0.5, 1.3 }, mistake = 0.15,
		meet = 0.6, ward = 0.55, guard = 0.75, guardError = 0.2, guardDelay = { 0, 0.02 }, backstep = 0.15,
		punish = 0.6, crowd = 2.4, kick = 0.35, flinch = 0.6, whiff = { 0, 0.2 }, recover = { 0, 0 },
		combos = {
			{ weight = 3, moves = { "Slash", "Backslash" } },
			{ weight = 2, moves = { "Backslash", "Slash" } },
			{ weight = 1, moves = { "Slash", "Backslash", "Chop" } },
			{ weight = 2, moves = { "Slash" } },
			{ weight = 3, moves = { "Chop" } }, -- the longest windup, the easiest to read
		},
		chain = 0.55, feint = 0.18, probe = 0.5,
		strikes = { Longsword = LONGSWORD, Katana = KATANA }, respite = { 3, 4.5 }, heavy = 0.08,
		aim = { head = 0.1, legs = 0.3, error = 0.08 },
	},
	Brute = {
		kit = "Brute", tempo = 1.25, weapon = "Hammer", loadout = { "Hammer", "Longsword" },
		reaction = { 0.28, 0.4 }, reflex = { 0.3, 0.4 }, sight = 55, fov = 1.4, hearing = 9, memory = 7,
		turnRate = 2.6, walk = 0.55, circle = 0.3,
		preferred = -0.8, aggression = 0.45, cooldown = { 3, 4.6 }, patience = 2.5, greet = { 0.4, 1 }, mistake = 0.2,
		meet = 1, charge = 0.9, ward = 0.05, guard = 0.08, guardError = 0.35, guardDelay = { 0.05, 0.15 }, backstep = 0,
		punish = 0.3, crowd = 2.6, kick = 0.6, flinch = 0.05, whiff = { 0.9, 1.5 }, recover = { 0.5, 1 },
		combos = {
			{ weight = 3, moves = { "Swing" } },
			{ weight = 2, moves = { "Smash" } },
			{ weight = 1, moves = { "Swing", "Smash" } },
		},
		chain = 0.6, feint = 0.05, probe = 0,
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
		respite = { 3, 4.5 }, heavy = 0.08,
		aim = { head = 0.1, legs = 0.3, error = 0.09 },
	},
}

return Archetypes
