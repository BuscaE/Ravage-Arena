--!strict
-- A press under a high ceiling: a giant stands under it with his arms up. It comes down on all that is on the plate, and nothing is left of a
-- man. What is hard costs it force: somewhere in a giant it comes to rest, stands on him for a moment and rises again. Whoever stands
-- beside him under it has been lucky.

local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local HEAD = 1.8 -- studs, thickness of the plate that comes down
local DOWN = 4 -- studs above the ground that it and what it hangs on are in the way
-- What it breaks until it stands still, from above: durability times cubic studs times how dense that is. A whole Ravager has 20800. Of a
-- Colossus it takes the head and the shoulders, and rests above his heart; the second one reaches that.
local FORCE = 27000
local SETTLED = 1 / 30 -- seconds after which the last step of its way has been swept

local WEIGHT = table.clone(Blows.WEIGHT)
WEIGHT.jars = 1 -- a giant staggers as well

local HighPress: Trap.Kind = {
	name = "HighPress", when = "Round", idle = 5, deadly = 1, giants = true, set = { force = FORCE },
	times = { Warning = 1.4, Activation = 0.33, Active = 0.9, Deactivation = 2.2, Cooldown = 0.5 },
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			local size = trap.size
			local plate = { size = Vector3.new(size.X, HEAD, size.Z), offset = CFrame.new(0, size.Y + HEAD / 2, 0) }
			Blows.send(trap, io, WEIGHT, { plate }, { by = Vector3.new(0, -size.Y, 0) })
		end
	end,
	step = function(trap: Trap.Trap, io: Trap.Io)
		Blows.rest(trap, io, trap.size.Y, trap.set.force, SETTLED)
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" and not trap.held then { { at = CFrame.identity, size = Vector3.new(trap.size.X, DOWN, trap.size.Z) } } else {}
	end,
}

return HighPress
