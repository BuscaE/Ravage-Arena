--!strict
-- The camera of somebody who goes over an edge: it stays up there and looks after them, until they are watched by nobody any more or
-- have a new body. Of a step down, or a fall into a shallow place, it takes no notice (Mover.plunges).

local Shoulder = require(game:GetService("ReplicatedStorage"):WaitForChild("VoxelNet").Shoulder)

local ABOVE = 5 -- studs over the body at least as it begins: else the floor would soon hide it
local FOCUS = 11 -- studs from the camera to what it looks at, once it is free again
local TURN, RISE = 9, 5 -- 1/s at which it turns after the body, and gets that high

type Fields = {
	eye: Vector3?, look: Vector3, level: number, -- where it is, which way it looks, and the height it goes to; no eye: it is free
	of: Model?, -- the capsule that fell
}

local FallEye = {}
FallEye.__index = FallEye
export type FallEye = typeof(setmetatable({} :: Fields, FallEye))

function FallEye.new(): FallEye
	return setmetatable({ eye = nil, look = -Vector3.zAxis, level = 0, of = nil } :: Fields, FallEye)
end

-- Once per frame, after the camera script and the bodies. body: the middle of the own one. plunges: it falls, and deep. lost: it has died and
-- its player watches nobody else yet.
function FallEye.frame(self: FallEye, camera: Camera, capsule: Model?, body: Vector3?, plunges: boolean, lost: boolean, dt: number)
	local eye = self.eye
	if not eye then
		if not plunges or not body or not capsule then
			return
		end
		eye = camera.CFrame.Position
		self.look, self.level, self.of = camera.CFrame.LookVector, math.max((eye :: Vector3).Y, body.Y + ABOVE), capsule
		camera.CameraType = Enum.CameraType.Scriptable
	elseif capsule ~= self.of or not (plunges or lost) then
		self.eye, self.of = nil, nil
		camera.CameraType = Enum.CameraType.Custom
		local root = if capsule then capsule.PrimaryPart else nil
		if root then
			camera.CFrame = Shoulder.behind(root.CFrame)
		end
		-- the camera script says only in the next frame what it looks at; until then that would be a place far away (Shoulder.lens)
		camera.Focus = CFrame.new(camera.CFrame.Position + camera.CFrame.LookVector * FOCUS)
		return
	end
	local at = eye :: Vector3
	at += Vector3.yAxis * ((self.level - at.Y) * (1 - math.exp(-RISE * dt)))
	self.eye = at
	if body and (body - at).Magnitude > 0.5 then
		local to = self.look:Lerp((body - at).Unit, 1 - math.exp(-TURN * dt))
		self.look = if to.Magnitude > 1e-3 then to.Unit else self.look
	end
	-- straight down there is no telling which way is up
	camera.CFrame = CFrame.lookAt(at, at + self.look, if math.abs(self.look.Y) > 0.999 then camera.CFrame.UpVector else Vector3.yAxis)
end

return FallEye
