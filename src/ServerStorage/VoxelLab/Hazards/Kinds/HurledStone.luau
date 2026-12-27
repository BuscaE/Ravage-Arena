--!strict
-- A block that an engine beyond the rim has thrown at a place: nobody knows it before (Hazards.cast). It comes over from the front of
-- its place on a quarter of a circle, so that one sees whose it is, and arrives from straight above: beside the sign nobody is met.

local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local BLOCK, FAR, MIDDLE = Vector3.new(4.8, 4.8, 4.8), 45, 2.4 -- studs; as in the piece

local HurledStone: Trap.Kind = {
	name = "HurledStone", when = "Round", idle = 6, deadly = 1, set = {},
	times = { Warning = 1.5, Activation = 0.9, Active = 0.1, Deactivation = 3.5, Cooldown = 0.1 },
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			Blows.send(trap, io, Blows.STONE, { { size = BLOCK, offset = CFrame.new(0, FAR + MIDDLE, -FAR) } }, {
				about = Vector3.new(0, MIDDLE, -FAR), axis = Vector3.xAxis, turn = 90,
			})
		end
	end,
}

return HurledStone
