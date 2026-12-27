--!strict
-- A door of steel in two leaves that drops out of a portal as high as a giant and shuts a passage for a while. Nobody stands under it
-- twice; a giant holds it up: it dents him, rests on him for a moment and goes up again, and the passage stays open.

local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local FALLS, LEAVES = 18, 2 -- studs that the lower leaf comes down; the other one follows it, and both together are as high as the danger
local FORCE = 2000 -- it stops at the shoulders of a Colossus and in the back of a Ravager (Blows.rest)
local SETTLED, RESTS = 0.08, 0.9 -- seconds until its blow has landed, and for which it then stands on somebody

local Bulkhead: Trap.Kind = {
	name = "Bulkhead", when = "Round", idle = 9, deadly = 0.9, passage = true, set = { force = FORCE },
	-- At a man's head 1.52 s after the first sign, as when it hung at 8.
	times = { Warning = 1.3, Activation = 0.265, Active = 6.1, Deactivation = 1.8, Cooldown = 0.5 },
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			local size = trap.size
			local leaf = Vector3.new(size.X, size.Y / LEAVES, size.Z)
			Blows.send(trap, io, Blows.STONE, { { size = leaf, offset = CFrame.new(0, FALLS + leaf.Y / 2, 0) } }, { by = Vector3.new(0, -FALLS, 0) })
		end
	end,
	step = function(trap: Trap.Trap, io: Trap.Io)
		Blows.rest(trap, io, FALLS, trap.set.force, SETTLED)
		if trap.held and trap.state == "Active" and io.now - trap.since >= RESTS then
			trap.began = io.now - HazardMotion.start(trap.times, "Deactivation") -- the rest of the time it would have been shut
		end
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" and not trap.held then { { at = CFrame.identity, size = trap.size } } else {}
	end,
}

return Bulkhead
