--!strict
-- Weapons as data. Boxes are in grip space (-Z points away from the hand or foot) and are the ONLY collision
-- geometry: the visible weapon is built from them, never the reverse. Times in seconds, angles in radians.

export type Box = { size: Vector3, offset: CFrame }
export type DamageProfile = {
	id: string, kind: "Cut" | "Blunt",
	damage: number, -- durability removed per contacted voxel
	minSpeed: number, -- studs/s of blade relative to the voxel; slower contact does nothing
	mass: number, impulse: number, -- striking mass and the 0..1 share of momentum passed to loose bodies
	stagger: number, -- seconds the struck fighter is staggered; 0 = only the damage matters
	maxCells: number?, -- blunt: break at most this many, first contacted first
	shove: number, -- studs/s pushed into a standing victim
	unblockable: boolean?, -- goes past a raised guard: never blocked or parried by one. A live swing still meets it.
}
export type Arc = {
	roll: number, -- swing plane: 0 = level (constant elevation), pi/2 = vertical
	from: number, to: number, -- angle in the plane at the start and end of the active window, right-hand view
	pitchMin: number, pitchMax: number, -- limits of the player's aim
	twist: number, -- torso yaw travelled during the active window
	inward: number, -- yaw of the whole arc towards the midline
}
export type Move = {
	id: string,
	startup: number, active: number, recovery: number, cooldown: number,
	cancelUntil: number, -- may be feinted while the action time is below this
	chainAt: number, -- seconds into recovery from which a buffered follow-up starts
	chainStartup: number, -- windup of a chained follow-up
	next: { string },
	arc: Arc,
	profile: DamageProfile,
}
export type Guard = {
	raise: number, lower: number,
	parryWindow: number, -- a block this soon after the guard was started is a parry
	parryStagger: number,
	-- A blade can only be on one side of a body at a time, so a guard covers a line: the side the blow comes from, as
	-- the defender sees it. Each line holds one pose per GUARD_PITCHES entry, right-hand view:
	-- { hand yaw, hand pitch, blade yaw, blade pitch, elbow bend }; positive yaw = to the right.
	lines: { [string]: { { number } } },
	blocks: { [string]: string }, -- move name -> the line that meets it, for a right-handed attacker
	default: string,
}
export type Weapon = {
	id: string, version: number,
	hands: number, -- arms needed: 0 natural (kick), 1, 2
	limbs: { string }, -- kit limbs that can use it, preferred first
	bend: number, -- elbow or knee angle while striking
	boxes: { Box },
	moves: { [string]: Move },
	openers: { string },
	guard: Guard?,
	clashRecoil: number, -- recovery after the weapon is stopped
}

local rad = math.rad

-- Aim values at which guard poses are given; between them they are interpolated.
local GUARD_PITCHES = { -0.6, -0.3, 0, 0.25, 0.5 }

-- Fitted by searching for the pose whose blade is met before the body over distance, aim and facing error.
local SWORD_LINES = {
	Left = {
		{ -1.32, -0.09, -1.21, -1.34, 0.10 },
		{ -1.33, 0.11, -1.35, -0.59, 0.10 },
		{ -1.14, -0.09, -1.96, 0.12, 1.35 },
		{ -0.87, 0.76, -1.68, -0.19, 0.10 },
		{ -0.76, 0.91, -1.64, -0.10, 0.10 },
	},
	Right = {
		{ -0.54, 0.31, 1.70, -1.46, 1.76 },
		{ -0.01, 1.12, 1.85, -1.55, 0.65 },
		{ -0.11, 1.25, 1.66, -1.55, 0.48 },
		{ -0.23, 1.17, 1.56, -1.22, 0.31 },
		{ -0.52, 0.99, 1.38, -0.15, 0.25 },
	},
	High = {
		{ 0.06, 0.52, -2.01, 0.03, 0.73 },
		{ 0.40, 1.19, -1.42, 0.55, 1.07 },
		{ -0.11, 0.63, -2.41, 0.83, 0.19 },
		{ 0.52, 0.95, -1.82, 0.56, 0.59 },
		{ -0.27, 1.11, -1.81, 0.68, 0.64 },
	},
}
-- The greatsword borrows these poses; they were fitted with the sword only and are UNFITTED for a longer blade.
local SWORD_BLOCKS = { Slash = "Left", Backslash = "Right", Chop = "High" }

local SWORD_CUT: DamageProfile = { id = "SwordCut", kind = "Cut", damage = 1, minSpeed = 12, mass = 2, impulse = 0.8, stagger = 0, shove = 0 }
local GREAT_CUT: DamageProfile = { id = "GreatCut", kind = "Cut", damage = 2, minSpeed = 12, mass = 5, impulse = 0.9, stagger = 0, shove = 4 }
local BOOT: DamageProfile = { id = "Boot", kind = "Blunt", damage = 1, minSpeed = 6, mass = 6, impulse = 1, stagger = 0.4, maxCells = 6, shove = 12, unblockable = true }

local Weapons = {}

-- For scripted paths (lab and tests): every contact counts, however slow.
Weapons.SCRIPTED = { id = "Scripted", kind = "Cut", damage = 1, minSpeed = 0, mass = 2, impulse = 0.8, stagger = 0, shove = 0 } :: DamageProfile

local function arc(roll: number, from: number, to: number, twist: number, pitchMin: number?, pitchMax: number?, inward: number?): Arc
	return { roll = roll, from = rad(from), to = rad(to), twist = twist, pitchMin = rad(pitchMin or -55), pitchMax = rad(pitchMax or 35), inward = rad(inward or 0) }
end

local function move(id: string, startup: number, active: number, recovery: number, chainAt: number, chainStartup: number, next: { string }, a: Arc, profile: DamageProfile): Move
	return {
		id = id, startup = startup, active = active, recovery = recovery, cooldown = 0,
		cancelUntil = startup * 0.6, chainAt = chainAt, chainStartup = chainStartup, next = next, arc = a, profile = profile,
	}
end

Weapons.all = {
	Sword = {
		id = "Sword", version = 1, hands = 1, limbs = { "RightArm", "LeftArm" }, bend = 0.15,
		boxes = { { size = Vector3.new(0.4, 0.1, 3.2), offset = CFrame.new(0, 0, -1.9) } },
		moves = {
			Slash = move("Slash", 0.25, 0.15, 0.35, 0.1, 0.16, { "Backslash", "Chop" }, arc(0, 75, -75, 0.9), SWORD_CUT),
			Backslash = move("Backslash", 0.25, 0.15, 0.35, 0.1, 0.16, { "Slash", "Chop" }, arc(0, -75, 75, 0.9), SWORD_CUT),
			Chop = move("Chop", 0.3, 0.15, 0.4, 0.12, 0.2, { "Slash" }, arc(math.pi / 2, 75, -75, 0, nil, nil, 15), SWORD_CUT),
		},
		openers = { "Slash", "Backslash", "Chop" },
		guard = { raise = 0.12, lower = 0.12, parryWindow = 0.22, parryStagger = 0.7, lines = SWORD_LINES, blocks = SWORD_BLOCKS, default = "Left" },
		clashRecoil = 0.45,
	},
	-- Data only for now: proves two-handed eligibility, reach and timing are not sword constants.
	Greatsword = {
		id = "Greatsword", version = 1, hands = 2, limbs = { "RightArm", "LeftArm" }, bend = 0.15,
		boxes = { { size = Vector3.new(0.55, 0.14, 4.4), offset = CFrame.new(0, 0, -2.5) } },
		moves = {
			Slash = move("Slash", 0.45, 0.2, 0.55, 0.2, 0.3, { "Chop" }, arc(0, 75, -75, 1.1), GREAT_CUT),
			Chop = move("Chop", 0.5, 0.2, 0.6, 0.2, 0.3, { "Slash" }, arc(math.pi / 2, 80, -75, 0, nil, nil, 15), GREAT_CUT),
		},
		openers = { "Slash", "Chop" },
		guard = { raise = 0.2, lower = 0.18, parryWindow = 0.25, parryStagger = 0.8, lines = SWORD_LINES, blocks = SWORD_BLOCKS, default = "Left" },
		clashRecoil = 0.55,
	},
	-- A kick is a weapon on a foot: same type, same sweep.
	Kick = {
		id = "Kick", version = 1, hands = 0, limbs = { "RightLeg", "LeftLeg" }, bend = -0.15,
		boxes = { { size = Vector3.new(0.7, 0.7, 0.55), offset = CFrame.new(0, 0, -0.05) } },
		moves = { Kick = move("Kick", 0.3, 0.12, 0.4, 0.2, 0.3, {}, arc(math.pi / 2, -35, 25, 0, -35, 35, 14), BOOT) },
		openers = { "Kick" },
		clashRecoil = 0.4,
	},
} :: { [string]: Weapon }

function Weapons.get(id: string): Weapon
	return assert(Weapons.all[id], `unknown weapon {id}`)
end

local OPPOSITE: { [string]: string } = { Left = "Right", Right = "Left" }

-- The line that meets a move, given the hand (side +1 right, -1 left) the attacker swings it with.
function Weapons.guardAgainst(w: Weapon, move: string, attackerSide: number): string?
	local guard = w.guard
	local line = guard and guard.blocks[move]
	if line and attackerSide < 0 then
		return OPPOSITE[line] or line
	end
	return line
end

-- { hand yaw, hand pitch, blade yaw, blade pitch, bend } of a line at an aim, for the hand on `side`.
function Weapons.guardPose(w: Weapon, line: string, pitch: number, side: number): (number, number, number, number, number)
	local guard = w.guard :: Guard
	if side < 0 then
		line = OPPOSITE[line] or line
	end
	local knots = guard.lines[line]
	pitch = math.clamp(pitch, GUARD_PITCHES[1], GUARD_PITCHES[#GUARD_PITCHES])
	local i = 1
	while i < #GUARD_PITCHES - 1 and pitch > GUARD_PITCHES[i + 1] do
		i += 1
	end
	local k = (pitch - GUARD_PITCHES[i]) / (GUARD_PITCHES[i + 1] - GUARD_PITCHES[i])
	local a, b = knots[i], knots[i + 1]
	local function at(j: number): number
		return a[j] + (b[j] - a[j]) * k
	end
	return side * at(1), at(2), side * at(3), at(4), at(5)
end

function Weapons.duration(m: Move): number
	return m.startup + m.active + m.recovery
end

-- Nearest and farthest the boxes reach from the shoulder or hip when the limb (of this length) is straight along them.
function Weapons.reach(w: Weapon, limbLength: number): (number, number)
	local near, far = math.huge, 0
	for _, b in w.boxes do
		local along = limbLength - b.offset.Position.Z
		near = math.min(near, along - b.size.Z / 2)
		far = math.max(far, along + b.size.Z / 2)
	end
	return near, far
end

local function positive(x: number, what: string)
	assert(x > 0 and x < math.huge, `{what} must be a positive finite number`)
end

function Weapons.validate(w: Weapon)
	assert(w.hands == 0 or w.hands == 1 or w.hands == 2, `{w.id}: hands`)
	assert(#w.limbs >= 1 and #w.boxes >= 1 and #w.openers >= 1, `{w.id}: needs a limb, a box and an opener`)
	positive(w.clashRecoil, `{w.id}.clashRecoil`)
	for _, b in w.boxes do
		positive(math.min(b.size.X, b.size.Y, b.size.Z), `{w.id} box size`)
	end
	for _, id in w.openers do
		assert(w.moves[id], `{w.id}: opener {id} is not a move`)
	end
	for key, m in w.moves do
		local name = `{w.id}.{key}`
		assert(m.id == key, `{name}: id differs from its key`)
		positive(m.startup, name); positive(m.active, name); positive(m.recovery, name); positive(m.chainStartup, name)
		-- latency compensation starts an attack up to 60 ms in; that must never skip into the active window
		assert(m.startup > 0.06 and m.chainStartup > 0.06, `{name}: windup must exceed the latency allowance`)
		assert(m.cooldown >= 0 and m.cancelUntil >= 0 and m.cancelUntil <= m.startup, `{name}: cooldown or cancelUntil`)
		assert(m.chainAt >= 0 and m.chainAt <= m.recovery, `{name}: chainAt`)
		assert(m.arc.pitchMin <= m.arc.pitchMax and m.arc.from ~= m.arc.to, `{name}: arc`)
		positive(m.profile.damage, name)
		for _, follow in m.next do
			assert(w.moves[follow], `{name}: follow-up {follow} is not a move`)
		end
	end
	local g = w.guard
	if g then
		positive(g.raise, w.id); positive(g.lower, w.id); positive(g.parryStagger, w.id)
		assert(g.lines[g.default], `{w.id}: default guard line`)
		for line, knots in g.lines do
			assert(#knots == #GUARD_PITCHES, `{w.id}.{line}: one pose per guard pitch`)
			for _, pose in knots do
				assert(#pose == 5, `{w.id}.{line}: a pose is five numbers`)
			end
		end
		for move, line in g.blocks do
			assert(g.lines[line], `{w.id}: blocks {move} with {line}`) -- the move is the attacker's, not this weapon's
		end
	end
end

return Weapons
