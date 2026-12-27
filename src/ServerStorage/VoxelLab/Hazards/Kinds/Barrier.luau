--!strict
-- A field between two posts that stands for a while and parts the arena, as the grille does in the Colosseum. It burns whoever touches
-- it and throws them back to the side they came from.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local Harm = require(script.Parent.Parent.Parent.Harm)
local Trap = require(script.Parent.Parent.Trap)

local EVERY, THROW = 0.4, 17 -- seconds between two burns, studs/s that each of them gives a man
local BURN = { id = "Barrier", kind = "Cut", damage = 60, minSpeed = 0, mass = 0, impulse = 0.1, stagger = 0.3, shove = THROW } :: Weapons.DamageProfile

local Barrier: Trap.Kind = {
	name = "Barrier", when = "Round", idle = 9, deadly = 0.4, passage = true, set = { most = 40 },
	times = { Warning = 1.3, Activation = 0.15, Active = 6, Deactivation = 0.4, Cooldown = 0.4 },
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Activation" and trap.state ~= "Active" then
			return
		end
		local at, size = trap.at * CFrame.new(0, trap.size.Y / 2, 0), trap.size
		local inside = Harm.box(at, size)
		for _, body in trap:within(io, io.now - trap.since, EVERY) do
			local side = trap.at:PointToObjectSpace(body.character.now.frame.Position).Z
			local out = trap.at:VectorToWorldSpace(Vector3.new(0, 0, if side < 0 then -1 else 1))
			trap:harm(io, body, { profile = BURN, bounds = { at = at, size = size }, most = trap.set.most, skin = true, velocity = out * THROW, inside = inside })
		end
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" then { { at = CFrame.identity, size = trap.size } } else {}
	end,
}

return Barrier
