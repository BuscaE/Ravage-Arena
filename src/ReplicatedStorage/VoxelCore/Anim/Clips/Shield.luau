--!strict
-- The Sentinel behind his shield. Where the shield is comes from the guard's lines (Weapons.all.Shield.guard); this is the body
-- behind it: the left shoulder to the front, the spear drawn back beside the right hip, its point ahead past the rim.
return {
	Shield_Guard = {
		marks = { 2.4 }, loop = true,
		tracks = {
			PelvisY = { -0.13 }, PelvisZ = { 0.03 }, PelvisYaw = { -0.9 }, PelvisPitch = { -0.09 }, TorsoYaw = { -0.75 }, TorsoPitch = { -0.12 }, HeadPitch = { -0.09 },
			RightHandX = { 0.35 }, RightHandY = { -0.6 }, RightHandZ = { 0.05 }, RightElbow = { 0.35 },
			LeftHandX = { 0.2 }, LeftHandY = { -0.6 }, LeftHandZ = { -0.4 },
			RightFootX = { 0.2 }, RightFootZ = { 0.35 }, RightFootYaw = { 0.6 }, LeftFootX = { 0.05 }, LeftFootZ = { -0.3 }, LeftFootYaw = { 0.1 },
		},
	},
}
