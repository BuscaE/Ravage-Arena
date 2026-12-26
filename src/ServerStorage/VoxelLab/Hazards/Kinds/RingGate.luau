--!strict
-- A grille shoots up out of the ground and parts the ring for a while: who is with whom changes, and nobody runs in a circle for
-- ever. Its tips tear whoever stands on it and throw them to the side they stand on.

local Harm = require(script.Parent.Parent.Parent.Harm)
local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local THROW = 17 -- studs/s: enough to be clear of it before it is up
local TIPS = table.clone(Blows.IRON)
TIPS.id, TIPS.shove, TIPS.stagger = "RingGate", THROW, 0.35
local MOST = 70 -- voxels at most: it is a gate and no blade
local HEAVY = 3 -- Kit.weight that it cannot lift: it waits until they have gone

local RingGate: Trap.Kind = {
	name = "RingGate", when = "Round", idle = 9, deadly = 0.45, set = {},
	times = { Warning = 1.3, Activation = 0.4, Active = 7, Deactivation = 1.4, Cooldown = 0.5 },
	waits = function(trap: Trap.Trap, io: Trap.Io): boolean
		local area = trap:areas()[1]
		for _, body in io.bodies do
			local kit = body.character.kit
			if (kit.weight or 1) >= HEAVY and (Trap.gap(area, body.character.now.frame.Position)) < (kit.radius or 1) then
				return true
			end
		end
		return false
	end,
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Activation" then
			return
		end
		local size = trap.size
		local bounds = { at = trap.at * CFrame.new(0, size.Y / 2, 0), size = size }
		for _, body in trap:within(io, io.now - trap.since) do
			local side = trap.at:PointToObjectSpace(body.character.now.frame.Position).Z
			local out = trap.at:VectorToWorldSpace(Vector3.new(0, 0, if side < 0 then -1 else 1))
			local box = Harm.box(bounds.at, bounds.size)
			trap.met[body] = io.harm(body, {
				what = "RingGate", profile = TIPS, bounds = bounds, most = MOST, velocity = out * THROW, by = trap.by,
				inside = function(p: Vector3): number? -- from the ground up
					return if box(p) then p.Y else nil
				end,
			}) > 0 or nil
		end
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" then { { at = CFrame.identity, size = trap.size } } else {}
	end,
}

return RingGate
