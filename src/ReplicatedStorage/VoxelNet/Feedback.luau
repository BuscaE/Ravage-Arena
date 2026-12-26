--!strict
-- What every kind of blow looks, sounds and feels like, as data, and which part of it a client has shown already because it
-- saw the blow before the server spoke. Pure: CombatFeel, CombatEffects and CombatSound carry it out.

export type Voice = { name: string, volume: number, speed: number }
export type Recipe = {
	sounds: { Voice },
	sparks: number, chips: number, dust: number, -- particles at full power; chips have the colour of what was struck
	ring: number, flat: boolean?, -- studs the shock wave reaches; flat: along the ground
	flash: number, -- 0..1
	hold: number, both: boolean?, -- seconds the weapon hangs where it struck; both: the other one too
	push: number, back: boolean?, -- how hard the camera of those two is jolted; back: the striker is thrown back
	shake: number, -- of the ground, for everybody near
}

local Feedback = {}

local function recipe(sounds: { Voice }, r: { [string]: any }): Recipe
	return {
		sounds = sounds, sparks = r.sparks or 0, chips = r.chips or 0, dust = r.dust or 0, ring = r.ring or 0, flat = r.flat,
		flash = r.flash or 0, hold = r.hold or 0, both = r.both, push = r.push or 0, back = r.back, shake = r.shake or 0,
	}
end
local function voice(name: string, volume: number, speed: number): Voice
	return { name = name, volume = volume, speed = speed }
end

-- The recordings: Roblox's own public ones, and two that ship with the engine.
Feedback.SOUNDS = table.freeze({
	swing = { id = "rbxassetid://12222200", voices = 4 }, -- swoosh
	cut = { id = "rbxassetid://12222152", voices = 4 }, -- splat
	crush = { id = "rbxassetid://12221984", voices = 3 }, -- collide
	clash = { id = "rbxassetid://12222216", voices = 4 }, -- swordslash
	draw = { id = "rbxassetid://12222225", voices = 2 }, -- unsheath
	snap = { id = "rbxassetid://12222140", voices = 3 }, -- snap
	step = { id = "rbxasset://sounds/action_jump_land.mp3", voices = 6 },
	quake = { id = "rbxasset://sounds/impact_explosion_03.mp3", voices = 2 },
})

-- One line per Protocol.IMPACTS. Flesh is quiet on purpose: chips and wounds come from what the body really lost.
Feedback.KINDS = table.freeze({
	Flesh = recipe({ voice("cut", 0.7, 1.15) }, { sparks = 3, hold = 0.045, push = 0.5 }),
	Heavy = recipe({ voice("cut", 0.9, 0.85), voice("crush", 0.45, 1.3) }, { sparks = 5, dust = 3, hold = 0.09, push = 1 }),
	Crush = recipe({ voice("crush", 1, 0.9) }, { sparks = 2, dust = 10, hold = 0.11, push = 1.3, shake = 0.15 }),
	Armor = recipe({ voice("clash", 0.75, 1.35), voice("snap", 0.3, 1.5) }, { sparks = 16, ring = 1.2, hold = 0.03, push = 0.9, back = true }),
	ArmorBreak = recipe({ voice("snap", 1, 0.7), voice("crush", 0.8, 1.15) }, { sparks = 12, chips = 16, dust = 10, ring = 2.4, hold = 0.08, push = 1.1, shake = 0.25 }),
	Shield = recipe({ voice("crush", 0.7, 1.5), voice("clash", 0.4, 0.8) }, { sparks = 8, dust = 5, hold = 0.05, push = 0.8, back = true }),
	Blocked = recipe({ voice("clash", 0.6, 0.95) }, { sparks = 9, hold = 0.04, push = 0.6, back = true }),
	Parried = recipe({ voice("clash", 1, 1.75), voice("snap", 0.6, 1.7) }, { sparks = 18, ring = 2, flash = 1, hold = 0.12, both = true, push = 0.8, back = true }),
	Clash = recipe({ voice("clash", 0.9, 1.1) }, { sparks = 18, flash = 0.4, hold = 0.06, both = true, push = 1, back = true }),
	Wall = recipe({ voice("snap", 0.6, 1.05) }, { sparks = 6, dust = 6, push = 0.6, back = true }),
	Sever = recipe({ voice("cut", 1, 0.7), voice("crush", 0.75, 1.55), voice("snap", 0.7, 0.8) }, { chips = 30, dust = 5, ring = 1.6, hold = 0.14, push = 1.5, shake = 0.35 }),
	Evaded = recipe({ voice("swing", 0.8, 0.7) }, { dust = 4, hold = 0.06 }),
	Quake = recipe({ voice("quake", 1, 1), voice("crush", 0.8, 0.6) }, { dust = 30, ring = 9, flat = true, push = 0.8, shake = 1 }),
	Grab = recipe({ voice("crush", 0.7, 0.65) }, { dust = 6, hold = 0.08, push = 1.2, shake = 0.3 }),
	-- A blade that does not come through: no ring of iron, a dull end of the cut, and it hangs there almost as long as when a limb comes off.
	Stuck = recipe({ voice("crush", 0.8, 0.75), voice("cut", 0.6, 0.6) }, { chips = 4, dust = 4, hold = 0.13, push = 0.9, back = true }),
	Ultimate = recipe({ voice("draw", 1, 0.6), voice("swing", 1, 0.5) }, { sparks = 12, ring = 3, flash = 0.8, push = 0.6, shake = 0.2 }),
} :: { [string]: Recipe })

-- The same blow with a weak touch or a full one, a light weapon (heft 0) or a heavy one (1): heavier is slower, deeper,
-- louder. repeated: the striker has seen the contact already, so nothing hangs or jolts a second time.
function Feedback.scaled(kind: string, power: number, heft: number, repeated: boolean?): Recipe
	local r = Feedback.KINDS[kind] or Feedback.KINDS.Flesh
	local strength = 0.55 + 0.45 * math.clamp(power, 0, 1)
	local sounds = {}
	for i, v in r.sounds do
		sounds[i] = voice(v.name, math.min(1, v.volume * strength * (0.85 + 0.3 * heft)), v.speed * (1.15 - 0.3 * heft))
	end
	local function count(n: number): number
		return math.round(n * strength)
	end
	return {
		sounds = sounds, sparks = count(r.sparks), chips = count(r.chips), dust = count(r.dust),
		ring = r.ring * strength, flat = r.flat, flash = r.flash,
		hold = if repeated then 0 else r.hold * (0.75 + 0.5 * heft), both = r.both,
		push = if repeated then 0 else r.push * strength * (0.75 + 0.5 * heft), back = r.back, shake = r.shake * strength,
	}
end

-- How heavy a body sounds when it sets a foot down: 0 a man, 1 a giant. volume: cubic studs.
Feedback.MAN = 11 -- cubic studs of the player's body
function Feedback.weight(volume: number): number
	return math.clamp((volume - Feedback.MAN) / (4 * Feedback.MAN), 0, 1)
end

-- What it looks and sounds like when a limb of such a body comes down. walk: 0 standing .. 1 on the way. A giant is felt
-- before it is seen: shake is a share of a quake's, for whoever stands beside it.
export type Step = { volume: number, speed: number, dust: number, shake: number }
function Feedback.step(heavy: number, walk: number): Step
	return {
		volume = (0.12 + 0.5 * heavy) * walk, speed = 1.35 - 0.7 * heavy,
		dust = if heavy > 0.3 then math.round(2 + 6 * heavy) else 0, shake = 0.36 * heavy * walk,
	}
end
-- And when all of its weight comes down at once.
function Feedback.crash(heavy: number): Recipe
	return recipe({ voice("crush", 0.35 + 0.6 * heavy, 0.95 - 0.4 * heavy) }, { dust = math.round(8 + 14 * heavy), ring = 5 * heavy, flat = true, shake = 0.7 * heavy })
end

-- Has a limb come down since the last look? was, now: how far (share of a cycle) its last beat lay back then and lies back now.
-- A beat that wavers to and fro is not a second one. Second result: what to remember.
function Feedback.landed(was: number?, now: number): (boolean, number)
	if not was then
		return false, now
	elseif now - was > 0.5 then
		return false, was
	end
	return was - now > 0.5, now
end

-- What a client saw of its own swings before the server told it -------------------------------------------------------
-- A guess and a fact of one family are the same thing to eye and ear, so the fact is not shown again.
local FAMILY: { [string]: string } = {
	Flesh = "Flesh", Heavy = "Flesh", Crush = "Flesh", Armor = "Iron", Shield = "Iron", Blocked = "Iron",
}
local SWINGS = 3 -- remembered; an answer about an older one is no longer waited for

type Swing = { start: number, id: number, guessed: { [number]: string } }
type Fields = { swings: { Swing } } -- the newest first
local Seen = {}
Seen.__index = Seen
export type Seen = typeof(setmetatable({} :: Fields, Seen))

function Feedback.seen(): Seen
	return setmetatable({ swings = {} } :: Fields, Seen)
end

-- Your swing on screen: when it started, and its action id once the server has given it one (0 before).
function Seen.swing(self: Seen, start: number, id: number)
	local newest = self.swings[1]
	if newest and newest.start == start then
		newest.id = id
		return
	end
	local swing: Swing = { start = start, id = id, guessed = {} }
	table.insert(self.swings, 1, swing)
	if #self.swings > SWINGS then
		table.remove(self.swings)
	end
end

-- Your weapon has just touched that body on screen. False when this swing had touched it before, or the server's word on it
-- was here first: nothing is to be shown.
function Seen.guess(self: Seen, on: number, kind: string): boolean
	local newest = self.swings[1]
	if not newest or newest.guessed[on] then
		return false
	end
	newest.guessed[on] = kind
	return true
end

-- The server's word on one of your blows. swing: low byte of its action id.
-- "New": show all of it. "Rest": the contact was shown, but it was of another kind: show it without the hit-stop.
-- "Known": it is what was shown.
function Seen.fact(self: Seen, swing: number, on: number?, kind: string): "New" | "Rest" | "Known"
	local newest = self.swings[1]
	local match: Swing? = if newest and newest.id == 0 then newest else nil
	for _, s in self.swings do
		if s.id ~= 0 and s.id % 256 == swing then
			match = s
			break
		end
	end
	local guessed = if match and on then match.guessed[on] else nil
	if not guessed then
		if match and on then
			match.guessed[on] = kind
		end
		return "New"
	end
	local family = FAMILY[kind]
	return if family and FAMILY[guessed] == family then "Known" else "Rest"
end

return Feedback
