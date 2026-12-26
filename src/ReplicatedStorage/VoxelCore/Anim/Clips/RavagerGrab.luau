--!strict
-- How the Ravager takes hold of somebody and throws them. Written by hand, see Keys. The hand goes where the clip says and
-- not along an arc (Arc 0): what hangs in it goes with it.

local Keys = require(script.Parent.Parent.Keys)
local Stances = require(script.Parent.Parent.Stances)

local STANCE = Stances.Ravager

return {
	-- Draws the open hand back low beside the hip, then it shoots forward and up at a man's waist.
	RavagerFists_Seize = Keys.blow({ 0.95, 0.26, 0.8 }, STANCE, {
		PelvisYaw = { 0.6, -0.35, 0.9, -0.3, 2, 0.3, 2.3, 0.25 }, PelvisZ = { 0.6, 0.2, 1.1, 0.05, 2, -0.12, 2.3, -0.08 },
		PelvisY = { 0.6, -0.2, 1.5, -0.24, 2, -0.24, 2.3, -0.2 },
		TorsoYaw = { 0.65, -0.45, 0.9, -0.4, 2, 0.35, 2.3, 0.3 }, TorsoPitch = { 0.6, -0.4, 2, -0.42, 2.3, -0.38 },
		HeadYaw = { 0.65, 0.4, 2, -0.35 },
		RightHandX = { 0.5, 0.3, 0.8, 0.2, 1, -0.1, 1.4, -0.22, 2, -0.3, 2.3, -0.2 },
		RightHandY = { 0.5, -0.6, 0.8, -0.55, 1, -0.52, 1.4, -0.44, 2, -0.35, 2.3, -0.38 },
		RightHandZ = { 0.5, 0.1, 0.8, 0.12, 1, -0.2, 1.4, -0.62, 2, -0.9, 2.3, -0.8 },
		RightElbow = { 0.8, 1, 1.5, 0.8 },
		RightTwist = { 0.5, 0, 2.3, 0 }, RightWristX = { 0.5, 0, 2.3, 0 }, RightWristY = { 0.5, 0, 2.3, 0 },
	}, {
		RightFoot = { { 0.1, 0.45, 0.22, 0.3 }, { 2.6, 2.92 } }, LeftFoot = { { 0.6, 1, 0.2, -0.4 }, { 2.2, 2.55 } },
	}),
	-- Up before its face (0.35), there it looks at what it has and shakes it, then over the head (0.95) and away.
	RavagerFists_Throw = Keys.blow({ 1.35, 0.24, 0.75 }, STANCE, {
		PelvisY = { 0.3, -0.1, 0.7, -0.08, 0.95, -0.02, 1.4, -0.12, 2, -0.24, 2.3, -0.22 }, PelvisZ = { 0.3, 0.05, 0.7, 0.05, 0.95, 0.16, 2, -0.12, 2.3, -0.1 },
		PelvisPitch = { 0.3, -0.05, 0.7, -0.05, 0.95, 0.12, 1.5, -0.2, 2, -0.4, 2.3, -0.36 },
		TorsoPitch = { 0.3, -0.05, 0.7, -0.05, 0.95, 0.25, 1.5, -0.2, 2, -0.42, 2.3, -0.4 }, TorsoYaw = { 0.3, 0.2, 0.7, 0.2, 0.95, -0.3, 2, 0.35, 2.3, 0.3 },
		HeadPitch = { 0.3, 0.1, 0.7, 0.05, 0.95, 0.25, 2, 0.1 }, HeadYaw = { 0.3, -0.15, 0.7, -0.15, 0.95, 0 },
		RightHandX = { 0.3, -0.15, 0.4, -0.05, 0.48, -0.22, 0.56, -0.05, 0.64, -0.2, 0.72, -0.12, 0.95, 0.1, 1.45, -0.05, 2, -0.2, 2.3, -0.1 },
		RightHandY = { 0.3, 0.12, 0.7, 0.14, 0.95, 0.78, 1.2, 0.76, 1.45, 0.5, 2, 0.12, 2.3, -0.05 },
		RightHandZ = { 0.3, -0.8, 0.7, -0.78, 0.95, -0.02, 1.2, -0.35, 1.45, -0.74, 2, -0.9, 2.3, -0.75 },
		RightElbow = { 0.3, 0.8, 0.95, 0.9, 2, 0.7 },
		LeftHandX = { 0.4, 0.4, 2, 0.4 }, LeftHandZ = { 0.4, -0.2, 0.95, -0.55, 2, 0.05 }, LeftHandY = { 0.4, -0.5, 0.95, -0.2, 2, -0.55 },
		RightTwist = { 0.1, 0, 2.3, 0 }, RightWristX = { 0.1, 0, 2.3, 0 }, RightWristY = { 0.1, 0, 2.3, 0 },
		LeftTwist = { 0.3, 0, 2, 0 }, LeftWristX = { 0.3, 0, 2, 0 }, LeftWristY = { 0.3, 0, 2, 0 }, Both = { 0.15, 1, 0.35, 0, 1.8, 0, 2.3, 1 },
	}, {
		RightFoot = { { 0.05, 0.25, 0.24, 0.24 }, { 2.62, 2.92 } }, LeftFoot = { { 0.68, 0.92, 0.24, -0.34 }, { 2.3, 2.58 } },
	}),
	-- Head and shoulders go down between its fists, one foot scrapes the ground twice, then it gallops. Legs, arms and back run by
	-- themselves (Gait, Moves): here they only stand and scrape.
	RavagerFists_Ram = Keys.blow({ 1.05, 0.75, 0.95 }, STANCE, {
		PelvisY = { 0.3, -0.08, 0.6, -0.2, 0.95, -0.22, 1.2, -0.16, 1.9, -0.16, 2.3, -0.24, 2.6, -0.14 }, PelvisZ = { 0.3, 0.24, 0.95, 0.32, 1.15, -0.05, 1.9, -0.05, 2.3, 0.26, 2.7, 0.14 },
		PelvisPitch = { 0.3, -0.16, 0.6, -0.36, 0.95, -0.4, 1.15, -0.34, 1.9, -0.3, 2.3, -0.08, 2.7, -0.18 },
		TorsoPitch = { 0.3, -0.3, 0.6, -0.55, 0.95, -0.6, 1.15, -0.42, 1.9, -0.4, 2.3, -0.2, 2.7, -0.4 },
		HeadPitch = { 0.3, 0.25, 0.6, -0.02, 0.95, -0.12, 1.15, 0.02, 1.9, 0.02, 2.3, 0.2 }, HeadYaw = { 0.62, 0, 0.7, 0.14, 0.8, -0.14, 0.9, 0 },
	}, {
		RightFoot = { { 0.28, 0.42, 0.2, -0.16 }, { 0.44, 0.52, 0.2, 0.34, 0.02 }, { 0.54, 0.66, 0.2, -0.16 }, { 0.68, 0.76, 0.2, 0.36, 0.02 }, { 2.5, 2.8 } },
	}),
}
