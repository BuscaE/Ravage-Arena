--!strict
-- The camera when whoever it is with goes over an edge, the own body or one that is watched: it stays up there, leans out over the
-- edge so that the ground does not hide them, and looks after them until it is with somebody else or there is a new body. Of a step
-- down, or a fall into a shallow place, it takes no notice (Mover.hollow).

local Shoulder = require(game:GetService("ReplicatedStorage"):WaitForChild("VoxelNet").Shoulder)

local ABOVE = 5 -- studs over the body at least as it begins: else the floor would soon hide it
local FOCUS = 11 -- studs from the camera to what it looks at, once it is free again
local TURN, RISE = 9, 5 -- 1/s at which it turns after the body, and gets that high
local BESIDE = 3 -- studs beside the body, seen from above, as far as it goes after it: from straight above there is no up and down
local LEANS, SOFTLY, QUICK = 8, 0.3, 45 -- 1/s at which it does, the seconds in which that begins, and studs/s at most
local WALL = 1 -- studs it stays away from what is in its way there

type Fields = {
	eye: Vector3?, look: Vector3, level: number, since: number, gap: number, -- where it is, which way it looks, and the height it goes to; no eye: it is free
	of: any, -- who fell
}

local FallEye = {}
FallEye.__index = FallEye
export type FallEye = typeof(setmetatable({} :: Fields, FallEye))

function FallEye.new(): FallEye
	return setmetatable({ eye = nil, look = -Vector3.zAxis, level = 0, since = 0, gap = 0, of = nil } :: Fields, FallEye)
end

-- Once per frame, after the camera script and the bodies. shown: the picture of the frame before; room: see Shoulder.lens. of: who the camera is with, the
-- same thing as long as it is the same body. stands: the middle of their capsule, the way they look. body: the middle of what is seen of them. plunges: they fall,
-- and deep. lost: the own body has died, and its player watches nobody yet.
function FallEye.frame(self: FallEye, camera: Camera, shown: CFrame, room: (from: Vector3, way: Vector3) -> number, of: any, stands: CFrame?, body: Vector3?, plunges: boolean, lost: boolean, dt: number)
	local eye = self.eye
	if not eye then
		if not plunges or not body or of == nil then
			return
		end
		eye = shown.Position
		self.look, self.level, self.since, self.of = shown.LookVector, math.max((eye :: Vector3).Y, body.Y + ABOVE), 0, of
		self.gap = 0
		camera.CameraType = Enum.CameraType.Scriptable
	elseif of ~= self.of or not (plunges or lost) then
		self.eye, self.of = nil, nil
		camera.CameraType = Enum.CameraType.Custom
		if stands then
			camera.CFrame = Shoulder.behind(stands)
		end
		-- the camera script says only in the next frame what it looks at; until then that would be a place far away (Shoulder.lens)
		camera.Focus = CFrame.new(camera.CFrame.Position + camera.CFrame.LookVector * FOCUS)
		return
	end
	local at = eye :: Vector3
	at += Vector3.yAxis * ((self.level - at.Y) * (1 - math.exp(-RISE * dt)))
	self.since += dt
	local out = if body then (body - at) * Vector3.new(1, 0, 1) else Vector3.zero
	local gap = out.Magnitude
	if gap > BESIDE and gap > self.gap - 1e-3 then -- else it comes nearer by itself, and is in sight
		local way = out.Unit * math.min((gap - BESIDE) * (1 - math.exp(-LEANS * math.min(self.since / SOFTLY, 1) * dt)), QUICK * dt)
		local far = way.Magnitude + WALL
		local goes = math.clamp(far * room(at, way.Unit * far) - WALL, 0, way.Magnitude)
		at += way.Unit * goes
		gap -= goes
	end
	self.gap = gap
	self.eye = at
	if body and (body - at).Magnitude > 0.5 then
		local to = self.look:Lerp((body - at).Unit, 1 - math.exp(-TURN * dt))
		self.look = if to.Magnitude > 1e-3 then to.Unit else self.look
	end
	-- straight down there is no telling which way is up
	camera.CFrame = CFrame.lookAt(at, at + self.look, if math.abs(self.look.Y) > 0.999 then camera.CFrame.UpVector else Vector3.yAxis)
end

return FallEye
