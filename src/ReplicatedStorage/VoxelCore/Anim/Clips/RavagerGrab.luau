--!strict
-- How the Ravager takes hold of somebody and throws them. Written by hand, see Keys. The hand goes where the clip says and
-- not along an arc (Arc 0): what hangs in it goes with it.

local Keys = require(script.Parent.Parent.Keys)

-- As in Clips/Ravager.
local STANCE: { [string]: number } = {
	PelvisY = -0.14, PelvisZ = 0.1, PelvisPitch = -0.2, TorsoPitch = -0.3, HeadPitch = 0.05,
	RightHandX = 0.1, RightHandY = -0.72, RightHandZ = -0.52, RightElbow = 0.7,
	LeftHandX = 0.1, LeftHandY = -0.72, LeftHandZ = -0.52, LeftElbow = 0.7,
	RightFootX = 0.2, RightFootZ = 0.14, RightFootYaw = 0.35, LeftFootX = 0.2, LeftFootZ = -0.12, LeftFootYaw = 0.35,
}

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
		LeftHandX = { 0.7, 0.3, 2, 0.35 }, LeftHandZ = { 0.7, -0.62, 2, -0.3 }, LeftHandY = { 0.7, -0.41, 2, -0.54 },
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
	}, {
		RightFoot = { { 0.05, 0.25, 0.24, 0.24 }, { 2.62, 2.92 } }, LeftFoot = { { 0.68, 0.92, 0.24, -0.34 }, { 2.3, 2.58 } },
	}),
	-- Head and shoulders go down, one foot scrapes the ground twice, then it runs, arms bent at its sides. The legs run by
	-- themselves (Gait): here they only stand and scrape.
	RavagerFists_Ram = Keys.blow({ 1.05, 0.75, 0.95 }, STANCE, {
		PelvisY = { 0.3, -0.1, 0.6, -0.24, 0.95, -0.26, 1.2, -0.2, 1.9, -0.18, 2.3, -0.26, 2.6, -0.2 }, PelvisZ = { 0.3, 0.22, 0.95, 0.3, 1.15, -0.1, 1.9, -0.1, 2.3, 0.24, 2.7, 0.14 },
		PelvisPitch = { 0.3, -0.15, 0.6, -0.36, 0.95, -0.42, 1.15, -0.36, 1.9, -0.32, 2.3, 0, 2.7, -0.16 },
		TorsoPitch = { 0.3, -0.1, 0.6, -0.44, 0.95, -0.5, 1.15, -0.36, 1.9, -0.34, 2.3, 0, 2.7, -0.25 },
		HeadPitch = { 0.3, 0.25, 0.6, 0, 0.95, -0.1, 1.15, 0.1, 1.9, 0.12, 2.3, 0.2 }, HeadYaw = { 0.62, 0, 0.7, 0.14, 0.8, -0.14, 0.9, 0 },
		RightHandX = { 0.5, 0.2, 1, 0.22, 1.9, 0.24, 2.3, 0.35 }, LeftHandX = { 0.5, 0.2, 1, 0.22, 1.9, 0.24, 2.3, 0.35 },
		RightHandY = { 0.5, -0.6, 1, -0.5, 1.2, -0.42, 1.9, -0.42, 2.3, -0.4 }, LeftHandY = { 0.5, -0.6, 1, -0.5, 1.2, -0.42, 1.9, -0.42, 2.3, -0.4 },
		RightHandZ = { 0.5, -0.4, 1, -0.2, 1.2, -0.12, 1.9, -0.16, 2.3, -0.5 }, LeftHandZ = { 0.5, -0.4, 1, -0.2, 1.2, -0.12, 1.9, -0.16, 2.3, -0.5 },
		RightElbow = { 0.5, 1, 1, 1.4, 1.9, 1.4, 2.3, 0.8 }, LeftElbow = { 0.5, 1, 1, 1.4, 1.9, 1.4, 2.3, 0.8 },
	}, {
		RightFoot = { { 0.28, 0.42, 0.2, -0.16 }, { 0.44, 0.52, 0.2, 0.34, 0.02 }, { 0.54, 0.66, 0.2, -0.16 }, { 0.68, 0.76, 0.2, 0.36, 0.02 }, { 2.5, 2.8 } },
	}),
}
