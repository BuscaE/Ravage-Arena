--!strict
-- A block out of the broken upper tier comes down on a place that everybody can see has been hit before. Its shards lie about for
-- a moment and are gone.

local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local BLOCK, HIGH = Vector3.new(4.8, 4.4, 4.8), 45 -- studs; it is smaller than its place, whoever stands at the rim is lucky

local FallingStone: Trap.Kind = {
	name = "FallingStone", when = "Round", idle = 6, deadly = 1, set = {},
	times = { Warning = 1.5, Activation = 0.9, Active = 0.1, Deactivation = 3.5, Cooldown = 0.5 },
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			Blows.send(trap, io, Blows.STONE, { { size = BLOCK, offset = CFrame.new(0, HIGH + BLOCK.Y / 2, 0) } }, { by = Vector3.new(0, -HIGH, 0) })
		end
	end,
}

return FallingStone
