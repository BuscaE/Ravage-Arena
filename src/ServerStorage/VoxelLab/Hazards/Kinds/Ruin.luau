--!strict
-- A wall that only just stands. A heavy blow or a shaking ground brings stones down in front of it; it has a few of them, and stays as it is.

local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local HIGH = 30 -- studs from which they fall
local DEEP, WIDE = 9.5, 2 -- studs behind the place where they land, and beside it, that belong to the wall
-- As the set piece shows them, seen from where they lie: side by side, never the whole width.
local STONES = {
	{ lies = Vector3.new(-2.6, 1.4, 0), wide = 3.4 }, { lies = Vector3.new(1.8, 1.6, -3), wide = 4 },
	{ lies = Vector3.new(0.4, 1.1, 2.4), wide = 2.8 }, { lies = Vector3.new(3, 1, 1), wide = 2.4 },
}

local Ruin: Trap.Kind = {
	name = "Ruin", when = "Struck", idle = 1, deadly = 1, set = { heavy = 0.75, quake = 9, falls = 3 }, -- falls: how often it has stones
	times = { Warning = 1.2, Activation = 0.8, Active = 0.1, Deactivation = 3.5, Cooldown = 0.5 },
	struck = function(trap: Trap.Trap, blow: Trap.Blow, io: Trap.Io): boolean
		if trap.began or trap.round >= trap.set.falls or io.now < trap.next then
			return false
		end
		if blow.kind == "Quake" then
			return (blow.point - trap.at.Position).Magnitude < trap.set.quake * blow.power + trap.size.Z / 2
		end
		local p, size = trap.at:PointToObjectSpace(blow.point), trap.size
		return blow.kind == "Wall" and blow.power >= trap.set.heavy
			and math.abs(p.X) < size.X / 2 + WIDE and p.Z > size.Z / 2 - 1.5 and p.Z < size.Z / 2 + DEEP
	end,
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Activation" then
			local boxes = {}
			for i, stone in STONES do
				boxes[i] = { size = Vector3.new(stone.wide, 2 * stone.lies.Y, stone.wide), offset = CFrame.new(stone.lies + Vector3.new(0, HIGH, 0)) }
			end
			Blows.send(trap, io, Blows.STONE, boxes, { by = Vector3.new(0, -HIGH, 0) })
		end
	end,
}

return Ruin
