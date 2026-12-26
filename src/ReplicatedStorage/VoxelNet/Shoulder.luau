--!strict
-- Where the camera stands behind the own body, and what that makes of the aim. It looks over the left shoulder and down: an
-- opponent carries the weapon on the left of the picture and one's own points to the right, so blade, hand, body and feet of
-- both stay in view. The view is only moved, never turned, so the body still faces where the camera looks.
--
-- With a wall at the player's back the lens does not come nearer along its own line, as the camera script would have it: it
-- goes up along the wall, looks down more steeply and takes in more. That is only the lens. Aim and facing go by where the
-- player looks.

export type Shoulder = {
	share: number, -- of the way to the side that there is room for now
	long: number, -- studs from the head to the lens, as the player set it
	open: number, -- seconds for which nothing has been in the way of the lens
	back: number, -- studs of room behind the head that the lens uses now
	rise: number, -- 0..1, how much it looks down and takes in more for want of room
}

local Shoulder = {}

Shoulder.TILT = 20 -- degrees a player looks down who means "level"
Shoulder.OFFSET = Vector3.new(-1.75, 2, 0) -- studs: right of the camera, up
Shoulder.LOW, Shoulder.HIGH = -55, 35 -- degrees a blow can be aimed

local FLAT = Vector3.new(1, 0, 1)
local ROOM = 0.9 -- studs of air the camera wants beside it
local CLEAR = 0.5 -- studs between the lens and any face
local AWAY, BACK = 14, 4 -- per second: how fast it gives way to a wall, and how fast it comes out again
local BEHIND = 11 -- studs; the camera script keeps the direction and finds its own distance
local START, NONE = 9, 1.5 -- studs of room behind the head below which the lens rises, and at which it is as high as it gets
-- With no room at all: studs above the head, how far down it looks, and how much it takes in. Looked at in Studio: steeper, and
-- whoever is 15 studs away is out of the picture; narrower, and the own body lies behind the bar with the weapons.
local TOP, STEEP = 7, math.rad(50)
local LOWEST, MORE = math.rad(35), math.rad(5) -- the own head lies no farther below the middle than that; so much more it may tilt for it
Shoulder.FIELD, Shoulder.WIDE = 70, 86 -- degrees from top to bottom
local TURN = 10 -- per second: there in a quarter of a second, and back
local LEVEL, UP = math.rad(10), math.rad(-15) -- looking down so far it rises fully; so far up not at all: up there is what is to be seen
local SETTLED, FALL = 0.4, 5 -- seconds of free sight after which a shorter distance is believed, and studs/s at which it is
Shoulder.NEAR = 4 -- studs from the head to the lens below which the own body is in the way

function Shoulder.new(): Shoulder
	return { share = 1, long = 0, open = 0, back = math.huge, rise = 0 }
end

-- The share of a way that the lens can go before it is too near to what a ray along it has met. Measured from the face and not
-- along the way: beside a wall, a lens that looks along it would see into it.
function Shoulder.share(way: Vector3, distance: number, normal: Vector3): number
	local into = math.max(0.05, -way.Unit:Dot(normal))
	return math.max(0, distance - CLEAR / into) / way.Magnitude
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
	local clear = far * room(capsule.Position + Vector3.yAxis * o.Y, way.Unit * far)
	local free = math.clamp((clear - ROOM) / way.Magnitude, 0, 1)
	self.share += (free - self.share) * (1 - math.exp(-(if free < self.share then AWAY else BACK) * dt))
	self.share = math.min(self.share, clear / way.Magnitude) -- gently, but not into the wall
	return capsule:VectorToObjectSpace(way * self.share) + Vector3.yAxis * o.Y
end

-- Where the lens is and how it looks, for a camera script that has put the camera there, looking past `focus` (Camera.Focus,
-- the point over the shoulder); second, its field of view in degrees. room: as above, but blind to what becomes see-through (Veil). open: the same with everything.
function Shoulder.lens(self: Shoulder, camera: CFrame, focus: Vector3, room: (from: Vector3, way: Vector3) -> number, open: (from: Vector3, way: Vector3) -> number, dt: number): (CFrame, number)
	local look = camera.LookVector
	-- The camera script comes nearer to the head by itself when something is behind it. What the player chose is the distance
	-- it has while nothing is.
	local long = (camera.Position - focus).Magnitude
	self.open = if open(focus, look * -(self.long + 1)) >= 1 then self.open + dt else 0
	if long > self.long then
		self.long = long
	elseif self.open > SETTLED then
		self.long = math.max(long, self.long - FALL * dt)
	end
	local flat = look * FLAT
	if self.long < 2 or flat.Magnitude < 1e-3 then
		return camera, Shoulder.FIELD
	end
	local ahead, down = flat.Unit, math.asin(math.clamp(-look.Y, -1, 1))
	local whole = self.long * flat.Magnitude
	local far = whole + ROOM
	local free = math.clamp(far * room(focus, ahead * -far) - ROOM, 0, whole)
	local before = math.min(self.back, whole)
	self.back = before + (free - before) * (1 - math.exp(-(if free < before then AWAY else BACK) * dt))
	if whole - self.back < 0.01 then
		self.back = whole
	end

	local start = math.min(START, whole)
	local rise = math.clamp((start - self.back) / (start - math.min(NONE, start / 2)), 0, 1) * math.clamp((down - UP) / (LEVEL - UP), 0, 1)
	local high = self.back * math.tan(down)
	local way = ahead * -self.back + Vector3.yAxis * (high + math.max(0, TOP - high) * rise)
	local lens = focus + way * math.clamp(room(focus, way), 0, 1)
	self.rise += (rise - self.rise) * (1 - math.exp(-TURN * dt))
	if rise == 0 and self.rise < 0.002 then
		self.rise = 0
		return camera.Rotation + lens, Shoulder.FIELD
	end
	local head = focus - Vector3.yAxis * Shoulder.OFFSET.Y - lens
	local goal = math.max(STEEP, math.min(math.atan2(-head.Y, math.max(head:Dot(ahead), 0)) - LOWEST, STEEP + MORE))
	local steep = down + math.max(0, goal - down) * self.rise
	return CFrame.lookAlong(lens, ahead * math.cos(steep) - Vector3.yAxis * math.sin(steep)), Shoulder.FIELD + (Shoulder.WIDE - Shoulder.FIELD) * self.rise
end

return Shoulder
