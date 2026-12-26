--!strict
-- A drum of fuel. Any blow makes it leak and hiss, and a moment later it blows up: whoever stands beside it loses the leg that is turned to
-- it, whoever is farther away is thrown. It sets off the next one.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Trap = require(script.Parent.Parent.Trap)

local BODY = Vector3.new(2.6, 3.6, 2.6) -- studs, of the drum in the middle of its blast
local NEAR, THROW = 0.8, 34 -- studs from it at which a blow still counts as one on it; studs/s that the blast gives a man beside it
local LEAST = 0.25 -- power of a blow that makes a hole in it

local Drum: Trap.Kind = {
	name = "Drum", when = "Struck", idle = 0, deadly = 0.8, once = true, set = { most = 420, quake = 5 }, -- voxels of a man at most, if he sat on it
	times = { Warning = 1.6, Activation = 0.05, Active = 0.15, Deactivation = HazardMotion.EVER, Cooldown = 0 },
	struck = function(trap: Trap.Trap, blow: Trap.Blow, _: Trap.Io): boolean
		local quake = blow.kind == "Quake"
		if trap.began or trap.gone or not (quake or blow.kind == "Wall") or blow.power < LEAST then
			return false
		end
		return Trap.off(trap.at, BODY, blow.point) < (if quake then trap.set.quake * blow.power else NEAR)
	end,
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state ~= "Active" then
			return
		end
		local middle, reach = trap.at * Vector3.new(0, BODY.Y / 2, 0), trap.size.X / 2
		for _, body in io.bodies do
			local to = (body.character.now.frame.Position - trap.at.Position) * Vector3.new(1, 0, 1)
			local close = 1 - math.max(0, to.Magnitude - BODY.X / 2) / reach -- 1 right beside it, 0 where it ends
			if close <= 0 then
				continue
			end
			local way = if to.Magnitude > 0.1 then to.Unit else trap.at.LookVector
			local speed = THROW * (0.35 + 0.65 * close)
			local blast = { id = "Drum", kind = "Cut", damage = 130, minSpeed = 0, mass = 0, impulse = 1, stagger = 0.4 + 0.8 * close, shove = speed } :: Weapons.DamageProfile
			trap:harm(io, body, { profile = blast, most = math.max(1, trap.set.most * close * close), velocity = way * speed + Vector3.new(0, 10, 0), inside = function(p: Vector3): number?
				local d = (p - middle).Magnitude
				return if d < reach + 1 then d else nil
			end })
		end
		for _, other in io.others do
			if other.kind == trap.kind and other ~= trap and (other.at.Position - trap.at.Position).Magnitude < reach + 1 then
				other:arm(io.now, trap.by)
			end
		end
	end,
	solid = function(trap: Trap.Trap)
		return if not trap.gone and (trap.state == "Idle" or trap.state == "Warning") then { { at = CFrame.identity, size = BODY } } else {}
	end,
}

return Drum
