--!strict
-- The Ravager: a hunchback whose knuckles nearly touch the ground. Written by hand, see Keys. Hands are in its own arm lengths
-- (6 studs), the rest in leg lengths (3.2 studs): its legs are short, so what looks large here is not.

local Keys = require(script.Parent.Parent.Keys)
local Stances = require(script.Parent.Parent.Stances)

local STANCE = Stances.Ravager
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
	-- On both fists; breath lifts the back between them. Its hands plant like feet, see Gait: where they stand (HandX, HandZ),
	-- and how far ahead of the hips they come down when it goes (Ahead).
	Ravager_Idle = Keys.loop(3.6, stand({
		PelvisY = { 0, -0.09, 0.5, -0.12, 1, -0.09 },
		TorsoPitch = { 0, -0.42, 0.45, -0.36, 1, -0.42 }, TorsoYaw = { 0, 0, 0.25, 0.05, 0.75, -0.05, 1, 0 }, TorsoRoll = { 0, 0, 0.3, 0.03, 0.8, -0.03, 1, 0 },
		HeadPitch = { 0, 0.02, 0.5, -0.03, 1, 0.02 }, HeadYaw = { 0, 0, 0.3, 0.14, 0.7, -0.14, 1, 0 },
	}), { HandX = 1.08, HandZ = -1.1, HandYaw = 0.25 }),
	-- The right foot touches down at 0. The shoulders dip onto the hand that carries, the hips over the foot that does.
	Ravager_Walk = Keys.loop(1.05, stand({
		PelvisY = { 0, -0.15, 0.22, -0.07, 0.5, -0.15, 0.72, -0.07, 1, -0.15 }, PelvisX = { 0, 0, 0.25, 0.07, 0.75, -0.07, 1, 0 },
		PelvisPitch = { -0.22 }, PelvisYaw = { 0, 0.14, 0.5, -0.14, 1, 0.14 }, PelvisRoll = { 0, 0, 0.25, -0.08, 0.75, 0.08, 1, 0 },
		TorsoPitch = { 0, -0.46, 0.2, -0.38, 0.5, -0.46, 0.7, -0.38, 1, -0.46 },
		TorsoYaw = { 0, -0.3, 0.5, 0.3, 1, -0.3 }, TorsoRoll = { 0, -0.05, 0.25, 0.13, 0.5, 0.05, 0.75, -0.13, 1, -0.05 },
		HeadPitch = { 0, -0.02, 0.2, 0.04, 0.5, -0.02, 0.7, 0.04, 1, -0.02 },
	}), { Speed = 2.8, Cadence = 0.95, Stance = 0.44, Feet = 0.5, Step = 0.16, Hands = 0.5, Lead = 0.42, Pair = 0.5, Lift = 0.3, Ahead = -1.15 }),
	-- Bounds: the legs throw it off the ground, both fists come down one right after the other, the back curls over them.
	Ravager_Run = Keys.loop(0.65, stand({
		PelvisY = { 0, -0.18, 0.12, -0.24, 0.44, 0.03, 0.7, -0.03, 1, -0.18 }, PelvisPitch = { 0, -0.08, 0.33, -0.22, 0.7, -0.42, 1, -0.08 },
		TorsoPitch = { 0, -0.4, 0.33, -0.1, 0.66, -0.46, 1, -0.4 }, HeadPitch = { 0, -0.02, 0.35, 0.14, 0.68, -0.04, 1, -0.02 },
		TorsoYaw = { 0, -0.08, 0.5, 0.08, 1, -0.08 },
	}), { Speed = 7.5, Cadence = 1.55, Stance = 0.27, Feet = 0.13, Step = 0.24, Hands = 0.34, Lead = 0.52, Pair = 0.13, Lift = 0.36, Ahead = -1.3 }),
	-- The left fist carries it all the way through: it turns away over it with the right arm far out behind, then hips, shoulders
	-- and fist come around one after the other, and the fist that struck comes down in front of it.
	RavagerFists_Maul = Keys.blow({ 0.7, 0.22, 0.75 }, STANCE, {
		PelvisYaw = { 0.6, -0.5, 0.85, -0.45, 1.5, 0.25, 2, 0.45, 2.35, 0.42 }, PelvisZ = { 0.6, 0.2, 1.2, -0.05, 2, -0.12, 2.35, -0.08 },
		PelvisY = { 0.25, -0.2, 0.6, -0.2, 1.2, -0.22, 2, -0.24, 2.4, -0.26 },
		TorsoYaw = { 0.65, -0.75, 0.9, -0.72, 1.5, 0.2, 2, 0.75, 2.3, 0.8 }, TorsoPitch = { 0.6, -0.12, 1.3, -0.34, 2, -0.38, 2.4, -0.5 },
		TorsoRoll = { 0.6, -0.12, 1.5, 0.05, 2, 0.12, 2.4, 0.14 }, HeadYaw = { 0.6, 0.1, 2, -0.1 }, HeadPitch = { 0.6, 0.08, 1.2, -0.05, 2.4, -0.08 },
		RightHandX = { 0.35, 0.5, 0.75, 0.82, 1, 0.86, 1.3, 0.55, 1.6, -0.05, 2, -0.52, 2.3, -0.5, 2.5, -0.42 },
		RightHandY = { 0.35, -0.35, 0.75, 0.05, 1, 0.02, 1.5, -0.2, 2, -0.22, 2.2, -0.35, 2.42, -0.72, 2.55, -0.7, 2.75, -0.6 },
		RightHandZ = { 0.35, -0.1, 0.75, 0.38, 1, 0.12, 1.3, -0.72, 1.6, -0.9, 2, -0.62, 2.42, -0.5 },
		RightElbow = { 0.8, 1.1, 1.5, 1.2, 2, 1.2 }, RightTwist = { 0.6, 0, 2.3, 0, 2.55, -0.5 }, RightWristX = { 0.6, 0, 2.3, 0, 2.55, 0.3 }, RightWristY = { 0.6, 0, 2.3, 0, 2.55, -0.4 },
		Arc = { 0.7, 0, 1, 1, 2.05, 1, 2.35, 0 },
	}, {
		RightFoot = { { 0.08, 0.42, 0.22, 0.34 }, { 2.62, 2.92 } }, LeftFoot = { { 0.46, 0.85, 0.2, -0.36 }, { 2.25, 2.58 } },
	}, { Down = 2.4 }), -- where its weight comes down, in stretches
	-- Gathers itself, pushes off the ground and rears up, both fists together over its head, and falls forward with them. The
	-- blow throws its hips up once more; then the fists walk back to where they stand, one after the other.
	RavagerFists_Slam = Keys.blow({ 0.95, 0.18, 0.95 }, STANCE, {
		PelvisY = { 0.22, -0.3, 0.7, -0.02, 0.92, -0.01, 1.5, -0.2, 2, -0.36, 2.1, -0.27, 2.24, -0.36, 2.45, -0.33 },
		PelvisZ = { 0.22, 0.2, 0.7, 0.16, 1, 0.12, 2, -0.05, 2.35, -0.05 },
		PelvisPitch = { 0.22, -0.32, 0.75, 0.14, 0.92, 0.14, 1.5, -0.25, 2, -0.5, 2.1, -0.56, 2.24, -0.48, 2.45, -0.44 },
		TorsoPitch = { 0.22, -0.55, 0.75, 0.3, 0.92, 0.32, 1.5, -0.35, 2, -0.72, 2.24, -0.7, 2.45, -0.62 },
		HeadPitch = { 0.22, -0.1, 0.75, 0.2, 1.6, -0.1, 2, 0.1, 2.12, -0.12, 2.3, 0.05 },
		RightHandX = { 0.4, -0.3, 0.75, -0.52, 1, -0.55, 2, -0.6, 2.4, -0.58 }, LeftHandX = { 0.4, -0.3, 0.75, -0.52, 1, -0.55, 2, -0.6, 2.6, -0.55 },
		RightHandY = { 0.4, -0.2, 0.75, 0.74, 0.95, 0.74, 1.4, 0.42, 2, 0.03, 2.4, -0.03, 2.6, -0.2 },
		LeftHandY = { 0.4, -0.2, 0.75, 0.74, 0.95, 0.74, 1.4, 0.42, 2, 0.03, 2.4, -0.03, 2.58, -0.16, 2.72, -0.22 },
		RightHandZ = { 0.4, -0.6, 0.75, -0.12, 0.95, -0.06, 1.4, -0.42, 2, -0.52, 2.35, -0.5 }, LeftHandZ = { 0.4, -0.6, 0.75, -0.12, 0.95, -0.06, 1.4, -0.42, 2, -0.52, 2.35, -0.5 },
		RightElbow = { 0.75, 1, 2, 0.9 }, LeftElbow = { 0.75, 1, 2, 0.9 },
		RightTwist = { 0.4, 0, 2.3, 0 }, LeftTwist = { 0.4, 0, 2.3, 0 }, RightWristX = { 0.4, 0, 2.3, 0 }, LeftWristX = { 0.4, 0, 2.3, 0 }, RightWristY = { 0.4, 0, 2.3, 0 }, LeftWristY = { 0.4, 0, 2.3, 0 },
		Both = { 0.2, 1, 0.35, 0, 2.62, 0, 2.86, 1 },
	}, {
		RightFoot = { { 0.05, 0.35, 0.24, 0.2 }, { 2.62, 2.92 } }, LeftFoot = { { 0.38, 0.7, 0.24, -0.26 }, { 2.3, 2.58 } },
	}),
	-- Rears up once more with its head thrown back; then the legs go, the fists catch it for a moment, and it falls on its chest.
	Ravager_Death = Keys.once(1.15, STANCE, {
		PelvisY = { 0.3, 0.02, 0.62, -0.34, 0.74, -0.3, 1, -0.62 }, PelvisZ = { 0.3, 0.2, 1, -0.1 }, PelvisRoll = { 0.4, 0.04, 1, 0.2 },
		PelvisPitch = { 0.28, 0.1, 0.62, -0.3, 1, -0.42 }, TorsoPitch = { 0.28, 0.3, 0.62, -0.5, 0.74, -0.46, 1, -0.98 },
		TorsoRoll = { 0.4, 0.05, 1, 0.22 }, TorsoYaw = { 0.3, -0.16, 1, 0.3 },
		HeadPitch = { 0.3, 0.7, 0.6, 0.1, 1, -0.5 }, HeadRoll = { 0.6, 0, 1, 0.35 },
		RightHandX = { 0.3, 0.55, 0.6, 0.3 }, RightHandY = { 0.3, -0.25, 0.6, -0.55 }, RightHandZ = { 0.3, -0.45, 0.6, -0.7 },
		LeftHandX = { 0.3, 0.5, 0.6, 0.3 }, LeftHandY = { 0.3, -0.35, 0.6, -0.55 }, LeftHandZ = { 0.3, -0.5, 0.6, -0.7 },
		Both = { 0.08, 1, 0.3, 0, 0.55, 1, 0.8, 1, 1, 0.75 },
	}, { Down = 1.08 }), -- seconds
}
