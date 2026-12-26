--!strict
-- Rising spikes: a field of iron points comes out of the ground as high as a man's hip, stays for a moment and goes back. They
-- take what stands on them, feet and legs first; whoever keeps a leg hops on. Plates turn them once.

local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Trap = require(script.Parent.Parent.Trap)

-- As a blade: flesh goes at once, a plate cracks and holds.
local IRON = {
	id = "Spikes", kind = "Cut", damage = 130, minSpeed = 0, mass = 3, impulse = 0.3, stagger = 0.5, shove = 5,
}
local UP = Vector3.new(0, 14, 0) -- studs/s of what they throw up

local Spikes: Trap.Kind = {
	name = "Spikes", when = "Round", idle = 4, deadly = 0.8, set = {},
	times = { Warning = 1.4, Activation = 0.15, Active = 1.6, Deactivation = 0.7, Cooldown = 0.6 },
	-- Every step, so that whoever is shoved or walks into them while they stand meets them too; each body once in a round.
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Active" then
			return
		end
		local at, size, out = trap.at, trap.size, Vector3.new(trap.size.X, HazardMotion.SPIKE.height, trap.size.Z)
		local share = trap:share(io.now)
		local area = { at = at, size = size }
		local function inside(p: Vector3): number?
			local q = at:PointToObjectSpace(p)
			return if HazardMotion.spiked(size, share, q) then q.Y else nil
		end
		for _, body in io.bodies do
			if trap.met[body] or io.now - trap.since < io.late(body) or Trap.gap(area, body.character.now.frame.Position) > body.character.structure.reach then
				continue
			end
			trap.met[body] = io.harm(body, {
				what = "Spikes", profile = IRON, inside = inside, bounds = { at = at * CFrame.new(0, out.Y / 2, 0), size = out }, velocity = UP, by = trap.by,
			}) > 0 or nil
		end
	end,
}

return Spikes
