--!strict
-- Two leaves in the ground that drop, and stakes at the bottom. What stands on them falls (Legs, or the player's capsule): this trap
-- only takes the ground away. Whoever lands is impaled, and whoever is still alive down there does not come up again on their legs.

local Falling = require(game:GetService("ReplicatedStorage").VoxelCore.Falling)
local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local STAYS = 0.5 -- seconds down there after which the stakes have all of the legs
local DOWN = 0.7 -- studs above the bottom from which on somebody has landed
local LEAF = 1 -- studs, thickness of the shut ground

local SpikePit: Trap.Kind = {
	name = "SpikePit", when = "Round", idle = 7, deadly = 1, set = {},
	times = { Warning = 1.4, Activation = 0.25, Active = 2.2, Deactivation = 0.9, Cooldown = 0.5 },
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state == "Warning" or trap.state == "Cooldown" then
			return
		end
		local size, stake = trap.size, HazardMotion.STAKE
		local bottom = trap.at * CFrame.new(0, -size.Y, 0)
		local bounds = { at = bottom * CFrame.new(0, stake.height / 2, 0), size = Vector3.new(size.X, stake.height, size.Z) }
		for _, body in trap:within(io, math.huge, STAYS) do
			if bottom:PointToObjectSpace(Falling.feet(body.character.now)).Y > DOWN then
				continue -- still falling, or beside it; the tips alone would be a scratch
			end
			local again = trap.met[body] ~= nil
			trap:harm(io, body, { profile = Blows.IRON, bounds = bounds, inside = function(p: Vector3): number?
				local q = bottom:PointToObjectSpace(p)
				return if (again and q.Y >= 0 and q.Y < stake.height) or HazardMotion.spiked(size, 1, q, stake) then q.Y else nil
			end })
		end
	end,
	solid = function(trap: Trap.Trap)
		local open = trap.state == "Activation" or trap.state == "Active" or trap.state == "Deactivation"
		return if open then {} else { { at = CFrame.new(0, -LEAF, 0), size = Vector3.new(trap.size.X, LEAF, trap.size.Z) } }
	end,
}

return SpikePit
