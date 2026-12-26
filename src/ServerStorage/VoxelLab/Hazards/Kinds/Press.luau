--!strict
-- A hydraulic press. Its head hangs above a man's reach, sinks a little while it warns, and comes down on all that is on the plate;
-- it stays down for a moment, as a wall, and rises slowly.

local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local HEAD = 1.8 -- studs, thickness of the plate that comes down
local GIANT = 5 -- Kit.weight of what does not fit under it at all
local DOWN = 4 -- studs above the ground that it and what it hangs on are in the way

local Press: Trap.Kind = {
	name = "Press", when = "Round", idle = 5, deadly = 1, set = {},
	times = { Warning = 1.4, Activation = 0.45, Active = 0.9, Deactivation = 2.2, Cooldown = 0.5 },
	waits = function(trap: Trap.Trap, io: Trap.Io): boolean
		return Blows.laden(trap, io, GIANT)
	end,
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			local size = trap.size
			local plate = { size = Vector3.new(size.X, HEAD, size.Z), offset = CFrame.new(0, size.Y + HEAD / 2, 0) }
			Blows.send(trap, io, Blows.WEIGHT, { plate }, { by = Vector3.new(0, -size.Y, 0) })
		end
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" then { { at = CFrame.identity, size = Vector3.new(trap.size.X, DOWN, trap.size.Z) } } else {}
	end,
}

return Press
