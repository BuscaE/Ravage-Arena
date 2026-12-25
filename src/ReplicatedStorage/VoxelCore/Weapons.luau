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
}
export type Arc = {
	roll: number, -- swing plane: 0 = level (constant elevation), pi/2 = vertical
	from: number, to: number, -- angle in the plane at the start and end of the active window, right-hand view
	pitchMin: number, pitchMax: number, -- limits of the player's aim
	twist: number, -- torso yaw travelled during the active window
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
	armYaw: number, armPitch: number, -- where the hand is held, right-hand view (positive yaw = to the right)
	bladeYaw: number, bladePitch: number, -- where the weapon points from there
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

local SWORD_CUT: DamageProfile = { id = "SwordCut", kind = "Cut", damage = 1, minSpeed = 12, mass = 2, impulse = 0.8, stagger = 0, shove = 0 }
local GREAT_CUT: DamageProfile = { id = "GreatCut", kind = "Cut", damage = 2, minSpeed = 12, mass = 5, impulse = 0.9, stagger = 0, shove = 4 }
local BOOT: DamageProfile = { id = "Boot", kind = "Blunt", damage = 1, minSpeed = 6, mass = 6, impulse = 1, stagger = 0.4, maxCells = 6, shove = 12 }

local Weapons = {}

-- For scripted paths (lab and tests): every contact counts, however slow.
Weapons.SCRIPTED = { id = "Scripted", kind = "Cut", damage = 1, minSpeed = 0, mass = 2, impulse = 0.8, stagger = 0, shove = 0 } :: DamageProfile

local function arc(roll: number, from: number, to: number, twist: number, pitchMin: number?, pitchMax: number?): Arc
	return { roll = roll, from = rad(from), to = rad(to), twist = twist, pitchMin = rad(pitchMin or -55), pitchMax = rad(pitchMax or 35) }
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
			Chop = move("Chop", 0.3, 0.15, 0.4, 0.12, 0.2, { "Slash" }, arc(math.pi / 2, 75, -75, 0), SWORD_CUT),
		},
		openers = { "Slash", "Backslash", "Chop" },
		guard = { raise = 0.12, lower = 0.12, parryWindow = 0.22, parryStagger = 0.7, armYaw = -0.1, armPitch = -0.35, bladeYaw = -0.9, bladePitch = 0.95 },
		clashRecoil = 0.45,
	},
	-- Data only for now: proves two-handed eligibility, reach and timing are not sword constants.
	Greatsword = {
		id = "Greatsword", version = 1, hands = 2, limbs = { "RightArm", "LeftArm" }, bend = 0.15,
		boxes = { { size = Vector3.new(0.55, 0.14, 4.4), offset = CFrame.new(0, 0, -2.5) } },
		moves = {
			Slash = move("Slash", 0.45, 0.2, 0.55, 0.2, 0.3, { "Chop" }, arc(0, 75, -75, 1.1), GREAT_CUT),
			Chop = move("Chop", 0.5, 0.2, 0.6, 0.2, 0.3, { "Slash" }, arc(math.pi / 2, 80, -75, 0), GREAT_CUT),
		},
		openers = { "Slash", "Chop" },
		guard = { raise = 0.2, lower = 0.18, parryWindow = 0.25, parryStagger = 0.8, armYaw = -0.2, armPitch = -0.4, bladeYaw = -0.8, bladePitch = 1.05 },
		clashRecoil = 0.55,
	},
	-- A kick is a weapon on a foot: same type, same sweep.
	Kick = {
		id = "Kick", version = 1, hands = 0, limbs = { "RightLeg", "LeftLeg" }, bend = -0.15,
		boxes = { { size = Vector3.new(0.7, 0.7, 0.55), offset = CFrame.new(0, 0, -0.05) } },
		moves = { Kick = move("Kick", 0.3, 0.12, 0.4, 0.2, 0.3, {}, arc(math.pi / 2, -35, 25, 0, -35, 35), BOOT) },
		openers = { "Kick" },
		clashRecoil = 0.4,
	},
} :: { [string]: Weapon }

function Weapons.get(id: string): Weapon
	return assert(Weapons.all[id], `unknown weapon {id}`)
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
	end
end

return Weapons
