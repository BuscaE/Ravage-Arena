--!strict
-- Weapons as data. Boxes are in grip space (-Z points away from the hand or foot) and are the ONLY collision
-- geometry: the visible weapon is built from them, never the reverse. Times in seconds, angles in radians.

export type Box = { size: Vector3, offset: CFrame }
export type DamageProfile = {
	id: string, kind: "Cut" | "Blunt",
	damage: number, -- durability removed per contacted voxel: flesh has 100, armour more (toughness of its paint)
	minSpeed: number, -- studs/s of blade relative to the voxel; slower contact does nothing
	mass: number, impulse: number, -- striking mass and the 0..1 share of momentum passed to loose bodies
	stagger: number, -- seconds the struck fighter is staggered; 0 = only the damage matters
	maxCells: number?, -- break at most this many, first contacted first
	shove: number, -- studs/s pushed into a standing victim
	unblockable: boolean?, -- goes past a raised guard: never blocked or parried by one. A live swing still meets it.
	impact: Impact?, -- a blunt weapon's head: resolved by VoxelCore.Impact instead of per contact
	stops: boolean?, -- the swing ends at the first body it hits instead of passing through
	jars: number?, -- seconds for which it staggers everybody whom it harms, whatever they weigh
	fells: boolean?, -- whoever is harmed by it and is no giant is thrown off their feet instead of staggered
	-- Of a blade: square studs of flesh it goes through in one body whose flesh clings to it (Anatomy.clings), before it sticks.
	-- Every voxel the edge touches counts with one of its faces. nil: nothing but armour ever holds it.
	depth: number?,
	dent: Dent?, -- of a heavy blade
}
-- What a heavy blade does to the iron that holds it: `bite`, seconds in which it still cracks what it meets, instead of
-- Config.BladeBite; `around`, studs of the plates beside the edge that crack with those it meets.
export type Dent = { bite: number, around: number }
-- How a blunt blow is spent. Distances in studs from the first contact, so they do not depend on the voxel size.
export type Impact = {
	window: number, -- seconds after the first contact in which contacts still belong to the blow; later ones are ignored
	core: number, -- crushed (destroyed) within this distance of the contact patch
	reach: number, -- cracked, less and less, out to this distance
	cost: number, -- energy (0.5 * mass * speed^2) per cubic stud crushed; it bounds the whole blow
	most: number, -- cubic studs crushed at most: a head cannot displace more than its own volume
	limit: number?, -- cubic studs the whole blow is worth at most, cracks included; nil: whatever its energy pays for
}
export type Arc = {
	roll: number, -- swing plane: 0 = level (constant elevation), pi/2 = vertical
	from: number, to: number, -- angle in the plane at the start and end of the active window, right-hand view
	pitchMin: number, pitchMax: number, -- limits of the player's aim
	twist: number, -- torso yaw travelled during the active window
	inward: number, -- yaw of the whole arc towards the midline
}
-- A straight stab instead of a swing: the weapon points along the aim and the grip travels along it. `arc` then only
-- limits the aim. Distances in studs from the shoulder, along the aim.
export type Thrust = { from: number, to: number }
-- What reaches beyond the weapon when a blow comes down: everybody on the ground within `radius` of the point.
export type Quake = { radius: number, stagger: number, shove: number, knockdown: boolean? }
-- A blow that takes hold of the first body it meets instead of harming it. It turns by itself into another move of the same
-- weapon, which carries the body through its windup and throws it (Locomotion.THROW).
export type Grab = { into: string }
-- A blow with the whole body, which runs or leaps straight ahead through its active window, whatever its legs want: studs, and
-- how high its feet get. crash: seconds it staggers when something solid ends that. The boxes of such a move are in the frame of the
-- body, from the ground between its feet, and not in that of a hand.
-- climb: it goes up a wall while it warns, and leaps from there.
export type Rush = { distance: number, lift: number, crash: number, climb: Climb? }
-- height: studs its feet get above the ground. gap: studs between the wall and the middle of a body that stands beside it.
export type Climb = { height: number, gap: number }
-- opens: share of its active window at which the hand lets go. breaks: cubic studs cut out of the arm that open it before.
export type Throws = { opens: number, breaks: number }
-- A move that needs a full meter. Every number is tuned here and nowhere else.
export type Wave = { kind: "Wave", speed: number, range: number, size: Vector3, targets: number }
export type Dash = { kind: "Dash", distance: number } -- covered in the active window; untouchable exactly that long
-- rise, time, sink: seconds to grow, at full size, to shrink. aim: added to the pitch of its blows, because an arc that rises
-- a little passes over everybody's head at ten times the length. scale is the size of the head (the first box) and the length
-- of the rest; `shaft` how many times as thick the rest becomes: in full it would hide its own wielder.
export type Grow = { kind: "Grow", scale: number, shaft: number, rise: number, time: number, sink: number, aim: number }
export type Ultimate = Wave | Dash | Grow
export type Move = {
	id: string,
	startup: number, active: number, recovery: number, cooldown: number,
	cancelUntil: number, -- may be feinted while the action time is below this
	chainAt: number, -- seconds into recovery from which a buffered follow-up starts
	chainStartup: number, -- windup of a chained follow-up
	next: { string },
	arc: Arc,
	profile: DamageProfile,
	lunge: number?, -- studs the attacker steps forward (< 0: back), from late windup to the end of the active window
	ease: number?, -- above 1 the blade starts the active window slower and ends it faster (Weapons.progress)
	windup: number?, -- radians the blade is drawn back beyond arc.from during the windup; back at arc.from when active starts
	follow: number?, -- radians it carries on past arc.to in recovery, unless the swing was stopped
	limb: string?, -- struck with this limb only (one of a pair of blades, a claw); nil: the hand that holds the weapon
	limbs: { string }?, -- of a natural weapon: struck with one of these instead of the weapon's own (a stomp, a bite)
	boxes: { Box }?, -- the part of the weapon this move strikes with; nil: all of it
	light: boolean?, -- a quick cut that nobody can answer once it has begun: what holds against the first of these is up to the body
	firm: number?, -- cubic studs of wound that it takes to break this blow, if that is more than the body behind it needs
	thrust: Thrust?, quake: Quake?, grab: Grab?, throws: Throws?, rush: Rush?, ultimate: Ultimate?,
}
export type Guard = {
	raise: number, lower: number,
	parryWindow: number, -- a block this soon after the guard was started is a parry; it stands only after `raise`, see PARRY
	parryStagger: number,
	-- A blade can only be on one side of a body at a time, so a guard covers a line: the side the blow comes from, as
	-- the defender sees it. Each line holds one pose per GUARD_PITCHES entry, right-hand view:
	-- { hand yaw, hand pitch, blade yaw, blade pitch, elbow bend }; positive yaw = to the right. Of something strapped to the
	-- arm the first pair counts from the shoulder as the body behind it has turned it, the second is where its outer side
	-- faces, and positive = outward.
	lines: { [string]: { { number } } },
	blocks: { [string]: string }, -- move name -> the line that meets it, for a right-handed attacker
	default: string,
	-- Of a guard that does not go over to the other side: the line a blade would need there. Blows it would meet get in.
	open: string?,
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
	clashWeight: number?, -- how hard it knocks a weapon back and resists being knocked (default 1)
	slots: { Primary: string, Secondary: string, Heavy: string }?, -- the move each attack input starts
	offhand: number?, -- studs behind the main grip where a free second hand holds the handle
	dual: boolean?, -- one in each hand: a lost arm takes its own blade with it and the other fights on
	strapped: CFrame?, -- fixed to the limb: its grip in the rest space of the limb's lower bone, whatever the wrist does
	needs: string?, -- a plate of the body (Integrity.Status.plates) it is made of: a shield that has fallen off strikes nobody
	ultimate: string?, -- the move a full meter allows
	charge: number?, -- share of the meter per cubic stud of body this weapon destroys (Vitals)
	heft: number?, -- 0 light .. 1 heavy, for effects and body animation
	flesh: boolean?, -- a limb: a blade that meets it goes into it, only a guard stops it
	-- The move that takes the place of all others for a body without an arm that could hold anything. Nobody else gets it.
	armless: string?,
}

local MonsterWeapons = require(script.Parent.MonsterWeapons)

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
local SWORD_BLOCKS = {
	Slash = "Left", Backslash = "Right", Chop = "High",
	Kesa = "Left", Rise = "Right", Crosscut = "Left", Swing = "Left", Smash = "High",
}

-- BEGIN fitted guard tables
-- Per weapon, fitted against the strikes of the kit characters. Diagonal meets the katana's Kesa, which no
-- other line reaches. The '...Off' lines are for attacker and defender using different hands.
local LONGSWORD_LINES = {
	Left = {
		{ -1.21, -0.87, -2.19, 0.13, 0.10 },
		{ -1.28, -0.89, -2.18, 0.46, 0.47 },
		{ -1.48, -0.63, -2.50, 0.91, 0.16 },
		{ -1.53, -0.62, -2.60, 1.11, 0.23 },
		{ -1.55, -0.59, -2.36, 0.97, 0.10 },
	},
	Right = {
		{ 0.35, -0.18, 1.32, -1.55, 1.76 },
		{ 0.23, 0.82, 1.31, -1.55, 1.19 },
		{ 0.42, 0.93, 0.99, -1.55, 0.67 },
		{ 0.17, 0.73, 1.28, -1.55, 0.79 },
		{ 0.76, 1.35, 1.41, -1.08, 0.92 },
	},
	High = {
		{ 0.31, 0.89, -1.46, 0.28, 0.47 },
		{ 0.29, 0.89, -1.42, 0.31, 0.46 },
		{ 0.36, 0.92, -1.37, 0.42, 0.47 },
		{ 0.28, 0.96, -1.35, 0.33, 0.47 },
		{ 0.30, 1.02, -1.40, 0.31, 0.47 },
	},
	Diagonal = {
		{ -1.39, 0.53, -2.60, -0.86, 1.02 },
		{ -1.16, 0.87, -2.60, -0.71, 0.60 },
		{ -1.22, 1.03, -2.27, -0.30, 0.41 },
		{ -1.12, 1.30, -2.09, -0.53, 0.35 },
		{ -0.99, 1.33, -1.87, -0.34, 0.33 },
	},
	DiagonalOff = {
		{ 0.19, 0.87, 1.77, -0.65, 0.28 },
		{ -0.15, 0.83, 2.07, -0.69, 0.35 },
		{ -0.44, 1.03, 2.01, -0.33, 0.35 },
		{ -0.36, 1.01, 1.60, -0.28, 0.35 },
		{ 0.17, 1.09, 1.52, -0.29, 0.36 },
	},
	LeftOff = {
		{ -1.60, -0.21, -0.94, -1.50, 0.38 },
		{ -1.60, 0.00, -0.93, -1.53, 0.38 },
		{ -1.54, 0.18, -1.01, -1.55, 0.53 },
		{ -1.60, 0.64, -1.46, -1.39, 0.48 },
		{ -1.60, 0.49, -1.21, -1.14, 0.45 },
	},
	RightOff = {
		{ 0.86, -0.02, 1.36, -1.38, 0.73 },
		{ 0.71, 0.35, 1.53, -1.17, 0.81 },
		{ 0.73, 0.61, 1.44, -0.90, 0.73 },
		{ 0.22, 0.84, 1.07, -0.71, 0.80 },
		{ 0.32, 0.97, 1.26, -1.06, 0.81 },
	},
	HighOff = {
		{ 0.38, 0.85, -1.47, 0.39, 0.44 },
		{ 0.41, 0.97, -1.22, 0.38, 0.46 },
		{ 0.42, 0.98, -1.16, 0.52, 0.39 },
		{ 0.27, 0.92, -1.37, 0.40, 0.47 },
		{ 0.30, 1.08, -1.42, 0.32, 0.47 },
	},
}
local TWINBLADES_LINES = {
	Left = {
		{ -1.21, -0.87, -2.19, 0.13, 0.10 },
		{ -1.28, -0.89, -2.18, 0.46, 0.47 },
		{ -1.48, -0.63, -2.50, 0.91, 0.16 },
		{ -1.53, -0.62, -2.60, 1.11, 0.23 },
		{ -1.55, -0.59, -2.36, 0.97, 0.10 },
	},
	Right = {
		{ 0.35, -0.18, 1.32, -1.55, 1.76 },
		{ 0.23, 0.82, 1.31, -1.55, 1.19 },
		{ 0.42, 0.93, 0.99, -1.55, 0.67 },
		{ 0.17, 0.73, 1.28, -1.55, 0.79 },
		{ 0.76, 1.35, 1.41, -1.08, 0.92 },
	},
	High = {
		{ 0.31, 0.89, -1.46, 0.28, 0.47 },
		{ 0.29, 0.89, -1.42, 0.31, 0.46 },
		{ 0.36, 0.92, -1.37, 0.42, 0.47 },
		{ 0.28, 0.96, -1.35, 0.33, 0.47 },
		{ 0.30, 1.02, -1.40, 0.31, 0.47 },
	},
	Diagonal = {
		{ -1.39, 0.53, -2.60, -0.86, 1.02 },
		{ -1.16, 0.87, -2.60, -0.71, 0.60 },
		{ -1.22, 1.03, -2.27, -0.30, 0.41 },
		{ -1.12, 1.30, -2.09, -0.53, 0.35 },
		{ -0.99, 1.33, -1.87, -0.34, 0.33 },
	},
	DiagonalOff = {
		{ 0.19, 0.87, 1.77, -0.65, 0.28 },
		{ -0.15, 0.83, 2.07, -0.69, 0.35 },
		{ -0.44, 1.03, 2.01, -0.33, 0.35 },
		{ -0.36, 1.01, 1.60, -0.28, 0.35 },
		{ 0.17, 1.09, 1.52, -0.29, 0.36 },
	},
	LeftOff = {
		{ -1.60, -0.21, -0.94, -1.50, 0.38 },
		{ -1.60, 0.00, -0.93, -1.53, 0.38 },
		{ -1.54, 0.18, -1.01, -1.55, 0.53 },
		{ -1.60, 0.64, -1.46, -1.39, 0.48 },
		{ -1.60, 0.49, -1.21, -1.14, 0.45 },
	},
	RightOff = {
		{ 0.86, -0.02, 1.36, -1.38, 0.73 },
		{ 0.71, 0.35, 1.53, -1.17, 0.81 },
		{ 0.73, 0.61, 1.44, -0.90, 0.73 },
		{ 0.22, 0.84, 1.07, -0.71, 0.80 },
		{ 0.32, 0.97, 1.26, -1.06, 0.81 },
	},
	HighOff = {
		{ 0.38, 0.85, -1.47, 0.39, 0.44 },
		{ 0.41, 0.97, -1.22, 0.38, 0.46 },
		{ 0.42, 0.98, -1.16, 0.52, 0.39 },
		{ 0.27, 0.92, -1.37, 0.40, 0.47 },
		{ 0.30, 1.08, -1.42, 0.32, 0.47 },
	},
}
local KATANA_LINES = {
	Left = {
		{ -1.10, -0.79, -1.95, -0.05, 0.10 },
		{ -1.25, -0.72, -2.11, 0.27, 0.11 },
		{ -1.27, -0.53, -2.18, 0.43, 0.10 },
		{ -1.44, -0.63, -2.23, 1.28, 0.20 },
		{ -1.38, -0.69, -2.05, 0.76, 0.30 },
	},
	Right = {
		{ 0.28, -0.19, 1.23, -1.55, 0.88 },
		{ 0.32, 0.67, 1.16, -1.55, 0.90 },
		{ 0.54, 0.86, 0.25, -1.07, 0.73 },
		{ -0.08, 1.35, 1.37, -1.05, 1.38 },
		{ 0.17, 0.98, 1.29, -1.20, 1.12 },
	},
	High = {
		{ 0.11, 0.80, -1.65, 0.35, 0.37 },
		{ 0.10, 0.90, -1.67, 0.32, 0.48 },
		{ 0.36, 0.89, -1.43, 0.41, 0.44 },
		{ 0.28, 0.87, -1.32, 0.46, 0.50 },
		{ 0.35, 1.04, -1.42, 0.04, 0.46 },
	},
	Diagonal = {
		{ -1.39, 0.53, -2.60, -0.86, 1.02 },
		{ -1.16, 0.87, -2.60, -0.71, 0.60 },
		{ -1.22, 1.03, -2.27, -0.30, 0.41 },
		{ -1.12, 1.30, -2.09, -0.53, 0.35 },
		{ -0.99, 1.33, -1.87, -0.34, 0.33 },
	},
	DiagonalOff = {
		{ -0.34, 0.61, 1.77, -0.53, 0.38 },
		{ -0.24, 0.81, 2.13, -0.44, 0.37 },
		{ -0.30, 0.94, 1.97, -0.36, 0.35 },
		{ -0.39, 0.98, 1.91, -0.32, 0.36 },
		{ -0.32, 1.04, 1.90, -0.34, 0.35 },
	},
	LeftOff = {
		{ -1.60, -0.28, -0.90, -1.49, 0.35 },
		{ -1.59, -0.20, -0.90, -1.52, 0.34 },
		{ -1.40, 0.18, -0.92, -1.17, 0.36 },
		{ -1.41, 0.61, -1.10, -0.74, 0.47 },
		{ -1.38, 0.41, -0.93, -0.95, 0.37 },
	},
	RightOff = {
		{ 0.90, -0.19, 1.39, -1.26, 0.51 },
		{ 0.51, 0.42, 1.32, -1.24, 0.74 },
		{ 0.51, 0.59, 1.19, -1.04, 0.81 },
		{ 0.34, 0.84, 0.93, -0.73, 0.87 },
		{ 0.31, 0.92, 1.15, -1.03, 0.76 },
	},
	HighOff = {
		{ 0.46, 0.81, -1.48, 0.39, 0.46 },
		{ 0.40, 0.69, -1.39, 0.23, 0.46 },
		{ 0.36, 0.82, -1.26, 0.20, 0.44 },
		{ 0.31, 0.87, -1.17, 0.23, 0.46 },
		{ 0.34, 1.03, -1.34, 0.02, 0.47 },
	},
}
local HAMMER_LINES = {
	Left = {
		{ -1.43, -0.18, -1.61, -0.77, 0.22 },
		{ -1.12, 0.05, -1.65, -0.64, 0.23 },
		{ -1.45, 0.36, -1.69, -0.39, 0.17 },
		{ -1.60, 0.58, -1.31, -0.15, 0.10 },
		{ -1.60, 0.12, -1.60, -0.07, 0.10 },
	},
	Right = {
		{ -0.59, -0.50, 2.00, -1.18, 1.29 },
		{ -0.76, -0.21, 2.02, -0.94, 1.13 },
		{ -0.36, 1.26, 1.82, -1.32, 0.40 },
		{ 0.19, 1.21, 1.05, -1.13, 0.27 },
		{ 0.19, 1.21, 1.05, -1.13, 0.27 },
	},
	High = {
		{ 0.55, 0.74, -2.44, 0.48, 0.84 },
		{ 0.47, 1.19, -1.44, 0.42, 0.80 },
		{ -0.11, 1.17, -1.59, 0.30, 0.73 },
		{ -0.18, 1.05, -1.66, 0.26, 0.66 },
		{ -0.27, 1.00, -1.81, 0.57, 0.64 },
	},
	Diagonal = {
		{ -0.89, 0.20, -2.00, -0.18, 0.49 },
		{ -1.08, 0.33, -1.90, 0.05, 0.41 },
		{ -1.27, 0.70, -1.57, 0.07, 0.35 },
		{ -0.81, 1.26, -1.29, -0.22, 0.41 },
		{ -0.83, 1.35, -1.43, 0.30, 0.46 },
	},
	DiagonalOff = {
		{ -1.57, 0.39, 1.71, -0.42, 0.10 },
		{ -0.67, 1.05, 1.88, -0.85, 0.16 },
		{ -0.30, 1.10, 1.47, -1.25, 0.40 },
		{ -1.53, 0.15, 1.48, 0.83, 0.37 },
		{ -0.89, 0.01, 1.34, -1.01, 1.02 },
	},
}
local KIT_BLOCKS = table.clone(SWORD_BLOCKS)
KIT_BLOCKS.Kesa = "Diagonal"
-- END fitted guard tables

-- Moves of the weapons below, by the line that meets them. Their own guard tables are borrowed and UNFITTED.
local MORE_BLOCKS: { [string]: string } = {
	Cut = "Left", Cleave = "Diagonal", Stab = "Left", LeftCut = "Left", RightCut = "Left", Cross = "Diagonal", Dart = "Left",
	Thrust = "Left", Sweep = "Left", Bash = "Left", Execute = "High", Reap = "Left",
}
for _, more in { MORE_BLOCKS, MonsterWeapons.blocks } do
	for name, line in more do
		KIT_BLOCKS[name] = line
	end
end
-- A shield stands where it stands, whatever comes: over the head against blows from above, else in front. Whoever asks for a
-- line of a blade gets the same.
local SHIELD_BLOCKS: { [string]: string } = { Left = "Front", Right = "Front", Diagonal = "Front", LeftOff = "Front", RightOff = "Front", DiagonalOff = "Front" }
for name, line in KIT_BLOCKS do
	SHIELD_BLOCKS[name] = if line == "High" then "High" else "Front"
end

-- Flesh goes at once; armour of 200 cracks under the first cut and gives way to the second at the same place.
local BLADE = 130
local SWORD_CUT: DamageProfile = { id = "SwordCut", kind = "Cut", damage = BLADE, minSpeed = 12, mass = 2, impulse = 0.8, stagger = 0, shove = 0 }
local GREAT_CUT: DamageProfile = { id = "GreatCut", kind = "Cut", damage = BLADE, minSpeed = 12, mass = 5, impulse = 0.9, stagger = 0, shove = 4 }
local BOOT: DamageProfile = { id = "Boot", kind = "Blunt", damage = 100, minSpeed = 6, mass = 6, impulse = 1, stagger = 0.4, maxCells = 6, shove = 12, unblockable = true }
-- The same foot when there is nothing else left to fight with: the whole weight goes behind it. About nine clean ones finish a
-- body, and whoever is hit by one goes down: against a blade that is the only moment somebody without arms gets.
local DRIVE: DamageProfile = { id = "Drive", kind = "Blunt", damage = 100, minSpeed = 6, mass = 10, impulse = 1, stagger = 0.6, maxCells = 18, shove = 18, unblockable = true, fells = true }

local LONGSWORD_CUT: DamageProfile = { id = "LongswordCut", kind = "Cut", damage = BLADE, minSpeed = 12, mass = 2.4, impulse = 0.8, stagger = 0, shove = 1 }
-- Whoever wears iron gets the heavy blow. A helmet is two voxels thick, and no two blows land on the same column of them, for
-- a body breathes: the first Chop cracks it through and a little beside the edge, and the second goes in.
local LONGSWORD_CHOP: DamageProfile = table.clone(LONGSWORD_CUT)
LONGSWORD_CHOP.id, LONGSWORD_CHOP.dent = "LongswordChop", { bite = 0.03, around = 0.2 }
local KATANA_CUT: DamageProfile = { id = "KatanaCut", kind = "Cut", damage = BLADE, minSpeed = 12, mass = 1.5, impulse = 0.55, stagger = 0, shove = 0 }
local HAMMER_HEAD = 1.7 * 0.72 * 0.72 -- cubic studs
local HAMMER_SWING: DamageProfile = {
	id = "HammerSwing", kind = "Blunt", damage = 100, minSpeed = 10, mass = 9, impulse = 1, stagger = 0.6, shove = 18,
	impact = { window = 0.03, core = 0.45, reach = 1.15, cost = 9500, most = HAMMER_HEAD }, stops = true,
}
-- It comes down on the head early in its arc and, on anybody near, with the haft: at 27 studs/s, where the Swing has 40. So it
-- has to crush more for the same energy, or the slower blow would be the weaker one; what it does at full speed was enough.
local HAMMER_SMASH: DamageProfile = {
	id = "HammerSmash", kind = "Blunt", damage = 100, minSpeed = 10, mass = 10, impulse = 1, stagger = 0.8, shove = 8,
	impact = { window = 0.035, core = 0.55, reach = 1.3, cost = 2700, most = HAMMER_HEAD, limit = 2 }, stops = true,
}

local GLADIUS_CUT: DamageProfile = { id = "GladiusCut", kind = "Cut", damage = BLADE, minSpeed = 12, mass = 2, impulse = 0.75, stagger = 0, shove = 0 }
local TWIN_CUT: DamageProfile = { id = "TwinCut", kind = "Cut", damage = BLADE, minSpeed = 11, mass = 1.1, impulse = 0.5, stagger = 0, shove = 0 }
local SPEAR_CUT: DamageProfile = { id = "SpearCut", kind = "Cut", damage = BLADE, minSpeed = 11, mass = 2.2, impulse = 0.7, stagger = 0, shove = 0 }
-- A point goes in along its length: it is slower than an edge and still pierces.
local STAB: DamageProfile = { id = "Stab", kind = "Cut", damage = BLADE, minSpeed = 6, mass = 2.4, impulse = 0.7, stagger = 0, shove = 3 }
local DART: DamageProfile = { id = "Dart", kind = "Cut", damage = BLADE, minSpeed = 6, mass = 1.4, impulse = 0.6, stagger = 0, shove = 0 }
local THRUST: DamageProfile = { id = "Thrust", kind = "Cut", damage = BLADE, minSpeed = 6, mass = 3, impulse = 0.8, stagger = 0, shove = 5 }
-- Heavy enough to go through a plate at the first blow.
local CLEAVER_CUT: DamageProfile = { id = "CleaverCut", kind = "Cut", damage = 200, minSpeed = 12, mass = 7, impulse = 1, stagger = 0.3, shove = 9 }
local BASH: DamageProfile = { id = "Bash", kind = "Blunt", damage = 60, minSpeed = 5, mass = 7, impulse = 1, stagger = 0.5, maxCells = 10, shove = 16 }

-- The ultimates. No guard, no other blade and no plate stops them; rolling through them or something solid does.
local AIR_CUT: DamageProfile = { id = "AirCut", kind = "Cut", damage = 255, minSpeed = 10, mass = 4, impulse = 1, stagger = 0.3, shove = 6, unblockable = true }
local DASH_CUT: DamageProfile = { id = "DashCut", kind = "Cut", damage = 255, minSpeed = 12, mass = 2.5, impulse = 0.8, stagger = 0.3, shove = 0, unblockable = true }
local TITAN_BLOW: DamageProfile = { id = "TitanBlow", kind = "Blunt", damage = 255, minSpeed = 0, mass = 60, impulse = 1, stagger = 1, shove = 30, unblockable = true }

-- How deep a blade goes into a monster. Men are cut through whatever the number is; see DamageProfile.depth. The ultimates have
-- none: nothing holds them.
for profile, depth in {
	[LONGSWORD_CUT] = 4, [LONGSWORD_CHOP] = 4, [KATANA_CUT] = 3.6, [GLADIUS_CUT] = 3.6, [TWIN_CUT] = 2.4, [SPEAR_CUT] = 3, [CLEAVER_CUT] = 7,
	[STAB] = 4, [DART] = 2.4, [THRUST] = 4,
} :: { [DamageProfile]: number } do
	profile.depth = depth
end

local Weapons = {}

Weapons.TITAN = TITAN_BLOW -- what every blow of a grown weapon does

-- For scripted paths (lab and tests): every contact counts, however slow.
Weapons.SCRIPTED = { id = "Scripted", kind = "Cut", damage = 255, minSpeed = 0, mass = 2, impulse = 0.8, stagger = 0, shove = 0 } :: DamageProfile

local function arc(roll: number, from: number, to: number, twist: number, pitchMin: number?, pitchMax: number?, inward: number?): Arc
	return { roll = roll, from = rad(from), to = rad(to), twist = twist, pitchMin = rad(pitchMin or -55), pitchMax = rad(pitchMax or 35), inward = rad(inward or 0) }
end

local function move(id: string, startup: number, active: number, recovery: number, chainAt: number, chainStartup: number, next: { string }, a: Arc, profile: DamageProfile): Move
	return {
		id = id, startup = startup, active = active, recovery = recovery, cooldown = 0,
		cancelUntil = startup * 0.6, chainAt = chainAt, chainStartup = chainStartup, next = next, arc = a, profile = profile,
	}
end

-- A stab: the weapon points along the aim and the grip travels along it. Studs from the shoulder.
-- `inward`: from the shoulder to the middle of somebody 3.5 studs away.
local function stab(id: string, startup: number, active: number, recovery: number, chainAt: number, chainStartup: number, next: { string }, from: number, to: number, profile: DamageProfile): Move
	local m = move(id, startup, active, recovery, chainAt, chainStartup, next, arc(0, 1, -1, 0.35, nil, nil, 13), profile)
	m.thrust = { from = from, to = to }
	return m
end

local function styled(m: Move, lunge: number, ease: number, windup: number, follow: number, cancelUntil: number?): Move
	m.lunge, m.ease, m.windup, m.follow = lunge, ease, rad(windup), rad(follow)
	m.cancelUntil = cancelUntil or m.cancelUntil
	return m
end

-- A hit box along the chord from a to b (grip space), for a blade that is not straight.
local function chord(width: number, thickness: number, a: Vector3, b: Vector3): Box
	return { size = Vector3.new(width, thickness, (b - a).Magnitude), offset = CFrame.lookAt((a + b) / 2, b) }
end

local function point(x: number, z: number): Vector3
	return Vector3.new(x, 0, z)
end

local SPEAR_HEAD: { Box } = {
	{ size = Vector3.new(0.5, 0.1, 0.65), offset = CFrame.new(0, 0, -4.065) },
	{ size = Vector3.new(0.18, 0.1, 0.38), offset = CFrame.new(0, 0, -4.58) },
}
local SPEAR_SHAFT: Box = { size = Vector3.new(0.14, 0.14, 3.04), offset = CFrame.new(0, 0, -2.22) }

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
		moves = {
			Kick = move("Kick", 0.3, 0.12, 0.4, 0.2, 0.3, {}, arc(math.pi / 2, -35, 25, 0, -35, 35, 14), BOOT),
			Drive = move("Drive", 0.42, 0.12, 0.42, 0.2, 0.42, {}, arc(math.pi / 2, -35, 25, 0, -35, 35, 14), DRIVE),
		},
		openers = { "Kick" }, armless = "Drive",
		clashRecoil = 0.4,
	},
	-- Balanced: medium speed, the best all-round guard.
	Longsword = {
		id = "Longsword", version = 1, hands = 1, limbs = { "RightArm", "LeftArm" }, bend = 0.15,
		boxes = {
			{ size = Vector3.new(0.48, 0.1, 2.6), offset = CFrame.new(0, 0, -2.05) },
			{ size = Vector3.new(0.18, 0.1, 0.4), offset = CFrame.new(0, 0, -3.55) },
		},
		moves = {
			Slash = styled(move("Slash", 0.26, 0.16, 0.34, 0.1, 0.17, { "Backslash", "Chop" }, arc(0, 80, -75, 1.0), LONGSWORD_CUT), 0.8, 1.3, 30, 25),
			Backslash = styled(move("Backslash", 0.26, 0.16, 0.34, 0.1, 0.17, { "Slash", "Chop" }, arc(0, -75, 80, 1.0), LONGSWORD_CUT), 0.8, 1.3, 30, 25),
			Chop = styled(move("Chop", 0.32, 0.16, 0.42, 0.12, 0.22, { "Slash" }, arc(math.pi / 2, 85, -75, 0, nil, nil, 15), LONGSWORD_CHOP), 1.1, 1.45, 35, 20),
		},
		openers = { "Slash", "Backslash", "Chop" },
		guard = { raise = 0.12, lower = 0.12, parryWindow = 0.22, parryStagger = 0.75, lines = LONGSWORD_LINES, blocks = KIT_BLOCKS, default = "Left" },
		clashRecoil = 0.42, clashWeight = 1,
		slots = { Primary = "Slash", Secondary = "Backslash", Heavy = "Chop" },
		heft = 0.5,
	},
	-- Fast and precise: diagonal cuts, a three hit chain, the longest parry window and the weakest guard.
	Katana = {
		id = "Katana", version = 1, hands = 1, limbs = { "RightArm", "LeftArm" }, bend = 0.15,
		boxes = {
			chord(0.26, 0.08, point(0.07, -0.72), point(0.034, -1.59)),
			chord(0.26, 0.08, point(0.034, -1.59), point(-0.061, -2.46)),
			chord(0.26, 0.08, point(-0.061, -2.46), point(-0.211, -3.32)),
			chord(0.1, 0.08, point(-0.321, -3.32), point(-0.392, -3.64)),
		},
		moves = {
			Kesa = styled(move("Kesa", 0.2, 0.12, 0.28, 0.07, 0.12, { "Rise" }, arc(rad(40), 85, -70, 0.85, nil, nil, 15), KATANA_CUT), 1.2, 1.2, 25, 30),
			Rise = styled(move("Rise", 0.2, 0.12, 0.3, 0.07, 0.12, { "Crosscut" }, arc(rad(35), -70, 80, 0.85, nil, nil, 15), KATANA_CUT), 1.1, 1.15, 20, 30),
			Crosscut = styled(move("Crosscut", 0.18, 0.11, 0.38, 0.1, 0.13, {}, arc(0, 70, -85, 1.0), KATANA_CUT), 1.5, 1.1, 25, 35),
		},
		openers = { "Kesa", "Rise", "Crosscut" },
		guard = { raise = 0.09, lower = 0.1, parryWindow = 0.28, parryStagger = 0.55, lines = KATANA_LINES, blocks = KIT_BLOCKS, default = "Left" },
		clashRecoil = 0.4, clashWeight = 0.8,
		slots = { Primary = "Kesa", Secondary = "Rise", Heavy = "Crosscut" },
		offhand = 0.75, heft = 0.3,
	},
	-- Heavy blunt: both arms, a slow start and a long commitment; it crushes, cracks, staggers and throws back.
	Hammer = {
		id = "Hammer", version = 1, hands = 2, limbs = { "RightArm", "LeftArm" }, bend = 0.15,
		-- The head, and the haft behind it: somebody inside the head's circle is struck with the wood, which moves slower
		-- there and so carries far less energy.
		boxes = {
			{ size = Vector3.new(1.7, 0.72, 0.72), offset = CFrame.new(0.275, 0, -3) },
			{ size = Vector3.new(0.2, 0.2, 1.95), offset = CFrame.new(0, 0, -1.745) },
		},
		moves = {
			Swing = styled(move("Swing", 0.52, 0.22, 0.62, 0.3, 0.42, { "Smash" }, arc(0, 95, -75, 1.4), HAMMER_SWING), 0.7, 1.8, 45, 40, 0.2),
			Smash = styled(move("Smash", 0.64, 0.2, 0.74, 0.35, 0.45, {}, arc(math.pi / 2, 100, -65, 0), HAMMER_SMASH), 0.9, 2, 45, 15, 0.24),
		},
		openers = { "Swing", "Smash" },
		guard = { raise = 0.22, lower = 0.2, parryWindow = 0.28, parryStagger = 0.6, lines = HAMMER_LINES, blocks = KIT_BLOCKS, default = "Left" },
		clashRecoil = 0.5, clashWeight = 2.2,
		slots = { Primary = "Swing", Secondary = "Swing", Heavy = "Smash" },
		offhand = 1.2, heft = 1,
	},
} :: { [string]: Weapon }

-- The leg alone reaches less than the distance at which bodies are kept apart plus a step: the kick steps into it.
Weapons.all.Kick.moves.Kick.lunge, Weapons.all.Kick.moves.Drive.lunge = 0.9, 1.2

-- The opponents' weapons. Numbers are a start and not yet balanced.
local ARMS = { "RightArm", "LeftArm" }
-- Short and handy: two cuts and a stab that follow each other in any order.
Weapons.all.Gladius = {
	id = "Gladius", version = 1, hands = 1, limbs = ARMS, bend = 0.15,
	boxes = {
		{ size = Vector3.new(0.5, 0.1, 1.05), offset = CFrame.new(0, 0, -1.225) },
		{ size = Vector3.new(0.7, 0.1, 0.63), offset = CFrame.new(0, 0, -2.065) },
		{ size = Vector3.new(0.18, 0.1, 0.6), offset = CFrame.new(0, 0, -2.68) },
	},
	moves = {
		Cut = styled(move("Cut", 0.24, 0.14, 0.32, 0.09, 0.16, { "Cleave", "Stab" }, arc(0, 78, -72, 0.95), GLADIUS_CUT), 0.9, 1.25, 28, 25),
		Cleave = styled(move("Cleave", 0.28, 0.15, 0.38, 0.11, 0.19, { "Cut", "Stab" }, arc(rad(40), 85, -70, 0.85, nil, nil, 15), GLADIUS_CUT), 0.9, 1.3, 30, 25),
		Stab = styled(stab("Stab", 0.27, 0.12, 0.36, 0.12, 0.18, { "Cut" }, 0.5, 2.1, STAB), 1.4, 1.3, 0, 0),
	},
	openers = { "Cut", "Cleave", "Stab" },
	guard = { raise = 0.12, lower = 0.12, parryWindow = 0.2, parryStagger = 0.7, lines = LONGSWORD_LINES, blocks = KIT_BLOCKS, default = "Left" },
	clashRecoil = 0.4, clashWeight = 0.9,
	slots = { Primary = "Cut", Secondary = "Cleave", Heavy = "Stab" },
	heft = 0.45,
}
-- One in each hand. Fast, short, hardly a guard; an arm that is lost takes only its own blade along.
Weapons.all.TwinBlades = {
	id = "TwinBlades", version = 1, hands = 1, limbs = ARMS, bend = 0.15, dual = true,
	boxes = {
		{ size = Vector3.new(0.35, 0.08, 0.44), offset = CFrame.new(0.055, 0, -0.86) },
		{ size = Vector3.new(0.44, 0.08, 0.77), offset = CFrame.new(0.185, 0, -1.427) * CFrame.Angles(0, rad(-17), 0) },
		{ size = Vector3.new(0.11, 0.08, 0.43), offset = CFrame.new(0.519, 0, -1.952) * CFrame.Angles(0, rad(-17), 0) },
	},
	moves = {
		RightCut = styled(move("RightCut", 0.17, 0.11, 0.24, 0.05, 0.1, { "LeftCut", "Cross" }, arc(0, 80, -72, 0.85), TWIN_CUT), 1.3, 1.2, 25, 25),
		LeftCut = styled(move("LeftCut", 0.17, 0.11, 0.24, 0.05, 0.1, { "RightCut", "Cross" }, arc(0, 80, -72, 0.85), TWIN_CUT), 1.3, 1.2, 25, 25),
		Cross = styled(move("Cross", 0.24, 0.13, 0.4, 0.12, 0.17, {}, arc(rad(40), 88, -74, 0.95, nil, nil, 15), TWIN_CUT), 1.5, 1.2, 28, 28),
		Dart = styled(stab("Dart", 0.25, 0.13, 0.42, 0.14, 0.17, { "LeftCut" }, 0.4, 2.1, DART), 3.2, 1.2, 0, 0),
	},
	openers = { "RightCut", "LeftCut", "Cross", "Dart" },
	guard = { raise = 0.1, lower = 0.1, parryWindow = 0.2, parryStagger = 0.5, lines = TWINBLADES_LINES, blocks = KIT_BLOCKS, default = "Left" },
	clashRecoil = 0.42, clashWeight = 0.6,
	slots = { Primary = "RightCut", Secondary = "LeftCut", Heavy = "Cross" },
	heft = 0.2,
}
Weapons.all.TwinBlades.moves.RightCut.limb = "RightArm"
Weapons.all.TwinBlades.moves.LeftCut.limb = "LeftArm"
-- Long, and only its head cuts: whoever is inside its reach is safe from it. The shaft still blocks. The head is one stud long,
-- so the feet decide where it cuts: the Sweep gives ground and kills whoever stands 4.8 to 5.4 studs away, where its
-- wielder wants them; the Thrust comes a little forward and pierces up to 6.5.
Weapons.all.Spear = {
	id = "Spear", version = 1, hands = 1, limbs = ARMS, bend = 0.15,
	boxes = { SPEAR_HEAD[1], SPEAR_HEAD[2], SPEAR_SHAFT },
	moves = {
		Thrust = styled(stab("Thrust", 0.32, 0.13, 0.42, 0.14, 0.24, { "Thrust", "Sweep" }, 0.3, 2.1, THRUST), 0.4, 1.3, 0, 0),
		Sweep = styled(move("Sweep", 0.44, 0.2, 0.52, 0.2, 0.32, { "Thrust" }, arc(0, 72, -62, 1.1), SPEAR_CUT), -1.2, 1.4, 30, 25),
	},
	openers = { "Thrust", "Sweep" },
	guard = { raise = 0.16, lower = 0.15, parryWindow = 0.22, parryStagger = 0.6, lines = LONGSWORD_LINES, blocks = KIT_BLOCKS, default = "Left" },
	clashRecoil = 0.46, clashWeight = 1,
	slots = { Primary = "Thrust", Secondary = "Sweep", Heavy = "Thrust" },
	heft = 0.5,
}
for _, m in Weapons.all.Spear.moves do
	m.boxes = SPEAR_HEAD
end
-- A wall on the left arm. In its guard it covers the front and the side it is on; it leaves open the side of the spear, the back,
-- what comes over its rim, and it does not hold heavy blows (CombatState.holds): those go into the iron and push it aside.
Weapons.all.Shield = {
	id = "Shield", version = 1, hands = 0, limbs = { "LeftArm" }, bend = 0.6, needs = "Shield",
	-- the Sentinel's own shield and a little more, so that a blade is stopped before it touches the voxels
	boxes = { { size = Vector3.new(2, 2.6, 0.8), offset = CFrame.new(0, 0.7, -0.6) } },
	strapped = CFrame.fromMatrix(Vector3.zero, -Vector3.zAxis, Vector3.yAxis, Vector3.xAxis), -- -Z: the outer side of the arm, +Y: the elbow
	moves = { Bash = styled(stab("Bash", 0.3, 0.13, 0.42, 0.2, 0.3, {}, 0.6, 1.9, BASH), 1.6, 1.2, 0, 0) },
	openers = { "Bash" },
	guard = {
		raise = 0.2, lower = 0.2, parryWindow = 0.26, parryStagger = 0.6,
		lines = {
			-- Fitted to the body of the clip Shield_Guard and to the ways of all light blows (tools/guardfit/shield.luau): met before
			-- the body by those from the front and the shield's side, after it by those from the side of the spear.
			Front = {
				{ -0.48, -1.03, 0.64, -0.11, 1.97 },
				{ -0.47, -1.03, 0.64, -0.13, 1.96 },
				{ -0.37, -0.95, 0.58, -0.07, 2.05 },
				{ -0.55, -0.80, 0.52, -0.12, 2.12 },
				{ -0.53, -0.40, 0.48, -0.10, 2.03 },
			},
			High = {
				{ -0.37, 0.04, 0.65, 0.48, 1.86 },
				{ -0.37, 0.04, 0.65, 0.48, 1.86 },
				{ -0.37, 0.04, 0.65, 0.48, 1.86 },
				{ -0.37, 0.04, 0.65, 0.48, 1.86 },
				{ -0.37, 0.04, 0.65, 0.48, 1.86 },
			},
		},
		blocks = SHIELD_BLOCKS, default = "Front", open = "Right",
	},
	clashRecoil = 0.45, clashWeight = 1.6, heft = 0.7,
}
Weapons.all.Shield.moves.Bash.limb = "LeftArm"
-- Slow and very long. It goes through armour at once, and there is time to be inside it: the blade begins 3.3 studs in front of
-- its wielder. Execute and Reap make room for it, a step back as they come round, and kill whoever stands from 3.5 studs on;
-- Cleave comes forward and maims. Execute falls slanting, from the shoulder to the other hip: straight down it splits a body
-- into halves that live on unless it meets the very middle.
Weapons.all.Cleaver = {
	id = "Cleaver", version = 1, hands = 2, limbs = ARMS, bend = 0.15,
	boxes = {
		{ size = Vector3.new(0.78, 0.1, 1.9), offset = CFrame.new(0.04, 0, -2.25) },
		{ size = Vector3.new(1.05, 0.1, 1.92), offset = CFrame.new(0.175, 0, -4.16) },
		{ size = Vector3.new(0.52, 0.1, 0.22), offset = CFrame.new(0.68, 0, -5.23) },
	},
	moves = {
		Execute = styled(move("Execute", 0.82, 0.18, 0.95, 0.45, 0.6, {}, arc(rad(75), 105, -68, 0), CLEAVER_CUT), -0.8, 1.9, 40, 12, 0.3),
		Reap = styled(move("Reap", 0.68, 0.24, 0.8, 0.38, 0.52, { "Cleave" }, arc(0, 95, -80, 1.4), CLEAVER_CUT), -0.8, 1.7, 42, 38, 0.26),
		Cleave = styled(move("Cleave", 0.7, 0.21, 0.84, 0.4, 0.55, { "Reap" }, arc(rad(42), 98, -74, 1.1, nil, nil, 15), CLEAVER_CUT), 0.8, 1.8, 40, 30, 0.28),
	},
	openers = { "Execute", "Reap", "Cleave" },
	guard = { raise = 0.24, lower = 0.2, parryWindow = 0.29, parryStagger = 0.7, lines = HAMMER_LINES, blocks = KIT_BLOCKS, default = "Left" },
	clashRecoil = 0.55, clashWeight = 2.4,
	slots = { Primary = "Reap", Secondary = "Cleave", Heavy = "Execute" },
	offhand = 1.15, heft = 1,
}

-- What is live 0.13 to 0.3 seconds after a player has asked for it: nobody sees that and has a guard up in time. An opponent
-- winds the same cut up more slowly (Tells); it is the cut that is light, not the hand.
for id, moves in {
	Longsword = { "Slash", "Backslash" }, Katana = { "Kesa", "Rise", "Crosscut" }, Gladius = { "Cut", "Cleave" }, TwinBlades = { "RightCut", "LeftCut", "Cross" },
} :: { [string]: { string } } do
	for _, name in moves do
		Weapons.all[id].moves[name].light = true
	end
end

-- Ultimates. They cannot be feinted or rolled out of: the meter is spent as the windup begins, and whoever is struck in it
-- has lost it.
local function ultimate(w: Weapon, m: Move, charge: number, what: Ultimate)
	m.ultimate = what
	w.moves[m.id] = m
	w.ultimate, w.charge = m.id, charge
end
-- A wave leaves the blade as the swing begins and flies along the aim. The blade itself cuts nobody.
ultimate(Weapons.all.Longsword, styled(move("AirSlash", 0.46, 0.14, 0.5, 0.25, 0.3, {}, arc(0, -80, 80, 1.1), AIR_CUT), 0, 1.3, 40, 30, 0), 0.2,
	{ kind = "Wave", speed = 52, range = 28, size = Vector3.new(5.5, 0.22, 0.7), targets = 3 })
-- Through everybody in the way. Its blade goes with the body, not with the hand, as high as the aim says.
ultimate(Weapons.all.Katana, styled(move("FlashDash", 0.34, 0.18, 0.46, 0.25, 0.3, {}, arc(0, 75, -80, 1), DASH_CUT), 0, 1, 25, 35, 0), 0.22,
	{ kind = "Dash", distance = 9 })
Weapons.all.Katana.moves.FlashDash.boxes = { { size = Vector3.new(3.6, 0.14, 1), offset = CFrame.new(0, 0, -0.6) } }
-- The hammer grows as it is raised, and the ground throws everybody near back. What it then does is up to its other moves.
ultimate(Weapons.all.Hammer, styled(move("Titan", 0.55, 0.1, 0.35, 0.2, 0.4, {}, arc(math.pi / 2, 60, 85, 0, nil, nil, 15), TITAN_BLOW), 0, 1, 20, 0, 0), 0.16,
	{ kind = "Grow", scale = 10, shaft = 3, rise = 0.35, time = 4, sink = 0.4, aim = -0.3 })
Weapons.all.Hammer.moves.Titan.quake = { radius = 8, stagger = 0.35, shove = 14 }

for id, w in MonsterWeapons.all :: { [string]: Weapon } do
	Weapons.all[id] = w
end

-- How far a weapon has grown, 0..1, t seconds after it began to.
function Weapons.grown(what: Ultimate?, t: number): number
	if not what or what.kind ~= "Grow" or t <= 0 then
		return 0
	end
	return math.clamp(math.min(t / what.rise, (what.rise + what.time + what.sink - t) / what.sink), 0, 1)
end

-- How many times as thick everything but the head is when it has grown so far. For whoever draws it and whoever it strikes.
function Weapons.shaft(what: Ultimate?, grown: number?): number
	return if what and what.kind == "Grow" then 1 + (what.shaft - 1) * (grown or 0) else 1
end

-- Its size then, as a multiple of its own; it grows away from the grip.
function Weapons.scale(what: Ultimate?, grown: number?): number
	return if what and what.kind == "Grow" then 1 + (what.scale - 1) * (grown or 0) else 1
end

-- Where an ultimate leaves a body of this height that stands in `frame` and aims `pitch` high, and where it goes: from the
-- chest, a stud ahead. For the server that lets it begin and the client that draws its own at once.
function Weapons.muzzle(frame: CFrame, height: number, pitch: number): CFrame
	return frame * CFrame.new(0, height * 0.65, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, -1)
end

-- What a move strikes with.
function Weapons.boxes(w: Weapon, move: string?): { Box }
	local m = move and w.moves[move]
	return (m and m.boxes) or w.boxes
end

-- Whether the limb this move is bound to still works; one that is bound to none needs only the hand of the weapon.
function Weapons.usable(m: Move, limbs: { [string]: boolean }): boolean
	return m.limb == nil or limbs[m.limb] == true
end

local ONLY_KICK, carried = { "Kick" }, {} :: { Weapon }
for _, w in Weapons.all do
	if w.needs then
		table.insert(carried, w)
	end
end
-- The natural weapons a body has now: its own, and those that are plates it still wears.
function Weapons.natural(own: { string }?, plates: { [string]: boolean }): { string }
	local list, copied = own or ONLY_KICK, false
	for _, w in carried do
		if plates[w.needs :: string] and not table.find(list, w.id) then
			if not copied then
				list, copied = table.clone(list), true
			end
			table.insert(list, w.id)
		end
	end
	return list
end

-- How a limb holds what this action is done with, if that is fixed to its lower bone; nil: in its hand, as the pose has it.
function Weapons.strap(action: any, limb: string): CFrame? -- action: Pose.Action?
	if action and (action.kind == "Guard" or action.kind == "Attack") and action.limb == limb then
		return Weapons.all[action.weapon].strapped
	end
	return nil
end

function Weapons.get(id: string): Weapon
	return assert(Weapons.all[id], `unknown weapon {id}`)
end

local OPPOSITE: { [string]: string } = {
	Left = "Right", Right = "Left", LeftOff = "RightOff", RightOff = "LeftOff",
}

-- The line that meets a move, given the hands (side +1 right, -1 left) of the attacker and, if known, of the defender.
-- A weapon may have an "...Off" line for the case that the two differ.
function Weapons.guardAgainst(w: Weapon, move: string, attackerSide: number, defenderSide: number?): string?
	local guard = w.guard
	local line = guard and guard.blocks[move]
	if not guard or not line then
		return nil
	end
	if attackerSide < 0 then
		line = OPPOSITE[line] or line
	end
	if defenderSide and defenderSide * attackerSide < 0 and guard.lines[line .. "Off"] then
		line ..= "Off"
	end
	return line
end

-- Whether a guard leaves open the side a move comes from, given the hand of the attacker (side +1 right, -1 left).
function Weapons.open(w: Weapon, move: string, attackerSide: number): boolean
	local guard = w.guard
	local line = KIT_BLOCKS[move]
	if not guard or not guard.open or not line then
		return false
	end
	return (if attackerSide < 0 then OPPOSITE[line] or line else line) == guard.open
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

-- Blade progress along the arc at fraction u of the active window: monotone, 0 at 0 and 1 at 1. The linear share keeps
-- the blade moving at the start, so that an early contact is still faster than minSpeed.
function Weapons.progress(m: Move, u: number): number
	u = math.clamp(u, 0, 1)
	return 0.3 * u + 0.7 * u ^ (m.ease or 1)
end

-- Recovery of a swing that `other`'s weapon stopped (clash or block): a heavier weapon knocks a lighter one back for
-- longer and is itself held up less.
function Weapons.recoil(own: Weapon, other: Weapon): number
	return own.clashRecoil * math.clamp((other.clashWeight or 1) / (own.clashWeight or 1), 0.6, 1.6)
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

-- The least time for which a guard that stands can still turn a blow away. Without it a slow guard would never parry.
Weapons.PARRY = 0.05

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
		assert(not m.limb or table.find(w.limbs, m.limb), `{name}: limb`)
		assert(not m.limbs or (w.hands == 0 and #m.limbs >= 1), `{name}: limbs`)
		assert(not m.thrust or (m.thrust.from >= 0 and m.thrust.to > m.thrust.from), `{name}: thrust`)
		assert(not m.boxes or #m.boxes >= 1, `{name}: boxes`)
		assert(not m.firm or m.firm > 0, `{name}: firm`)
		if m.grab then
			local into = w.moves[m.grab.into]
			assert(into and into.throws, `{name}: turns into a move that throws nobody`)
		elseif m.throws then
			assert(m.throws.opens > 0 and m.throws.opens <= 1 and m.throws.breaks > 0, `{name}: throws`)
			assert(not table.find(w.openers, key), `{name}: there is nobody in the hand yet`)
		end
		if m.rush then
			assert(m.rush.distance > 0 and m.rush.lift >= 0 and m.rush.crash > 0 and m.boxes and not m.ultimate, `{name}: rush`)
			local climb = m.rush.climb
			assert(not climb or (climb.height > 0 and climb.gap > 0 and m.rush.lift == 0), `{name}: climb`)
		end
		local what = m.ultimate
		if what then
			assert(w.ultimate == key, `{name}: an ultimate that its weapon does not name`)
			assert(not table.find(w.openers, key) and m.cancelUntil == 0, `{name}: only a full meter starts it, and nothing takes it back`)
			if what.kind == "Wave" then
				positive(what.speed, name); positive(what.range, name); positive(what.targets, name)
			elseif what.kind == "Dash" then
				positive(what.distance, name)
			else
				positive(what.scale, name); positive(what.rise, name); positive(what.time, name); positive(what.sink, name)
			end
		end
		positive(m.profile.damage, name)
		positive(m.ease or 1, name)
		assert(math.abs(m.lunge or 0) <= 4, `{name}: lunge`) -- < 0: a step back
		assert((m.windup or 0) >= 0 and (m.follow or 0) >= 0, `{name}: windup or follow`)
		local impact = m.profile.impact
		if impact then
			positive(impact.window, name); positive(impact.core, name); positive(impact.cost, name); positive(impact.limit or 1, name)
			assert(impact.reach >= impact.core, `{name}: the cracked zone must reach beyond the crushed one`)
		end
		for _, follow in m.next do
			assert(w.moves[follow], `{name}: follow-up {follow} is not a move`)
		end
	end
	for _, id in (w.slots or {}) :: { [string]: string } do
		assert(table.find(w.openers, id), `{w.id}: slot move {id} is not an opener`)
	end
	assert(not w.armless or (w.hands == 0 and w.moves[w.armless] and not table.find(w.openers, w.armless)), `{w.id}: armless`)
	if w.ultimate then
		assert(w.moves[w.ultimate] and w.moves[w.ultimate].ultimate, `{w.id}: ultimate {w.ultimate} is not one`)
		positive(w.charge or 0, `{w.id}.charge`)
	end
	positive(w.clashWeight or 1, w.id); positive(w.offhand or 1, w.id)
	local g = w.guard
	if g then
		positive(g.raise, w.id); positive(g.lower, w.id); positive(g.parryStagger, w.id)
		assert(g.parryWindow - g.raise >= Weapons.PARRY - 1e-9, `{w.id}: its guard stands when the time to parry is over`)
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
