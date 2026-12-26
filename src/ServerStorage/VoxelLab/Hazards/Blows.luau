--!strict
-- What several kinds of danger have in common: how iron and stone wound, and solid things that go their way through bodies.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Trap = require(script.Parent.Trap)

type Profile = Weapons.DamageProfile

local Blows = {}

-- As a blade: flesh goes at once, a plate cracks and holds.
Blows.IRON = { id = "Iron", kind = "Cut", damage = 130, minSpeed = 0, mass = 3, impulse = 0.3, stagger = 0.5, shove = 5 } :: Profile
-- As a hammer, only that nobody could lift it: it crushes a man where it meets him, and into a giant it breaks a hole.
Blows.STONE = {
	id = "Stone", kind = "Blunt", damage = 100, minSpeed = 8, mass = 40, impulse = 0.5, stagger = 1, shove = 6,
	impact = { window = 0.05, core = 1.7, reach = 2.8, cost = 420, most = 8, limit = 10 },
} :: Profile

-- Sends a solid thing the way its parts are drawn (HazardMotion), from now until its Activation ends. boxes: as it stands at rest, seen
-- from its place; turn: which way it goes, if it can go several. Once in a round.
function Blows.send(trap: Trap.Trap, io: Trap.Io, profile: Profile, boxes: { Weapons.Box }, move: HazardMotion.Move, turn: CFrame?)
	if trap.stop then
		return
	end
	local name, times = trap.kind.name, trap.times
	local ends = times.Warning + times.Activation
	local starts, frame = io.now - (trap.began :: number), if turn then trap.at * turn else trap.at
	trap.stop = io.strike({
		what = name, profile = profile, by = trap.by, boxes = boxes, time = math.max(0.02, ends - starts),
		at = function(t: number): CFrame
			return frame * HazardMotion.moved(move, HazardMotion.share(name, times, math.min(starts + t, ends)))
		end,
	})
end

return Blows
