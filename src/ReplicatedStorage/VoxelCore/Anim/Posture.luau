--!strict
--!native
--!optimize 2
-- A whole body pose as one flat list of numbers. Every number means something an arm or a leg can do continuously, so any
-- two postures blend by plain interpolation: nothing can flip to "the other way round" as a blend of two rotations can.
--
-- Body frame: X right, Y up, -Z forward, origin on the ground. Lengths are in leg lengths (hip height) for pelvis and
-- feet and in arm lengths (shoulder to grip) for hands, so one posture fits every biped. Angles are radians.
-- Pelvis, torso and head turn by yaw (+ to the left), pitch (+ back, up), roll (+ onto the left side), in that order.

export type Posture = { number }

local Posture = {}

-- Offset of the pelvis from where it is when standing straight, and its rotation.
Posture.Pelvis = 1 -- x, y, z, yaw, pitch, roll
Posture.Torso = 7 -- yaw, pitch, roll, relative to the pelvis
Posture.Head = 10 -- yaw, pitch, roll, relative to the BODY: the eyes stay on the target whatever the torso does
-- An arm, written as if it were the right one: x = outward. The hand is measured from the shoulder in the torso's frame.
-- swivel turns the elbow outward from hanging; twist turns the fist about the forearm (0 = edge on the elbow's side);
-- the last two bend the wrist about the fist's own X and Y.
Posture.RightArm = 13 -- x, y, z, swivel, twist, wristX, wristY
Posture.LeftArm = 20
-- A foot, as offset of the ankle from where it is when standing straight, x and yaw outward. pitch: + stands on the ball,
-- - on the heel; that point stays where it is while the foot rolls over it.
Posture.RightLeg = 27 -- x, y, z, pitch, yaw
Posture.LeftLeg = 32
Posture.Arc = 37 -- how much the weapon follows the arc of the move instead of the wrist's own numbers
Posture.Both = 38 -- how much the free hand holds the handle
-- The whole body, after everything above, turned over its middle: by the length of (OverX, 0, OverZ) radians about that
-- axis, having first turned by Spin to the left. It then lies on whatever is lowest. Only actions use these, no clip.
Posture.OverX, Posture.OverZ, Posture.Spin = 39, 40, 41
Posture.Slide = 42 -- how much further back than its place the free hand holds the handle, studs. Only guards use it
Posture.COUNT = 42
Posture.ARM, Posture.LEG = 7, 5

-- Track names in clip modules.
Posture.NAMES = {
	"PelvisX", "PelvisY", "PelvisZ", "PelvisYaw", "PelvisPitch", "PelvisRoll",
	"TorsoYaw", "TorsoPitch", "TorsoRoll", "HeadYaw", "HeadPitch", "HeadRoll",
	"RightHandX", "RightHandY", "RightHandZ", "RightElbow", "RightTwist", "RightWristX", "RightWristY",
	"LeftHandX", "LeftHandY", "LeftHandZ", "LeftElbow", "LeftTwist", "LeftWristX", "LeftWristY",
	"RightFootX", "RightFootY", "RightFootZ", "RightFootPitch", "RightFootYaw",
	"LeftFootX", "LeftFootY", "LeftFootZ", "LeftFootPitch", "LeftFootYaw",
	"Arc", "Both",
}

-- Channels that change sign when left and right are exchanged; limbs only swap places.
local SIDED = { 1, 4, 6, 7, 9, 10, 12, 40, 41 }

function Posture.new(): Posture
	return table.create(Posture.COUNT, 0)
end

-- out = a + (b - a) * k over channels first..last. out may be a or b.
function Posture.blend(a: Posture, b: Posture, k: number, out: Posture, first: number?, last: number?)
	for i = first or 1, last or 42 do
		local x = a[i]
		out[i] = x + (b[i] - x) * k
	end
end

function Posture.copy(from: Posture, out: Posture)
	table.move(from, 1, 42, 1, out)
end

-- Exchanges left and right in place.
function Posture.mirror(p: Posture)
	for _, i in SIDED do
		p[i] = -p[i]
	end
	for i = 0, 6 do
		p[13 + i], p[20 + i] = p[20 + i], p[13 + i]
	end
	for i = 0, 4 do
		p[27 + i], p[32 + i] = p[32 + i], p[27 + i]
	end
end

return Posture
