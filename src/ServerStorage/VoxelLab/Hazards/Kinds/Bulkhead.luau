--!strict
-- A door of steel that drops and shuts a passage for a while. Nobody stands under it twice.

local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local Bulkhead: Trap.Kind = {
	name = "Bulkhead", when = "Round", idle = 9, deadly = 0.9, passage = true, set = {},
	times = { Warning = 1.3, Activation = 0.4, Active = 6, Deactivation = 1.8, Cooldown = 0.5 },
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			local size = trap.size
			Blows.send(trap, io, Blows.STONE, { { size = size, offset = CFrame.new(0, size.Y * 1.5, 0) } }, { by = Vector3.new(0, -size.Y, 0) })
		end
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" then { { at = CFrame.identity, size = trap.size } } else {}
	end,
}

return Bulkhead
