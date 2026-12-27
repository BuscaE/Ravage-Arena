--!strict
-- What the monsters strike with: parts of their own bodies, as weapons like any other. Weapons.luau registers them; the
-- anatomies say who has which. A box is as large as the fist, foot or paw it stands for, in the frame of the limb's grip:
-- for a hand -Z runs out along the forearm, X points backwards and Y to the right; for feet, paws and a jaw -Z is ahead.
--
-- All of them are `flesh`: a blade that meets an arm on its way goes into it, so a monster's blow is answered by cutting what
-- it strikes with. Windups are long enough to be seen and rolled through (0.65 s and more for what is heavy).

local rad = math.rad

local ARMS, LEGS = { "RightArm", "LeftArm" }, { "RightLeg", "LeftLeg" }

local function box(x: number, y: number, z: number, at: Vector3)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(at) }
end

-- Degrees. The hand is led by the clip; the arc says at which height it passes and how far up and down it can be aimed.
local function arc(roll: number, from: number, to: number, pitchMin: number, pitchMax: number)
	return { roll = rad(roll), from = rad(from), to = rad(to), pitchMin = rad(pitchMin), pitchMax = rad(pitchMax), twist = 0, inward = 0 }
end

local function move(id: string, startup: number, active: number, recovery: number, lunge: number, a: any, profile: any, more: any?)
	local m = {
		id = id, startup = startup, active = active, recovery = recovery, cooldown = 0, cancelUntil = 0.25 * startup,
		chainAt = 0.5 * recovery, chainStartup = 0.75 * startup, next = {} :: { string }, arc = a, profile = profile, lunge = lunge, ease = 1.3,
	}
	for key, value in more or {} do
		(m :: any)[key] = value
	end
	return m
end

-- impact.most is the volume one blow can crush, in cubic studs; a man is 12, his arm 0.9, his leg 1.5.
-- With a limit it throws whoever is whole, and may take an arm, but does not kill them (measured with tools/ai/strikes): Maul, Bite,
-- Sweep and Strike. A Stomp leaves of him what a second one ends. What comes down with both arms after a long warning kills: Slam
-- and Crush.
local MAUL = {
	id = "Maul", kind = "Blunt", damage = 100, minSpeed = 9, mass = 14, impulse = 1, stagger = 0.6, shove = 24, stops = true,
	impact = { window = 0.03, core = 0.6, reach = 1.4, cost = 9500, most = 1.2, limit = 0.9 },
}
local SLAM = {
	id = "Slam", kind = "Blunt", damage = 100, minSpeed = 9, mass = 22, impulse = 1, stagger = 0.8, shove = 10, stops = true, unblockable = true,
	impact = { window = 0.04, core = 0.8, reach = 1.7, cost = 9500, most = 2.2 },
}
-- The open hand: it does not strike, it takes hold, and no guard keeps it off.
local GRASP = { id = "Grasp", kind = "Blunt", damage = 1, minSpeed = 0, mass = 10, impulse = 0, stagger = 0, shove = 0, unblockable = true }
-- What announces itself only briefly, claw and bite, tears off an arm, a leg or a piece, and rarely kills a whole man at once.
-- maxCells: enough for the claws to come through an arm or a leg; in a trunk they leave furrows.
-- Its whole weight at a run: wide and not deep, and nobody stays on their feet.
local RAM = {
	id = "Ram", kind = "Blunt", damage = 100, minSpeed = 9, mass = 30, impulse = 1, stagger = 0.8, shove = 30, unblockable = true, fells = true,
	impact = { window = 0.03, core = 0.6, reach = 1.5, cost = 9500, most = 1.2 },
}
local POUNCE = {
	id = "Pounce", kind = "Blunt", damage = 100, minSpeed = 6, mass = 10, impulse = 0.7, stagger = 0.5, shove = 8, unblockable = true, fells = true,
	impact = { window = 0.025, core = 0.4, reach = 1.1, cost = 5000, most = 0.25 }, -- bruises; the teeth come after it
}
-- Out of the air it comes down on heads: spread wider, so that no neck gives way under it.
local DROP = {
	id = "Drop", kind = "Blunt", damage = 100, minSpeed = 6, mass = 10, impulse = 0.7, stagger = 0.5, shove = 8, unblockable = true, fells = true,
	impact = { window = 0.025, core = 0.4, reach = 1.4, cost = 12000, most = 0.25 },
}
local CLAW = { id = "Claw", kind = "Cut", damage = 130, minSpeed = 9, mass = 3, impulse = 0.7, stagger = 0.2, shove = 4, maxCells = 90 }
local BITE = {
	id = "Bite", kind = "Blunt", damage = 100, minSpeed = 4, mass = 40, impulse = 0.6, stagger = 0.5, shove = 0, stops = true, unblockable = true,
	impact = { window = 0.025, core = 0.45, reach = 0.8, cost = 4000, most = 0.9, limit = 0.5 }, -- what is between the teeth first: a leg, seldom more
}
local SWEEP = {
	id = "GiantSweep", kind = "Blunt", damage = 100, minSpeed = 8, mass = 26, impulse = 1, stagger = 0.8, shove = 34, stops = true, unblockable = true,
	impact = { window = 0.04, core = 0.7, reach = 1.7, cost = 9500, most = 1.8, limit = 0.6 },
}
local CRUSH = {
	id = "Crush", kind = "Blunt", damage = 100, minSpeed = 8, mass = 40, impulse = 1, stagger = 1, shove = 8, stops = true, unblockable = true,
	impact = { window = 0.05, core = 1.1, reach = 2.1, cost = 9500, most = 3.6 },
}
local STOMP = {
	id = "Stomp", kind = "Blunt", damage = 100, minSpeed = 6, mass = 60, impulse = 1, stagger = 0.8, shove = 6, stops = true, unblockable = true,
	impact = { window = 0.05, core = 0.9, reach = 1.8, cost = 1800, most = 2.8, limit = 2.4 }, -- a slow foot, but all of its weight is behind it
}
local STRIKE = {
	id = "Strike", kind = "Blunt", damage = 100, minSpeed = 8, mass = 26, impulse = 1, stagger = 0.8, shove = 20, stops = true, unblockable = true,
	impact = { window = 0.04, core = 0.8, reach = 1.7, cost = 9500, most = 2.2, limit = 0.9 },
}

local FIST = box(2, 2, 2, Vector3.new(-0.36, 0, -0.2)) -- hand and fingers of the Ravager
local STONE = box(2, 2, 1.5, Vector3.zero) -- the hand of the Colossus
-- What stands closer than the fist lands is under the arm: it comes down as well, only slower.
local FOREARM = box(2, 2, 3.5, Vector3.new(0, 0, 2.5))
local WRIST = box(1.8, 2, 2.6, Vector3.new(-0.2, 0, 2.1)) -- the same of the Ravager

local all = {
	RavagerFists = {
		id = "RavagerFists", version = 1, hands = 0, limbs = ARMS, bend = 0.2, flesh = true,
		boxes = { FIST },
		moves = {
			-- The long arm once around the front: whoever backs off in time or rolls towards the other side is not there.
			Maul = move("Maul", 0.7, 0.22, 0.75, 0, arc(0, 95, -80, -35, 15), MAUL, { next = { "Slam" } }),
			-- Both fists down on the ground in front of it, and the ground throws everybody near off their feet.
			Slam = move("Slam", 0.95, 0.18, 0.95, 0, arc(90, 80, -60, 0, 0), SLAM, { ease = 1.8, boxes = { FIST, WRIST }, quake = { radius = 6, stagger = 0.5, shove = 14, knockdown = true } }),
			-- Against whoever hides behind a guard. It reaches out for a man, and as soon as it has one that turns into the throw: it
			-- lifts him before its face, over its head, and hurls him where it looks. Its arm is open to him all that time.
			Seize = move("Seize", 0.95, 0.26, 0.8, 1.5, arc(90, -50, 10, -20, 20), GRASP, { grab = { into = "Throw" } }),
			Throw = move("Throw", 1.35, 0.24, 0.75, 0, arc(90, 85, 0, 0, 0), GRASP, { cancelUntil = 0, throws = { opens = 0.45, breaks = 0.5 } }),
			-- Head down and straight ahead, for whoever keeps away from it. It cannot turn any more: step aside, and best with a pillar
			-- behind you, because after that it stands there dazed.
			Ram = move("Ram", 1.05, 0.75, 0.95, 0, arc(0, 10, -10, 0, 0), RAM, {
				ease = 1, boxes = { box(4.8, 5, 2, Vector3.new(0, 3.2, -2.6)) }, rush = { distance = 22, lift = 0, crash = 1.6 },
			}),
		},
		openers = { "Maul", "Slam", "Seize", "Ram" },
		clashRecoil = 0.55, clashWeight = 2.6, heft = 0.8,
	},
	StalkerClaws = {
		id = "StalkerClaws", version = 1, hands = 0, limbs = { "FrontRightLeg", "FrontLeftLeg" }, bend = 0.2, flesh = true,
		-- three claws: they rake, they do not cut a body in two
		boxes = {
			box(0.12, 0.5, 0.75, Vector3.new(-0.28, 0, -0.2)), box(0.12, 0.5, 0.75, Vector3.new(0, 0, -0.2)),
			box(0.12, 0.5, 0.75, Vector3.new(0.28, 0, -0.2)),
		},
		moves = {
			Claw = move("Claw", 0.45, 0.14, 0.4, 1, arc(60, 60, -60, -40, 35), CLAW, { next = { "Claw", "Bite" } }),
			-- For whoever has got inside the reach of its paws.
			Bite = move("Bite", 0.5, 0.12, 0.55, 1, arc(90, 20, -20, -45, 40), BITE, { limbs = { "Jaw" }, boxes = { box(1.1, 1, 1.1, Vector3.new(0, 0.1, 0.35)) } }),
			-- Out of a distance, with both paws ahead: whoever is under it when it lands lies on their back.
			Pounce = move("Pounce", 0.7, 0.5, 0.75, 0, arc(0, 10, -10, 0, 0), POUNCE, {
				ease = 1, boxes = { box(2, 2, 1.6, Vector3.new(0, 1.7, -3.4)) }, rush = { distance = 14, lift = 2.4, crash = 0.8 },
			}),
			-- Up the wall beside it, there it turns its head, and down on somebody. It flies over whoever stands close by.
			Drop = move("Drop", 1.3, 0.55, 0.85, 0, arc(0, 10, -10, 0, 0), DROP, {
				ease = 1, cancelUntil = 0.11, boxes = { box(2, 2, 1.6, Vector3.new(0, 1.7, -3.4)) },
				rush = { distance = 15, lift = 0, crash = 0.9, climb = { height = 8.5, gap = 2.6 } },
			}),
		},
		openers = { "Claw", "Bite", "Pounce", "Drop" },
		clashRecoil = 0.45, clashWeight = 0.9, heft = 0.35,
	},
	ColossusFists = {
		id = "ColossusFists", version = 1, hands = 0, limbs = ARMS, bend = 0.2, flesh = true,
		boxes = { STONE },
		moves = {
			-- Low and all the way around, fist and forearm: under it there is no room, behind it there is. No lower than 28 degrees:
			-- its left hand is the larger one and would go through the ground.
			Sweep = move("Sweep", 1, 0.34, 1.05, 0, arc(0, 95, -80, -28, 0), SWEEP, { boxes = { STONE, FOREARM } }),
			-- One fist straight down on whoever stands still.
			Strike = move("Strike", 0.85, 0.2, 0.85, 0, arc(90, 80, -60, 0, 0), STRIKE, { ease = 1.6, boxes = { STONE, FOREARM } }),
			Crush = move("Crush", 1.3, 0.22, 1.4, 0, arc(90, 80, -60, 0, 0), CRUSH, { ease = 1.9, boxes = { STONE, FOREARM }, quake = { radius = 9, stagger = 0.7, shove = 18, knockdown = true } }),
			-- For those who think that its feet are a safe place.
			Stomp = move("Stomp", 0.75, 0.16, 0.8, 0, arc(90, -30, 30, 0, 0), STOMP, {
				limbs = LEGS, boxes = { box(2.4, 1.5, 4, Vector3.new(0, 0.5, -0.5)) }, ease = 1.8, quake = { radius = 6.5, stagger = 0.6, shove = 20 },
			}),
		},
		openers = { "Sweep", "Strike", "Crush", "Stomp" },
		clashRecoil = 0.5, clashWeight = 5, heft = 1,
	},
}

return {
	all = all,
	-- The guard line that meets a blow which a guard can stop at all.
	blocks = { Maul = "Left", Claw = "High" } :: { [string]: string },
}
