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
	-- 0..1, how far the struck body gives way although nothing came off it; what did is shown by the server. Below 0 it goes
	-- into the blow and throws it back.
	sway: number,
	shake: number, -- of the ground, for everybody near
}

local Feedback = {}

local function recipe(sounds: { Voice }, r: { [string]: any }): Recipe
	return {
		sounds = sounds, sparks = r.sparks or 0, chips = r.chips or 0, dust = r.dust or 0, ring = r.ring or 0, flat = r.flat,
		flash = r.flash or 0, hold = r.hold or 0, both = r.both, push = r.push or 0, back = r.back, sway = r.sway or 0, shake = r.shake or 0,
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
	-- Iron rings high, a shield is a dull thump, a guard is steel on steel that gives, two blades slide off each other.
	Armor = recipe({ voice("clash", 0.75, 1.35), voice("snap", 0.3, 1.5) }, { sparks = 14, ring = 1.2, hold = 0.05, push = 0.9, back = true, sway = 0.25 }),
	ArmorBreak = recipe({ voice("snap", 1, 0.7), voice("crush", 0.8, 1.15) }, { sparks = 12, chips = 16, dust = 10, ring = 2.4, hold = 0.08, push = 1.1, shake = 0.25 }),
	Shield = recipe({ voice("crush", 0.9, 1.25), voice("clash", 0.3, 0.7) }, { sparks = 5, dust = 8, hold = 0.07, push = 1, back = true, sway = 0.45 }),
	Blocked = recipe({ voice("clash", 0.75, 0.85), voice("step", 0.5, 0.8) }, { sparks = 10, hold = 0.06, push = 0.7, back = true, sway = 0.35 }),
	Parried = recipe({ voice("clash", 1, 1.75), voice("snap", 0.6, 1.7) }, { sparks = 18, ring = 2, flash = 1, hold = 0.12, both = true, push = 0.8, back = true, sway = -0.8 }),
	Clash = recipe({ voice("clash", 0.9, 1.15), voice("draw", 0.6, 1.5) }, { sparks = 22, flash = 0.5, hold = 0.08, both = true, push = 1, back = true, sway = 0.3 }),
	Wall = recipe({ voice("snap", 0.6, 1.05) }, { sparks = 6, dust = 6, push = 0.6, back = true }),
	Sever = recipe({ voice("cut", 1, 0.7), voice("crush", 0.75, 1.55), voice("snap", 0.7, 0.8) }, { chips = 30, dust = 5, ring = 1.6, hold = 0.14, push = 1.5, shake = 0.35 }),
	Evaded = recipe({ voice("swing", 0.8, 0.7) }, { dust = 4, hold = 0.06 }),
	Quake = recipe({ voice("quake", 1, 1), voice("crush", 0.8, 0.6) }, { dust = 30, ring = 9, flat = true, push = 0.8, shake = 1 }),
	Grab = recipe({ voice("crush", 0.7, 0.65) }, { dust = 6, hold = 0.08, push = 1.2, shake = 0.3 }),
	-- A blade that does not come through: no ring of iron, a dull end and the scrape of the blade in it, and it hangs there almost as long as when a limb comes off.
	Stuck = recipe({ voice("crush", 0.8, 0.75), voice("draw", 0.5, 0.55) }, { chips = 4, dust = 4, hold = 0.13, push = 0.9, back = true }),
	Ultimate = recipe({ voice("draw", 1, 0.6), voice("swing", 1, 0.5) }, { sparks = 12, ring = 3, flash = 0.8, push = 0.6, shake = 0.2 }),
} :: { [string]: Recipe })

-- Seconds a weapon hangs in what it struck, altogether.
function Feedback.hang(kind: string, heft: number): number
	return (Feedback.KINDS[kind] or Feedback.KINDS.Flesh).hold * (0.75 + 0.5 * heft)
end

-- The same blow with a weak touch or a full one, a light weapon (heft 0) or a heavy one (1): heavier is slower, deeper,
-- louder. after: the striker has been shown this kind of contact a moment ago and is now told the truth; what is left to show is
-- what that did not have.
local SAME = 1.6 -- two sounds of one recording are the same to an ear if their pitch differs by less than this factor
function Feedback.scaled(kind: string, power: number, heft: number, after: string?): Recipe
	local r = Feedback.KINDS[kind] or Feedback.KINDS.Flesh
	local shown = if after then Feedback.KINDS[after] or Feedback.KINDS.Flesh else nil
	local strength = 0.55 + 0.45 * math.clamp(power, 0, 1)
	local sounds: { Voice } = {}
	for _, v in r.sounds do
		local heard = false
		for _, w in if shown then shown.sounds else {} do
			heard = heard or (w.name == v.name and math.max(w.speed / v.speed, v.speed / w.speed) < SAME)
		end
		if not heard then
			table.insert(sounds, voice(v.name, math.min(1, v.volume * strength * (0.85 + 0.3 * heft)), v.speed * (1.15 - 0.3 * heft)))
		end
	end
	local function rest(name: string): number
		return math.max(0, (r :: any)[name] - (if shown then (shown :: any)[name] else 0))
	end
	local function count(n: number): number
		return math.round(n * strength)
	end
	-- thrown back is another jolt than falling in, however strong that was
	local push = if shown and r.back and not shown.back then r.push else rest("push")
	return {
		sounds = sounds, sparks = count(rest("sparks")), chips = count(rest("chips")), dust = count(rest("dust")),
		ring = r.ring * strength, flat = r.flat, flash = r.flash,
		hold = rest("hold") * (0.75 + 0.5 * heft), both = r.both,
		push = push * strength * (0.75 + 0.5 * heft), back = r.back, sway = r.sway * strength, shake = r.shake * strength,
	}
end

-- What a danger of the arena does to a body: as a blow of that weight, with a thud below it that no weapon has, so that whoever is
-- hit knows without looking that it was no opponent. What burns neither cuts nor rings. The noise of the danger itself is
-- HazardView's.
type Danger = { heft: number, burns: boolean }
local function danger(heft: number, burns: boolean?): Danger
	return { heft = heft, burns = burns == true }
end
local STONE, IRON, PRICK, BURN = danger(1), danger(0.8), danger(0.4), danger(0.3, true)
Feedback.DANGERS = table.freeze({
	Spikes = PRICK, SpikePit = PRICK, RingGate = IRON, Bulkhead = IRON, Barrier = IRON, Drum = IRON, Sweep = IRON, Press = STONE, HighPress = STONE,
	Crusher = STONE, FallingPillar = STONE, FallingStone = STONE, CrumblingGround = STONE, Ruin = STONE,
	Steam = BURN, FireVent = BURN, ElectricFloor = BURN,
} :: { [string]: Danger })
local THUD, HISS = voice("quake", 0.4, 1.7), { voice("swing", 0.8, 0.5), voice("cut", 0.35, 0.55) }
function Feedback.harmed(kind: string, power: number, by: string): Recipe
	local d = Feedback.DANGERS[by] or IRON
	local r = Feedback.scaled(kind, power, d.heft)
	if d.burns and kind ~= "Sever" then
		r.sounds, r.sparks, r.chips, r.dust, r.ring = HISS, 8, 0, 8, 0
	else
		table.insert(r.sounds, THUD)
		r.dust, r.shake = r.dust + 8, r.shake + 0.15 -- the ground had a part in it
	end
	return r
end

-- Somebody falls into an abyss: no cry, the air that closes behind them, the same each time and each time lower, from so many studs under
-- the edge. So it is told from a fall into a pit. When they are gone a dull end comes up out of the dark, ECHO studs under the edge or it
-- could not be heard. Neither blood nor iron.
Feedback.AWAY = table.freeze({ { under = 8, voice = voice("swing", 0.9, 0.62) }, { under = 20, voice = voice("swing", 0.9, 0.47) }, { under = 36, voice = voice("swing", 1, 0.35) } })
Feedback.GONE, Feedback.ECHO = table.freeze({ voice("quake", 0.45, 0.6), voice("crush", 0.35, 0.4) }), 16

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
-- A cut shown deeper than it was is not taken back; one that was deeper than shown is made up for.
local function same(guessed: string, fact: string): boolean
	return guessed == fact or (fact == "Flesh" and (guessed == "Heavy" or guessed == "Crush")) or (guessed == "Crush" and fact == "Heavy")
end
local SWINGS = 3 -- remembered; an answer about an older one is no longer waited for

type Swing = { start: number, id: number, shown: { [number]: { string } } } -- shown: kinds of contact, by body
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
	local swing: Swing = { start = start, id = id, shown = {} }
	table.insert(self.swings, 1, swing)
	if #self.swings > SWINGS then
		table.remove(self.swings)
	end
end

-- Your weapon has just touched that body on screen. False when this swing had touched it before, or the server's word on it
-- was here first: nothing is to be shown.
function Seen.guess(self: Seen, on: number, kind: string): boolean
	local newest = self.swings[1]
	if not newest or newest.shown[on] then
		return false
	end
	newest.shown[on] = { kind }
	return true
end

-- The server's word on one of your blows. swing: low byte of its action id.
-- "New": show all of it. "Rest": a contact was shown, but of another kind, the second result (the strongest,
-- if there were several): show what that did not have.
-- "Known": it is what was shown.
function Seen.fact(self: Seen, swing: number, on: number?, kind: string): ("New" | "Rest" | "Known", string?)
	local newest = self.swings[1]
	local match: Swing? = if newest and newest.id == 0 then newest else nil
	for _, s in self.swings do
		if s.id ~= 0 and s.id % 256 == swing then
			match = s
			break
		end
	end
	if not match or not on then
		return "New", nil
	end
	local shown = match.shown[on]
	if not shown then
		match.shown[on] = { kind }
		return "New", nil
	end
	local strongest = shown[1]
	for _, k in shown do
		if same(k, kind) then
			return "Known", k
		end
		strongest = if Feedback.KINDS[k].push > Feedback.KINDS[strongest].push then k else strongest
	end
	table.insert(shown, kind)
	return "Rest", strongest
end

return Feedback
