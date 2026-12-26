--!strict
-- Gas burns out of a vent in the ground. Fire eats from outside in and from the feet up: whoever leaves at once is only blackened, whoever
-- stays loses a leg. Plates hold it off twice as long.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local Harm = require(script.Parent.Parent.Parent.Harm)
local Trap = require(script.Parent.Parent.Trap)

local EVERY = 0.25 -- seconds between two touches; flesh stands four of them
local FIRE = { id = "FireVent", kind = "Cut", damage = 25, minSpeed = 0, mass = 0, impulse = 0.1, stagger = 0, shove = 0 } :: Weapons.DamageProfile

local FireVent: Trap.Kind = {
	name = "FireVent", when = "Round", idle = 5, deadly = 0.6, set = { most = 20 }, -- voxels at most for each touch, those nearest to the vent first: one leg burns before the other
	times = { Warning = 1.2, Activation = 0.2, Active = 1.9, Deactivation = 0.5, Cooldown = 0.4 },
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Active" then
			return
		end
		local at, size = trap.at * CFrame.new(0, trap.size.Y / 2, 0), trap.size
		local inside = Harm.box(at, size)
		for _, body in trap:within(io, io.now - trap.since, EVERY) do
			trap:harm(io, body, { profile = FIRE, bounds = { at = at, size = size }, most = trap.set.most, skin = true, velocity = Vector3.new(0, 6, 0), inside = function(p: Vector3): number?
				return if inside(p) then (p - trap.at.Position).Magnitude else nil
			end })
		end
	end,
}

return FireVent
