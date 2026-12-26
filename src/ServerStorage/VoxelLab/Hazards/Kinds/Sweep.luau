--!strict
-- A beam at the height of a man's chest wanders across the place. There is no running from it: a roll goes under it, at the moment it comes.
-- It cuts deep into whoever stands, but not through: once is a wound, twice is the end.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local HIGH, THICK = 3.2, 0.36 -- studs
local BEAM = {
	id = "Sweep", kind = "Cut", damage = 130, minSpeed = 0, mass = 0, impulse = 0.1, stagger = 0.5, shove = 7, maxCells = 70,
} :: Weapons.DamageProfile

local Sweep: Trap.Kind = {
	name = "Sweep", when = "Round", idle = 7, deadly = 0.7, rolled = true, set = {},
	times = { Warning = 1.6, Activation = 1.8, Active = 0.05, Deactivation = 2.4, Cooldown = 0.4 },
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			local size = trap.size
			Blows.send(trap, io, BEAM, { { size = Vector3.new(size.X, THICK, THICK), offset = CFrame.new(0, HIGH, size.Z / 2) } }, { by = Vector3.new(0, 0, -size.Z) })
		end
	end,
}

return Sweep
