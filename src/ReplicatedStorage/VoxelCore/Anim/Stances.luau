--!strict
-- How monsters stand between two movements: where their hand-written clips begin and end, see Keys. Hands in arm lengths, the
-- rest in leg lengths.

return {
	-- Bent over at the hips and in the back, on both fists, its legs apart under it.
	Ravager = {
		PelvisY = -0.09, PelvisZ = 0.12, PelvisPitch = -0.2, TorsoPitch = -0.42, HeadPitch = 0.02,
		RightHandX = -0.057, RightHandY = -0.569, RightHandZ = -0.719, RightElbow = 0.7, RightTwist = -0.737, RightWristX = 0.411, RightWristY = -0.463,
		LeftHandX = -0.057, LeftHandY = -0.569, LeftHandZ = -0.719, LeftElbow = 0.7, LeftTwist = -0.737, LeftWristX = 0.411, LeftWristY = -0.463,
		Both = 1, -- of a hand that does not strike: how far it stays on the ground, whatever the trunk does over it
		RightFootX = 0.2, RightFootZ = 0.14, RightFootYaw = 0.35, LeftFootX = 0.2, LeftFootZ = -0.12, LeftFootYaw = 0.35,
	} :: { [string]: number },
}
