--!strict
-- Rising spikes: a field of iron points comes out of the ground as high as a man's hip, stays for a moment and goes back. They
-- take what stands on them, feet and legs first; whoever keeps a leg hops on. Plates turn them once.

local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local UP = Vector3.new(0, 14, 0) -- studs/s of what they throw up

local Spikes: Trap.Kind = {
	name = "Spikes", when = "Round", idle = 4, deadly = 0.8,
	-- Voxels at most: those of the spike they stand on first, then those of the next ones. A leg is the price, and rarely a life.
	set = { most = 90 },
	times = { Warning = 1.4, Activation = 0.15, Active = 1.6, Deactivation = 0.7, Cooldown = 0.6 },
	-- As long as they stand, so that whoever is shoved or walks into them meets them too; each body once in a round.
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.state ~= "Active" then
			return
		end
		local at, size, out = trap.at, trap.size, Vector3.new(trap.size.X, HazardMotion.SPIKE.height, trap.size.Z)
		local share = trap:share(io.now)
		for _, body in trap:within(io, io.now - trap.since) do
			local stands = at:PointToObjectSpace(body.character.now.frame.Position)
			local first = HazardMotion.nearest(size, stands)
			local function inside(p: Vector3): number?
				local q = at:PointToObjectSpace(p)
				return if HazardMotion.spiked(size, share, q) then (q - first).Magnitude else nil
			end
			trap:harm(io, body, { profile = Blows.IRON, inside = inside, most = trap.set.most, bounds = { at = at * CFrame.new(0, out.Y / 2, 0), size = out }, velocity = UP })
		end
	end,
}

return Spikes
