--!strict
-- The Colossus: upright, heavy, never in a hurry. Written by hand, see Keys. Hands in its arm lengths (7.75 studs), the rest in
-- its leg lengths (5.5 studs).

local Keys = require(script.Parent.Parent.Keys)

local STANCE: { [string]: number } = {
	PelvisY = -0.05, PelvisPitch = -0.05, TorsoPitch = -0.14, HeadPitch = -0.12,
	RightHandX = 0.12, RightHandY = -0.9, RightHandZ = -0.26, RightElbow = 0.6,
	LeftHandX = 0.12, LeftHandY = -0.9, LeftHandZ = -0.26, LeftElbow = 0.6,
	RightFootX = 0.08, RightFootZ = 0.1, RightFootYaw = 0.2, LeftFootX = 0.08, LeftFootZ = -0.1, LeftFootYaw = 0.2,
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
	Colossus_Idle = Keys.loop(5, stand({
		PelvisY = { 0, -0.05, 0.5, -0.065, 1, -0.05 }, TorsoPitch = { 0, -0.14, 0.5, -0.1, 1, -0.14 }, TorsoYaw = { 0, 0, 0.25, 0.03, 0.75, -0.03, 1, 0 },
		HeadYaw = { 0, 0, 0.3, 0.1, 0.7, -0.1, 1, 0 },
	})),
	Colossus_Walk = Keys.loop(1.8, stand({
		PelvisY = { 0, -0.1, 0.25, -0.04, 0.5, -0.1, 0.75, -0.04, 1, -0.1 }, PelvisX = { 0, 0, 0.25, 0.05, 0.75, -0.05, 1, 0 },
		PelvisYaw = { 0, 0.1, 0.5, -0.1, 1, 0.1 }, PelvisRoll = { 0, 0, 0.25, -0.04, 0.75, 0.04, 1, 0 },
		TorsoYaw = { 0, -0.22, 0.5, 0.22, 1, -0.22 }, TorsoRoll = { 0, 0, 0.25, 0.07, 0.75, -0.07, 1, 0 },
		RightHandZ = { 0, 0.05, 0.5, -0.5, 1, 0.05 }, RightHandY = { 0, -0.95, 0.5, -0.82, 1, -0.95 },
		LeftHandZ = { 0, -0.5, 0.5, 0.05, 1, -0.5 }, LeftHandY = { 0, -0.82, 0.5, -0.95, 1, -0.82 },
	}), { Speed = 1.1, Cadence = 0.6, Stance = 0.62, Feet = 0.5, Step = 0.14 }),
	Colossus_Run = Keys.loop(1.5, stand({
		PelvisY = { 0, -0.13, 0.25, -0.05, 0.5, -0.13, 0.75, -0.05, 1, -0.13 }, PelvisPitch = { -0.12 }, TorsoPitch = { -0.22 },
		PelvisYaw = { 0, 0.14, 0.5, -0.14, 1, 0.14 }, TorsoYaw = { 0, -0.32, 0.5, 0.32, 1, -0.32 }, TorsoRoll = { 0, 0, 0.25, 0.09, 0.75, -0.09, 1, 0 },
		RightHandZ = { 0, 0.16, 0.5, -0.66, 1, 0.16 }, RightHandY = { 0, -0.92, 0.5, -0.68, 1, -0.92 },
		LeftHandZ = { 0, -0.66, 0.5, 0.16, 1, -0.66 }, LeftHandY = { 0, -0.68, 0.5, -0.92, 1, -0.68 },
	}), { Speed = 2.6, Cadence = 0.75, Stance = 0.5, Feet = 0.5, Step = 0.18 }),
	-- Goes down on bent knees first, then the arm mows from its right to its left.
	ColossusFists_Sweep = Keys.blow({ 1, 0.34, 1.05 }, STANCE, {
		PelvisY = { 0.6, -0.2, 1, -0.22, 2, -0.24, 2.3, -0.2 }, PelvisZ = { 0.6, 0.12, 2, -0.02 }, PelvisPitch = { 0.7, -0.22, 2, -0.34, 2.3, -0.3 },
		PelvisYaw = { 0.65, -0.4, 0.9, -0.36, 1.5, 0.2, 2, 0.42, 2.3, 0.42 },
		TorsoPitch = { 0.7, -0.4, 1.5, -0.62, 2, -0.6, 2.3, -0.5 }, TorsoYaw = { 0.65, -0.65, 0.9, -0.62, 1.5, 0.15, 2, 0.7, 2.25, 0.76 },
		HeadPitch = { 0.7, -0.35, 2.2, -0.35 },
		RightHandX = { 0.4, 0.55, 0.8, 0.86, 1, 0.88, 1.35, 0.55, 1.65, -0.05, 2, -0.5, 2.25, -0.56 },
		RightHandY = { 0.4, -0.6, 0.8, -0.35, 1, -0.36, 1.5, -0.42, 2, -0.4, 2.3, -0.5 },
		RightHandZ = { 0.4, -0.05, 0.8, 0.28, 1, 0.08, 1.35, -0.66, 1.65, -0.86, 2, -0.6, 2.3, -0.45 },
		LeftHandZ = { 0.8, -0.5, 1.6, 0, 2.2, 0.2 }, LeftHandX = { 0.8, 0.1, 1.8, 0.4, 2.3, 0.4 }, LeftHandY = { 0.75, -0.6, 1.1, -0.66, 2.2, -0.85 },
		Arc = { 0.7, 0, 1, 1, 2.05, 1, 2.35, 0 },
	}, {
		RightFoot = { { 0.08, 0.4, 0.16, 0.18 }, { 2.6, 2.92 } }, LeftFoot = { { 0.44, 0.78, 0.16, -0.18 }, { 2.22, 2.56 } },
	}),
	ColossusFists_Strike = Keys.blow({ 0.85, 0.2, 0.85 }, STANCE, {
		PelvisY = { 0.6, -0.08, 1, -0.1, 2, -0.22, 2.3, -0.2 }, PelvisPitch = { 0.6, 0.02, 1, -0.05, 2, -0.42, 2.3, -0.38 }, PelvisYaw = { 0.65, -0.18, 1, -0.05, 2, 0.12, 2.3, 0.12 },
		TorsoPitch = { 0.65, 0.12, 0.95, 0.08, 2, -0.75, 2.3, -0.7 }, TorsoYaw = { 0.65, -0.35, 0.9, -0.28, 1.4, 0.1, 2, 0.22, 2.3, 0.2 }, HeadPitch = { 0.6, -0.3, 2, -0.3 },
		RightHandX = { 0.65, 0.05, 1, -0.2, 1.3, -0.45, 1.6, -0.52, 2, -0.52, 2.3, -0.5 }, RightHandY = { 0.4, -0.2, 0.7, 0.55, 0.95, 0.6, 1.5, 0.2, 2, -0.18, 2.3, -0.2 },
		RightHandZ = { 0.4, -0.3, 0.7, 0.12, 0.95, 0, 1.5, -0.5, 2, -0.56, 2.3, -0.54 }, RightElbow = { 0.7, 0.9, 2, 0.6 },
		LeftHandZ = { 0.7, -0.5, 1.6, 0.1, 2.3, 0.15 }, LeftHandY = { 0.7, -0.75, 1.8, -0.88 }, LeftHandX = { 0.8, 0.15, 2, 0.35 },
	}, {
		RightFoot = { { 0.05, 0.38, 0.1, 0.18 }, { 2.62, 2.94 } }, LeftFoot = { { 0.42, 0.8, 0.1, -0.2 }, { 2.24, 2.58 } },
	}),
	ColossusFists_Crush = Keys.blow({ 1.3, 0.22, 1.4 }, STANCE, {
		PelvisY = { 0.3, -0.12, 0.7, 0, 0.92, 0, 1.5, -0.14, 2, -0.24, 2.35, -0.22 }, PelvisZ = { 0.7, 0.08, 2, 0.02, 2.35, 0.02 },
		PelvisPitch = { 0.3, -0.12, 0.75, 0.12, 0.92, 0.12, 1.5, -0.28, 2, -0.55, 2.35, -0.52 },
		TorsoPitch = { 0.3, -0.3, 0.75, 0.24, 0.92, 0.25, 1.5, -0.45, 2, -0.85, 2.35, -0.8 }, HeadPitch = { 0.75, 0, 1.6, -0.35, 2.3, -0.3 },
		RightHandX = { 0.4, -0.25, 0.75, -0.54, 1, -0.56, 2, -0.6, 2.35, -0.58 }, LeftHandX = { 0.4, -0.25, 0.75, -0.54, 1, -0.56, 2, -0.6, 2.35, -0.58 },
		RightHandY = { 0.4, -0.3, 0.75, 0.74, 0.95, 0.72, 1.4, 0.32, 2, -0.12, 2.35, -0.14 }, LeftHandY = { 0.4, -0.3, 0.75, 0.74, 0.95, 0.72, 1.4, 0.32, 2, -0.12, 2.35, -0.14 },
		RightHandZ = { 0.4, -0.55, 0.75, -0.12, 0.95, -0.04, 1.4, -0.44, 2, -0.56, 2.35, -0.54 }, LeftHandZ = { 0.4, -0.55, 0.75, -0.12, 0.95, -0.04, 1.4, -0.44, 2, -0.56, 2.35, -0.54 },
	}, {
		RightFoot = { { 0.05, 0.3, 0.16, 0.14 }, { 2.6, 2.9 } }, LeftFoot = { { 0.32, 0.58, 0.16, -0.18 }, { 2.26, 2.56 } },
	}),
	-- The right leg; the weight goes over the left one first.
	ColossusFists_Stomp = Keys.blow({ 0.75, 0.16, 0.8 }, STANCE, {
		PelvisX = { 0.4, -0.12, 1, -0.12, 2, -0.02 }, PelvisY = { 0.7, -0.04, 1, -0.05, 2, -0.14, 2.3, -0.12 }, PelvisRoll = { 0.6, 0.12, 1, 0.1, 2, -0.04 },
		TorsoRoll = { 0.6, -0.12, 1, -0.1, 2, 0.02 }, TorsoPitch = { 0.7, -0.05, 2, -0.34, 2.3, -0.3 }, HeadPitch = { 0.6, -0.35, 2.2, -0.35 },
		RightHandX = { 0.7, 0.4, 2, 0.35 }, LeftHandX = { 0.7, 0.45, 2, 0.35 }, RightHandY = { 0.7, -0.75, 2, -0.85 }, LeftHandY = { 0.7, -0.72, 2, -0.85 },
		RightFootY = { 0.15, 0, 0.7, 0.5, 0.95, 0.52, 1.5, 0.28, 2, 0, 2.35, 0, 2.6, 0.06, 2.85, 0 },
		RightFootZ = { 0.15, 0.1, 0.7, -0.32, 1, -0.45, 2, -0.52, 2.35, -0.52, 2.85, 0.1 }, RightFootPitch = { 0.6, -0.25, 1, -0.15, 2, 0 },
		RightFootX = { 0.15, 0.08, 0.7, -0.12, 1, -0.2, 2, -0.26, 2.35, -0.26, 2.85, 0.08 },
	}),
}
