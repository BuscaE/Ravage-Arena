--!strict
-- Plates in the ground that are live for a moment. Whoever has a foot on them loses its sole and their composure; whoever is in the air does
-- not. It is no killer: it is the moment in which the opponent strikes.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local Trap = require(script.Parent.Parent.Trap)

local SOLE = 0.6 -- studs above the plates that count as touching them
local JOLT = { id = "ElectricFloor", kind = "Cut", damage = 130, minSpeed = 0, mass = 0, impulse = 0.1, stagger = 0.7, shove = 0 } :: Weapons.DamageProfile

local ElectricFloor: Trap.Kind = {
	name = "ElectricFloor", when = "Round", idle = 4.5, deadly = 0.5, set = { most = 18 }, -- voxels at most, from the ground up: once is half a sole, twice may be the foot
	times = { Warning = 1.3, Activation = 0.05, Active = 1.3, Deactivation = 0.3, Cooldown = 0.4 },
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Active" then
			return
		end
		local at, size = trap.at, trap.size
		for _, body in trap:within(io, io.now - trap.since) do
			trap:harm(io, body, { profile = JOLT, bounds = { at = at * CFrame.new(0, SOLE / 2, 0), size = Vector3.new(size.X, SOLE, size.Z) }, most = trap.set.most, inside = function(p: Vector3): number?
				local q = at:PointToObjectSpace(p)
				return if q.Y > -SOLE and q.Y < SOLE and math.abs(q.X) <= size.X / 2 and math.abs(q.Z) <= size.Z / 2 then q.Y else nil
			end })
		end
	end,
}

return ElectricFloor
