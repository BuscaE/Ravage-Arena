--!strict
-- Walls that a body can go up: where it stands, is there one beside it that is high enough and flat? See Weapons.Climb.

local Locomotion = require(game:GetService("ReplicatedStorage").VoxelCore.Locomotion)
local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local Obstacles = require(script.Parent.Obstacles)

local Climbs = {}

local WAYS = 8
local WAIST = 2.5 -- studs above the ground at which a wall is looked for
local OVER = 1.5 -- studs that it has to go on above the body's feet
local WIDE = 1.2 -- studs to either side at which it still has to be there
local LOOSE = 0.6 -- studs the wall may be further away than the paws reach; nobody sees that much
local STEEP = 0.2 -- how far a wall's normal may point up or down
local FLAT = Vector3.new(1, 0, 1)

-- The yaw of a body at `feet` that looks at the nearest such wall; nil: there is none.
function Climbs.wall(feet: Vector3, climb: Weapons.Climb, exclude: { Instance }, group: string?): number?
	local reach = climb.gap + LOOSE
	local waist = feet + Vector3.yAxis * WAIST
	local best: Vector3?, nearest = nil, math.huge
	for i = 1, WAYS do
		local way = Locomotion.facing(2 * math.pi * i / WAYS) * reach * 1.1 -- a wall between two of the ways is still seen
		local hit = Obstacles.hit(waist, waist + way, exclude, group)
		local normal = hit and Obstacles.normal(waist, waist + way, exclude, group)
		if hit and normal and math.abs(normal.Y) < STEEP then
			local out = (normal * FLAT).Unit
			local away = (waist - hit):Dot(out)
			if away <= reach and away < nearest then
				best, nearest = out, away
			end
		end
	end
	if not best then
		return nil
	end
	local side = Vector3.yAxis:Cross(best) * WIDE
	for _, at in { side, -side, Vector3.yAxis * (climb.height + OVER - WAIST) } do
		local from = waist + at
		local normal = Obstacles.normal(from, from - best * (reach + LOOSE), exclude, group)
		if not normal or normal:Dot(best) < 0.95 then
			return nil
		end
	end
	return Locomotion.yawOf(-best, 0)
end

return Climbs
