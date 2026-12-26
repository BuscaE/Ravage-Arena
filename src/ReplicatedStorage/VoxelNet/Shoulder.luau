--!strict
-- Where the camera stands behind the own body, and what that makes of the aim. It looks over the left shoulder and down: an
-- opponent carries the weapon on the left of the picture and one's own points to the right, so blade, hand, body and feet of
-- both stay in view. The view is only moved, never turned, so the body still faces where the camera looks.

export type Shoulder = { share: number } -- of the way to the side that there is room for now

local Shoulder = {}

Shoulder.TILT = 20 -- degrees a player looks down who means "level"
Shoulder.OFFSET = Vector3.new(-1.75, 2, 0) -- studs: right of the camera, up
Shoulder.LOW, Shoulder.HIGH = -55, 35 -- degrees a blow can be aimed

local FLAT = Vector3.new(1, 0, 1)
local ROOM = 0.9 -- studs of air the camera wants beside it
local AWAY, BACK = 14, 4 -- per second: how fast it gives way to a wall, and how fast it comes out again
local BEHIND = 11 -- studs; the camera script keeps the direction and finds its own distance

function Shoulder.new(): Shoulder
	return { share = 1 }
end

-- The pitch of a blow, in whole degrees, for a camera that looks this way.
function Shoulder.aim(look: Vector3): number
	return math.clamp(math.round(math.deg(math.asin(math.clamp(look.Y, -1, 1))) + Shoulder.TILT), Shoulder.LOW, Shoulder.HIGH)
end

-- The camera behind a body that stands there and is to strike level.
function Shoulder.behind(stands: CFrame): CFrame
	local ahead = (stands.LookVector * FLAT).Unit
	local look = (ahead - Vector3.yAxis * math.tan(math.rad(Shoulder.TILT))).Unit
	return CFrame.lookAlong(stands.Position + Vector3.yAxis * 5 - look * BEHIND, look)
end

-- Humanoid.CameraOffset for this frame. It belongs to the capsule, which does not always look where the camera does: the side is
-- the camera's. room: the share of a way (in the world) that is free.
function Shoulder.step(self: Shoulder, capsule: CFrame, look: Vector3, room: (from: Vector3, way: Vector3) -> number, dt: number): Vector3
	local o = Shoulder.OFFSET
	local flat = look * FLAT
	flat = if flat.Magnitude > 1e-3 then flat.Unit else capsule.LookVector
	local way = Vector3.new(-flat.Z, 0, flat.X) * o.X
	local far = way.Magnitude + ROOM
	local free = math.clamp((far * room(capsule.Position + Vector3.yAxis * o.Y, way.Unit * far) - ROOM) / way.Magnitude, 0, 1)
	self.share += (free - self.share) * (1 - math.exp(-(if free < self.share then AWAY else BACK) * dt))
	return capsule:VectorToObjectSpace(way * self.share) + Vector3.yAxis * o.Y
end

return Shoulder
