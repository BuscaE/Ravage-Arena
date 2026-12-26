--!strict
-- A ram that shoots out of the wall. It breaks bones, but above all it throws: away from the wall, to whatever is there.

local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local LONG = 2 -- times its way: how long the ram counts, so that its middle is never in front of anybody it meets

local Crusher: Trap.Kind = {
	name = "Crusher", when = "Round", idle = 6, deadly = 0.7, set = {},
	times = { Warning = 1.2, Activation = 0.35, Active = 0.8, Deactivation = 1.6, Cooldown = 0.5 },
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			local size = trap.size
			local ram = { size = Vector3.new(size.X, size.Y, size.Z * LONG), offset = CFrame.new(0, size.Y / 2, size.Z * (1 + LONG) / 2) }
			Blows.send(trap, io, Blows.RAM, { ram }, { by = Vector3.new(0, 0, -size.Z) })
		end
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" then { { at = CFrame.identity, size = trap.size } } else {}
	end,
}

return Crusher
