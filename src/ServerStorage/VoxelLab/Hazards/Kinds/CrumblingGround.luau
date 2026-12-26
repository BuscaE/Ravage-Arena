--!strict
-- Ground that does not hold. It cracks when somebody steps on it, and gives way a moment later, by less than a step: whoever is still on it
-- stumbles and bruises their legs. It stays broken as long as this arena is played.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Trap = require(script.Parent.Parent.Trap)

local HIGH = 1.4 -- studs up a leg that the breaking edges reach
local SLAB = 1 -- studs, thickness of the ground while it holds
local EDGES = { id = "CrumblingGround", kind = "Cut", damage = 130, minSpeed = 0, mass = 0, impulse = 0.2, stagger = 1.1, shove = 0 } :: Weapons.DamageProfile

local CrumblingGround: Trap.Kind = {
	name = "CrumblingGround", when = "Near", idle = 0, deadly = 0.35, once = true, stays = true, set = { most = 18 },
	times = { Warning = 1.1, Activation = 0.3, Active = 0.2, Deactivation = HazardMotion.EVER, Cooldown = 0 },
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Active" then
			return
		end
		local at, size = trap.at, trap.size
		local ground = at.Position.Y
		for _, body in trap:within(io, io.now - trap.since) do
			local foot = body.character.now.frame.Position.Y -- it may have fallen already, or not yet
			local seed = (body.id or 0) * 0.618 % 1 -- one leg more than the other
			trap:harm(io, body, { profile = EDGES, bounds = { at = at, size = Vector3.new(size.X, 2 * (HIGH + size.Y), size.Z) }, most = trap.set.most, inside = function(p: Vector3): number?
				local q = at:PointToObjectSpace(p)
				if math.abs(q.X) > size.X / 2 or math.abs(q.Z) > size.Z / 2 or p.Y > foot + HIGH or p.Y > ground + HIGH then
					return nil
				end
				return p.Y - foot + math.abs((q.X * 2.1 + q.Z * 1.3 + seed) % 1 - 0.5) * 2 -- here and there, not a clean cut
			end })
		end
	end,
	solid = function(trap: Trap.Trap)
		local holds = not trap.gone and (trap.state == "Idle" or trap.state == "Warning")
		return if holds then { { at = CFrame.new(0, -SLAB, 0), size = Vector3.new(trap.size.X, SLAB, trap.size.Z) } } else {}
	end,
}

return CrumblingGround
