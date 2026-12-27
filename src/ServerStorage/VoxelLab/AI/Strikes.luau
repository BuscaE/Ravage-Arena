--!strict
-- Blows as they are meant: for every weapon what move, how high, how far off the other's middle, and from which gap takes
-- what off a body. Measured with tools/ai/strikes.luau against a Player who stands and one who comes walking; the
-- opponents that carry a weapon share its table. Data only: when and which of them is chosen is Offence and Tactics.

-- `pitch` is the aim, `yaw` how far off the other's middle the body is turned (degrees, negative = to its own right;
-- mirrored when the weapon is in the left hand), near..far the gap at which the outer part of the blade arrives. `finish`
-- blows go through the middle, the rest cost an arm, a leg or a wound, whether the other stands or comes. Low sweeps
-- are rare: they take both legs of whoever is just stepping into a blow of their own.
export type Strike = { move: string, pitch: number, yaw: number, near: number, far: number, weight: number, finish: boolean?,
	beside: boolean?, -- true: for somebody at its side, without turning to them first; false: only for somebody in front of it
	wild: boolean?, -- a blunder: beside the other, whether they stand or come; it scratches or takes an arm, and opens the one who strikes
	grab: boolean?, -- takes hold of them: seldom, unless they hide behind a guard
}

local function strike(move: string, pitch: number, yaw: number, near: number, far: number, weight: number, finish: boolean?): Strike
	return { move = move, pitch = pitch, yaw = yaw, near = near, far = far, weight = weight, finish = finish }
end

local function wild(move: string, pitch: number, yaw: number, near: number, far: number): Strike
	return { move = move, pitch = pitch, yaw = yaw, near = near, far = far, weight = 1, wild = true }
end

local Strikes: { [string]: { Strike } } = {
	Longsword = { -- deadly from 3.8 to 5.8, whatever the height: limbs are taken with the tip, or by the chop past the head
		strike("Chop", -0.3, 20, 2.8, 4.6, 6), -- an arm, or a deep cut
		strike("Chop", -0.1, -20, 3.8, 6.2, 2), -- the other arm of whoever comes
		strike("Backslash", -0.2, -20, 5.8, 6.7, 2), -- an arm
		strike("Slash", -0.2, 0, 2.4, 3.2, 3), -- an arm, chest to chest: quick enough for an answer
		strike("Slash", -0.4, 0, 6.2, 7, 3), -- an arm, or a cut
		strike("Slash", -0.2, 20, 6.7, 7.4, 3), -- an arm
		strike("Backslash", -0.2, 20, 6.3, 7.2, 2), -- an arm
		strike("Slash", -0.2, 0, 3.8, 5.5, 2, true),
		strike("Backslash", -0.2, 0, 3.6, 5, 1, true),
		strike("Chop", -0.1, 0, 4.4, 5.4, 2, true),
		wild("Chop", -0.3, 35, 3, 6.4),
		wild("Chop", -0.3, -35, 3, 6.4),
	},
	Katana = { -- deadly from 3.8 to 5.8 like the longsword
		strike("Kesa", -0.6, 35, 3.4, 6.6, 4), -- an arm, or a deep cut
		strike("Kesa", -0.6, -20, 4, 6.2, 2), -- a leg
		strike("Crosscut", -0.2, 20, 2.6, 3.7, 3), -- an arm, chest to chest
		strike("Kesa", -0.2, 0, 6.4, 7.4, 3), -- an arm, with the tip
		strike("Rise", -0.2, 0, 6.4, 7.4, 3), -- an arm
		strike("Crosscut", -0.2, 0, 6.4, 7.4, 1), -- an arm
		strike("Rise", -0.6, 0, 5.2, 6.2, 1), -- a leg
		strike("Kesa", -0.2, 0, 4, 5.5, 2, true),
		strike("Rise", -0.2, 0, 3.4, 5.4, 1, true),
		strike("Crosscut", -0.2, 0, 4, 5.5, 2, true),
		wild("Kesa", -0.3, 50, 3.4, 6.8),
	},
	Hammer = { -- gaps at the start of the windup: the step into the blow is in them
		strike("Swing", 0, 35, 2.8, 6.2, 8), -- an arm, or a crushed shoulder
		strike("Swing", -0.2, 35, 7.1, 8, 2), -- an arm, with the far end
		strike("Smash", 0, 20, 2.6, 5, 3), -- the slow one, beside the head: an arm
		strike("Smash", -0.2, -20, 4, 6, 3), -- the other arm
		strike("Swing", 0, 0, 4.5, 7, 2, true),
		strike("Smash", 0, 0, 3.5, 6, 2, true),
		wild("Smash", -0.3, 40, 3.4, 7),
		wild("Smash", -0.3, -35, 3.4, 7),
	},
	Gladius = { -- the thrusts wound and take an arm; a low cut takes both legs of whoever is just stepping into a blow
		strike("Stab", -0.2, 0, 3.4, 6.6, 6), -- an arm, or a hole
		strike("Stab", -0.4, 0, 3.4, 5.8, 2), -- a leg, or a hole
		strike("Stab", 0, 0, 3.6, 6.2, 2), -- an arm
		strike("Cut", -0.2, 20, 6, 6.9, 3), -- an arm, with the tip
		strike("Cut", -0.2, 0, 3.4, 5, 2, true),
		strike("Cleave", -0.1, 0, 3.8, 5, 2, true),
		wild("Stab", -0.2, 38, 3.4, 6.6),
		wild("Stab", -0.2, -30, 3.4, 6.6),
	},
	TwinBlades = { -- turned aside or low they take limbs from any gap
		strike("LeftCut", 0, 0, 2.6, 4, 4), -- an arm
		strike("RightCut", 0, 0, 2.6, 4, 4), -- an arm
		strike("Cross", -0.4, 35, 2.6, 4.2, 3), -- an arm
		strike("Dart", -0.2, 20, 2.8, 5, 3), -- an arm of whoever comes, or a cut
		strike("LeftCut", -0.2, 20, 5.1, 6, 2), -- an arm, or a cut
		strike("Dart", -0.6, 0, 3, 5.4, 2), -- a leg
		strike("LeftCut", -0.6, 20, 2.8, 5.2, 1), -- a leg
		strike("RightCut", -0.6, -20, 2.8, 5.2, 1), -- a leg
		strike("RightCut", -0.2, 0, 3, 4.4, 2, true),
		strike("LeftCut", -0.2, 0, 3, 4.4, 2, true),
		strike("Cross", -0.2, 0, 3, 4.4, 2, true),
		strike("Dart", -0.4, 0, 3.6, 5.4, 2, true),
		wild("Dart", -0.3, 35, 3, 5.6),
		wild("Dart", -0.3, -35, 3, 5.6),
	},
	Spear = { -- the point wounds, the sweep takes a limb or kills; nothing nearer than its head
		strike("Thrust", -0.2, 0, 4.6, 7.8, 5), -- a hole in the trunk
		strike("Thrust", -0.6, 0, 4.2, 6.4, 4), -- a leg
		strike("Thrust", -0.2, 20, 2.8, 3.6, 1), -- an arm
		strike("Sweep", -0.2, -35, 6.2, 7.4, 3), -- an arm
		strike("Sweep", -0.2, -20, 3.8, 4.4, 2), -- the other arm
		strike("Sweep", -0.6, 0, 4.4, 6.2, 2), -- a leg
		strike("Sweep", -0.2, 0, 5, 5.6, 2, true),
		strike("Sweep", -0.4, 20, 5, 5.6, 2, true),
		strike("Thrust", -0.2, 0, 5.6, 6.8, 1, true), -- into a hole that is there
		wild("Thrust", -0.2, 32, 3.6, 7.6),
		wild("Thrust", -0.2, -30, 3.6, 7.6),
	},
	-- Whatever these touch they crush. Which one comes tells where one stands: the arm goes all the way round, the fists come
	-- down in front.
	RavagerFists = {
		{ move = "Slam", pitch = 0, yaw = 0, near = 3.4, far = 7.4, weight = 1, beside = false },
		{ move = "Maul", pitch = -0.4, yaw = 0, near = 3.4, far = 7.2, weight = 1, beside = true },
		{ move = "Seize", pitch = 0, yaw = 0, near = 4, far = 7.8, weight = 0.25, beside = false, grab = true },
	},
	-- None of them kills whoever is whole. High claws rake the chest and take an arm at the end of their reach; low ones and the
	-- teeth take a leg, and the second leg is the end: so they come seldom.
	StalkerClaws = {
		{ move = "Claw", pitch = 0.6, yaw = 0, near = 2.6, far = 6.6, weight = 2.5 },
		{ move = "Claw", pitch = 0.1, yaw = 0, near = 3.4, far = 6.4, weight = 0.8 },
		{ move = "Bite", pitch = -0.2, yaw = 0, near = 2.6, far = 7.2, weight = 0.6 },
	},
	-- All of them kill. The foot is for its feet; one step out from there the arms come down.
	ColossusFists = {
		{ move = "Stomp", pitch = 0, yaw = 0, near = 0, far = 5.4, weight = 2.5 },
		{ move = "Sweep", pitch = 0, yaw = 0, near = 4.6, far = 8.4, weight = 2 },
		{ move = "Strike", pitch = 0, yaw = 0, near = 5, far = 8.2, weight = 2, beside = false },
		{ move = "Crush", pitch = 0, yaw = 0, near = 5.4, far = 9.4, weight = 1.5, beside = false },
	},
	Cleaver = { -- between the two rims everything it meets is cut in half
		strike("Execute", -0.6, 20, 3.2, 5.6, 4), -- an arm
		strike("Execute", -0.6, -20, 3.2, 7.4, 4), -- a leg
		strike("Cleave", -0.6, -35, 3.8, 4.6, 2), -- a leg, from close up
		strike("Cleave", -0.2, 20, 3.2, 4.4, 2), -- an arm, from close up
		strike("Reap", -0.4, 0, 7.4, 8, 2), -- an arm, with the far end
		strike("Execute", -0.2, 0, 4, 6.2, 3, true),
		strike("Reap", -0.2, 0, 3.8, 6.4, 3, true),
		strike("Cleave", -0.2, 0, 5.2, 7.2, 2, true),
		wild("Execute", -0.3, 40, 3.6, 7),
	},
}

return Strikes
