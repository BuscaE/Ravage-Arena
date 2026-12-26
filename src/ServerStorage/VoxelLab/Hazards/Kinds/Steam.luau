--!strict
-- A jet of steam out of a broken pipe. It scalds what lies open, plates keep it off for long; but it pushes everybody along,
-- and what is at the end of it is the real danger.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local Harm = require(script.Parent.Parent.Parent.Harm)
local Trap = require(script.Parent.Parent.Trap)

local EVERY = 0.2 -- seconds between two gusts
local PUSH = 11 -- studs/s that each of them gives a man
local SCALD = { id = "Steam", kind = "Cut", damage = 30, minSpeed = 0, mass = 0, impulse = 0, stagger = 0, shove = PUSH } :: Weapons.DamageProfile

local Steam: Trap.Kind = {
	name = "Steam", when = "Round", idle = 5, deadly = 0.3, set = { most = 14 }, -- voxels at most for each gust, the nearest to the pipe first
	times = { Warning = 1.2, Activation = 0.1, Active = 1.8, Deactivation = 0.4, Cooldown = 0.4 },
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Active" then
			return
		end
		local at, size = trap.at, trap.size
		local jet = at * CFrame.new(0, size.Y / 2, 0)
		local inside = Harm.box(jet, size)
		for _, body in trap:within(io, io.now - trap.since, EVERY) do
			trap:harm(io, body, { profile = SCALD, bounds = { at = jet, size = size }, most = trap.set.most, skin = true, velocity = at.LookVector * PUSH, inside = function(p: Vector3): number?
				return if inside(p) then -at:PointToObjectSpace(p).Z else nil
			end })
		end
	end,
}

return Steam
