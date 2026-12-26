--!strict
-- How a fighter chooses, as opposed to what it is (Archetypes). A Temper is every inclination an opponent has: chances
-- are per opportunity, distances in studs, times in seconds. An archetype brings the temper of an even-minded one of its
-- kind; a personality is data that shifts any temper, so no combination of the two needs code of its own.

export type Range = { number }
export type Temper = {
	-- attack
	bold: number, -- chance, once rested, to go for somebody who offers no opening; else it hangs back a while longer
	aggression: number, -- chance per decision to start an attack that is possible
	cooldown: Range, -- rest after an attack
	patience: number, -- seconds of holding back in reach before it attacks anyway
	greet: Range, -- sizes a newcomer up this long, a few steps away, before the first blow
	charge: number, -- share of its attacks, after the first, for which it comes at a run; 1: that one too
	meet: number, -- chance to strike at somebody who rushes in
	punish: number, -- chance to use an opening it noticed
	chain: number, -- chance to go on with a combo at each link
	feint: number, -- share of attacks broken off early to draw an answer
	heavy: number, -- chance to bring a finishing blow against somebody still whole
	mistake: number, -- share of attacks started from too far off: they fall short
	kick: number, -- chance to kick when crowded or facing a guard
	-- defence
	guard: number, -- chance to answer a swing it noticed with a guard
	ward: number, -- chance to raise the guard before anything comes, when stepping into danger
	brace: number, -- chance to take a guard when somebody comes within a step of striking
	backstep: number, -- chance to answer a swing, or somebody coming in, by stepping out of it
	roll: number, -- chance to answer a swing by rolling out of it, as long as it has the breath
	wary: number, -- chance to open the distance after an own blow that met nothing
	leave: number, -- and after any other attack: strike and be gone
	-- being hurt
	flinch: number, -- chance to give ground when hit
	shaken: Range, -- and for how long
	-- ground
	preferred: number, -- gap kept beyond the own reach while waiting (negative: inside it)
	yield: number, -- share of its walk at which it gives ground to somebody who comes closer than that
	walk: number, circle: number, -- share of top speed when closing in and when circling
	probe: number, -- chance, now and then while waiting, to step to the edge of its reach and back
}
-- `times` multiplies (ranges as a whole), then `plus` adds. Chances stay within 0..1.
export type Shift = { times: { [string]: number }?, plus: { [string]: number }? }
export type Personality = {
	calm: Shift, -- unhurt
	watch: number?, -- how many times as long as others it stays behind its guard; nil: 1
	hurt: Shift?, -- added little by little as the body comes apart: all of it at `hurt` = 1
}

local Personalities = {}

local CHANCES: { [string]: boolean } = {
	bold = true, yield = true,
	aggression = true, meet = true, punish = true, charge = true, chain = true, feint = true, heavy = true, mistake = true, kick = true,
	guard = true, ward = true, brace = true, backstep = true, roll = true, wary = true, leave = true, flinch = true, probe = true, walk = true, circle = true,
}
local LIMB = 0.4 -- how much one lost limb counts, against losing WHOLE of all voxels
local WHOLE = 0.35 -- share of its voxels without which a body is as hurt as it can be

Personalities.all = {
	Balanced = { calm = {} }, -- the archetype as it is written
	-- Comes in at once and keeps coming; a guard is something for others.
	Aggressive = {
		calm = {
			times = {
				aggression = 2.2, cooldown = 0.5, patience = 0.45, greet = 0.35, chain = 1.4, feint = 0.6, punish = 1.3,
				guard = 0.5, ward = 0.25, brace = 0.4, backstep = 0.3, roll = 0.6, wary = 0.2, leave = 0.4, flinch = 0.3, walk = 1.25, probe = 0.4,
			},
			plus = { preferred = -0.7, meet = 0.25, charge = 1 },
		},
	},
	-- Lets the other come, guards, and answers what it has stopped.
	Defensive = {
		calm = {
			times = {
				aggression = 0.4, cooldown = 1.3, patience = 1.8, greet = 1.7, chain = 0.6, feint = 0.6, heavy = 0.5,
				mistake = 0.6, meet = 0.6, punish = 1.5, walk = 0.85, circle = 0.8, probe = 0.4, bold = 0.45,
			},
			plus = { guard = 0.2, ward = 0.35, brace = 0.25, backstep = 0.1, wary = 0.2, preferred = 0.6 },
		},
		watch = 2.2,
	},
	-- Looks for the mistake: draws answers with feints and half steps, and takes the opening.
	Tactical = {
		calm = {
			times = { aggression = 0.7, patience = 1.35, greet = 1.2, mistake = 0.4, circle = 1.5, heavy = 1.5 },
			plus = { feint = 0.2, probe = 0.35, punish = 0.3, meet = 0.15, guard = 0.05, brace = 0.1, roll = 0.1, wary = 0.3, preferred = 0.3 },
		},
	},
	-- Keeps away, comes for an opening or when it has no way out, and runs from pain.
	Cowardly = {
		calm = {
			times = {
				aggression = 0.3, cooldown = 1.5, patience = 2, greet = 2, chain = 0.3, heavy = 0.3, meet = 0.3, probe = 0.5,
				shaken = 2.5, circle = 1.3, bold = 0.12,
			},
			plus = { backstep = 0.3, roll = 0.2, wary = 0.6, leave = 0.5, flinch = 0.5, preferred = 2.8, walk = 0.1, yield = 0.3 },
		},
		hurt = { times = { aggression = 0.6, cooldown = 1.3, shaken = 1.4 }, plus = { backstep = 0.2, preferred = 1.5 } },
	},
	-- Every wound makes it care less. It still uses only what its body can do.
	Berserker = {
		calm = {
			times = { aggression = 1.4, cooldown = 0.8, patience = 0.7, greet = 0.6, guard = 0.6, ward = 0.4, brace = 0.5, backstep = 0.3, roll = 0.5, wary = 0.4, leave = 0.5, flinch = 0.4, feint = 0.6 },
			plus = { preferred = -0.3, charge = 1 },
		},
		hurt = {
			times = { aggression = 2.5, cooldown = 0.25, patience = 0.25, guard = 0, ward = 0, brace = 0, backstep = 0, roll = 0, wary = 0, leave = 0, flinch = 0, feint = 0, probe = 0, walk = 1.4 },
			plus = { chain = 0.4, meet = 0.4, punish = 0.4, heavy = 0.15, kick = 0.3, preferred = -0.7 },
		},
	},
} :: { [string]: Personality }

-- How hurt a body is, 0..1, from the share of its voxels that are gone and the arms and legs it has lost.
function Personalities.hurt(gone: number, limbs: number): number
	return math.clamp(gone / WHOLE + limbs * LIMB, 0, 1)
end

local function shift(temper: { [string]: any }, s: Shift, share: number)
	for key, factor in s.times or {} do
		local by = 1 + (factor - 1) * share
		local value = temper[key]
		temper[key] = if type(value) == "table" then { value[1] * by, value[2] * by } else value * by
	end
	for key, amount in s.plus or {} do
		temper[key] += amount * share
	end
end

function Personalities.get(name: string): Personality
	return assert(Personalities.all[name], `there is no personality {name}`)
end

-- The temper of a fighter with this personality, hurt this much. The base is not changed.
function Personalities.temper(base: Temper, name: string, hurt: number): Temper
	local personality = Personalities.get(name)
	local temper: { [string]: any } = table.clone(base) :: any
	shift(temper, personality.calm, 1)
	if personality.hurt and hurt > 0 then
		shift(temper, personality.hurt, hurt)
	end
	for key in CHANCES do
		temper[key] = math.clamp(temper[key], 0, 1)
	end
	return temper :: any
end

return Personalities
