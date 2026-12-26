--!strict
-- How monsters stand between two movements: where their hand-written clips begin and end, see Keys. Hands in arm lengths, the
-- rest in leg lengths.

return {
	-- Bent over at the hips and in the back, on both fists, its legs apart under it.
	Ravager = {
		PelvisY = -0.16, PelvisZ = 0.12, PelvisPitch = -0.2, TorsoPitch = -0.42, HeadPitch = 0.02,
		RightHandX = 0.1, RightHandY = -0.72, RightHandZ = -0.52, RightElbow = 0.7,
		LeftHandX = 0.1, LeftHandY = -0.72, LeftHandZ = -0.52, LeftElbow = 0.7,
		RightFootX = 0.2, RightFootZ = 0.14, RightFootYaw = 0.35, LeftFootX = 0.2, LeftFootZ = -0.12, LeftFootYaw = 0.35,
	} :: { [string]: number },
}
