--!strict
-- What gives way to a body that comes flying: the barricades of an arena. The server breaks them (ArenaPlace). On the screen of the
-- player who dashes one stands until word of that arrives, and would hold their capsule up while their body is through on the server; so
-- the client opens it by the same rule (Mover). Pure.

local Locomotion = require(game:GetService("ReplicatedStorage").VoxelCore.Locomotion)
local Pose = require(game:GetService("ReplicatedStorage").VoxelCore.Pose)

local Breach = {}

Breach.TAG = "GivesWay" -- CollectionService: the solid parts of what gives way
Breach.FAST = 16 -- studs/s from which on it does. Nobody walks that fast
Breach.TOUCH = 1.2 -- studs between a body and what it runs into

-- Where a dash or a throw takes a body that looks along `yaw` within the next dt seconds, and how fast. A roll breaks nothing.
function Breach.coming(action: Pose.Action?, actionT: number, yaw: number, dt: number): (Vector3, number)
	if not action or action.kind == "Roll" then
		return Vector3.zero, 0
	end
	local reached, speed = Locomotion.carried(action, actionT + dt)
	local way = Locomotion.direction(yaw, if action.kind == "Attack" then math.pi else action.yaw or 0)
	return way * (reached - Locomotion.carried(action, actionT)), speed
end

-- Studs from a point to a box.
function Breach.gap(at: CFrame, size: Vector3, point: Vector3): number
	local p, half = at:PointToObjectSpace(point), size / 2
	return Vector3.new(math.max(0, math.abs(p.X) - half.X), math.max(0, math.abs(p.Y) - half.Y), math.max(0, math.abs(p.Z) - half.Z)).Magnitude
end

-- Whether somebody so wide, whose feet are there, touches the box now or anywhere on the way they are about to go.
function Breach.meets(at: CFrame, size: Vector3, feet: Vector3, ahead: Vector3, radius: number): boolean
	local pieces = math.max(1, math.ceil(ahead.Magnitude / radius))
	for i = 0, pieces do
		if Breach.gap(at, size, feet + Vector3.yAxis + ahead * (i / pieces)) < radius + Breach.TOUCH then
			return true
		end
	end
	return false
end

return Breach
