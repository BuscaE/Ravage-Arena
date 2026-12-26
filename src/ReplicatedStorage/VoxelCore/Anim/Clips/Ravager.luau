--!strict
-- The Ravager: a hunchback whose knuckles nearly touch the ground. Written by hand, see Keys. Hands are in its own arm lengths
-- (6 studs), the rest in leg lengths (3.2 studs): its legs are short, so what looks large here is not.

local Keys = require(script.Parent.Parent.Keys)

-- Bent over at the hips and in the back, legs apart, arms hanging in front.
local STANCE: { [string]: number } = {
	PelvisY = -0.14, PelvisZ = 0.1, PelvisPitch = -0.2, TorsoPitch = -0.3, HeadPitch = 0.05,
	RightHandX = 0.1, RightHandY = -0.72, RightHandZ = -0.52, RightElbow = 0.7,
	LeftHandX = 0.1, LeftHandY = -0.72, LeftHandZ = -0.52, LeftElbow = 0.7,
	RightFootX = 0.2, RightFootZ = 0.14, RightFootYaw = 0.35, LeftFootX = 0.2, LeftFootZ = -0.12, LeftFootYaw = 0.35,
}
local function stand(more: { [string]: { number } }): { [string]: { number } }
	local tracks = {}
	for name, value in STANCE do
		tracks[name] = { value }
	end
	for name, list in more do
		tracks[name] = list
	end
	return tracks
end

return {
	Ravager_Idle = Keys.loop(3.4, stand({
		PelvisY = { 0, -0.14, 0.5, -0.17, 1, -0.14 },
		TorsoPitch = { 0, -0.3, 0.45, -0.24, 1, -0.3 }, TorsoYaw = { 0, 0, 0.25, 0.04, 0.75, -0.04, 1, 0 },
		HeadPitch = { 0, 0.05, 0.5, 0.0, 1, 0.05 }, HeadYaw = { 0, 0, 0.3, 0.12, 0.7, -0.12, 1, 0 },
		RightHandY = { 0, -0.72, 0.5, -0.7, 1, -0.72 }, LeftHandY = { 0, -0.72, 0.55, -0.7, 1, -0.72 },
	})),
	-- The right foot touches down at 0. Shoulders roll against the hips, the arms swing far.
	Ravager_Walk = Keys.loop(1.1, stand({
		PelvisY = { 0, -0.19, 0.25, -0.12, 0.5, -0.19, 0.75, -0.12, 1, -0.19 }, PelvisX = { 0, 0, 0.25, 0.05, 0.75, -0.05, 1, 0 },
		PelvisYaw = { 0, 0.12, 0.5, -0.12, 1, 0.12 }, PelvisRoll = { 0, 0, 0.25, -0.05, 0.75, 0.05, 1, 0 },
		TorsoYaw = { 0, -0.34, 0.5, 0.34, 1, -0.34 }, TorsoRoll = { 0, 0, 0.25, 0.09, 0.75, -0.09, 1, 0 },
		RightHandZ = { 0, -0.28, 0.5, -0.74, 1, -0.28 }, RightHandY = { 0, -0.78, 0.5, -0.6, 1, -0.78 },
		LeftHandZ = { 0, -0.74, 0.5, -0.28, 1, -0.74 }, LeftHandY = { 0, -0.6, 0.5, -0.78, 1, -0.6 },
	})),
	Ravager_Run = Keys.loop(0.8, stand({
		PelvisY = { 0, -0.2, 0.2, -0.06, 0.5, -0.2, 0.7, -0.06, 1, -0.2 }, PelvisPitch = { -0.32 }, TorsoPitch = { -0.42 }, HeadPitch = { 0.12 },
		PelvisYaw = { 0, 0.2, 0.5, -0.2, 1, 0.2 }, PelvisRoll = { 0, 0, 0.25, -0.08, 0.75, 0.08, 1, 0 },
		TorsoYaw = { 0, -0.5, 0.5, 0.5, 1, -0.5 }, TorsoRoll = { 0, 0, 0.25, 0.12, 0.75, -0.12, 1, 0 },
		RightHandZ = { 0, -0.12, 0.5, -0.88, 1, -0.12 }, RightHandY = { 0, -0.86, 0.5, -0.36, 1, -0.86 },
		LeftHandZ = { 0, -0.88, 0.5, -0.12, 1, -0.88 }, LeftHandY = { 0, -0.36, 0.5, -0.86, 1, -0.36 },
	})),
	-- Turns away with the arm far out behind it, then hips, shoulders and fist come around one after the other.
	RavagerFists_Maul = Keys.blow({ 0.7, 0.22, 0.75 }, STANCE, {
		PelvisYaw = { 0.6, -0.5, 0.85, -0.45, 1.5, 0.25, 2, 0.45, 2.3, 0.45 }, PelvisZ = { 0.6, 0.2, 1.2, -0.05, 2, -0.12, 2.3, -0.08 },
		PelvisY = { 0.6, -0.2, 1.2, -0.22, 2, -0.24, 2.3, -0.2 },
		TorsoYaw = { 0.65, -0.75, 0.9, -0.72, 1.5, 0.2, 2, 0.75, 2.25, 0.82 }, TorsoPitch = { 0.6, -0.12, 1.3, -0.34, 2, -0.38 },
		TorsoRoll = { 0.6, -0.12, 1.5, 0.05, 2, 0.12 }, HeadYaw = { 0.6, 0.1, 2, -0.1 },
		RightHandX = { 0.35, 0.5, 0.75, 0.82, 1, 0.86, 1.3, 0.55, 1.6, -0.05, 2, -0.52, 2.25, -0.58 },
		RightHandY = { 0.35, -0.35, 0.75, 0.05, 1, 0.02, 1.5, -0.2, 2, -0.22, 2.3, -0.3 },
		RightHandZ = { 0.35, -0.1, 0.75, 0.38, 1, 0.12, 1.3, -0.72, 1.6, -0.9, 2, -0.62, 2.3, -0.48 },
		RightElbow = { 0.8, 1.1, 1.5, 1.2, 2, 1.2 },
		LeftHandX = { 0.7, 0.05, 1.5, 0.35, 2.2, 0.45 }, LeftHandZ = { 0.7, -0.7, 1.6, -0.2, 2.2, 0.05 }, LeftHandY = { 0.7, -0.48, 1.6, -0.56, 2.2, -0.58 },
		Arc = { 0.7, 0, 1, 1, 2.05, 1, 2.35, 0 },
	}, {
		RightFoot = { { 0.08, 0.42, 0.22, 0.34 }, { 2.62, 2.92 } }, LeftFoot = { { 0.46, 0.85, 0.2, -0.36 }, { 2.25, 2.58 } },
	}),
	-- Rears up, both fists together over its head, and falls forward with them.
	RavagerFists_Slam = Keys.blow({ 0.95, 0.18, 0.95 }, STANCE, {
		PelvisY = { 0.3, -0.24, 0.7, -0.02, 0.92, -0.01, 1.5, -0.2, 2, -0.36, 2.35, -0.34 }, PelvisZ = { 0.7, 0.16, 1, 0.12, 2, -0.05, 2.35, -0.05 },
		PelvisPitch = { 0.3, -0.28, 0.75, 0.14, 0.92, 0.14, 1.5, -0.25, 2, -0.5, 2.35, -0.48 },
		TorsoPitch = { 0.3, -0.45, 0.75, 0.3, 0.92, 0.32, 1.5, -0.35, 2, -0.72, 2.35, -0.68 }, HeadPitch = { 0.75, 0.2, 1.6, -0.1, 2, 0.1 },
		RightHandX = { 0.4, -0.3, 0.75, -0.52, 1, -0.55, 2, -0.6, 2.35, -0.58 }, LeftHandX = { 0.4, -0.3, 0.75, -0.52, 1, -0.55, 2, -0.6, 2.35, -0.58 },
		RightHandY = { 0.4, -0.2, 0.75, 0.74, 0.95, 0.74, 1.4, 0.42, 2, 0.03, 2.35, -0.01 }, LeftHandY = { 0.4, -0.2, 0.75, 0.74, 0.95, 0.74, 1.4, 0.42, 2, 0.03, 2.35, -0.01 },
		RightHandZ = { 0.4, -0.6, 0.75, -0.12, 0.95, -0.06, 1.4, -0.42, 2, -0.52, 2.35, -0.5 }, LeftHandZ = { 0.4, -0.6, 0.75, -0.12, 0.95, -0.06, 1.4, -0.42, 2, -0.52, 2.35, -0.5 },
		RightElbow = { 0.75, 1, 2, 0.9 }, LeftElbow = { 0.75, 1, 2, 0.9 },
	}, {
		RightFoot = { { 0.05, 0.35, 0.24, 0.2 }, { 2.62, 2.92 } }, LeftFoot = { { 0.38, 0.7, 0.24, -0.26 }, { 2.3, 2.58 } },
	}),
}
