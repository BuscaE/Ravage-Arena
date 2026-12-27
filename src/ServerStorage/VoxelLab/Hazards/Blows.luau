--!strict
-- What several kinds of danger have in common: how iron and stone wound, and solid things that go their way through bodies.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Weapons = require(Core.Weapons)
local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local World = require(script.Parent.Parent.World)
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

-- What weighs tons and does not stop: plates do not help, and nothing is left.
Blows.WEIGHT = { id = "Weight", kind = "Cut", damage = 255, minSpeed = 2, mass = 80, impulse = 0.2, stagger = 0.8, shove = 0 } :: Profile
-- A blow that breaks what it meets first and throws the rest.
Blows.RAM = {
	id = "Ram", kind = "Blunt", damage = 100, minSpeed = 6, mass = 30, impulse = 0.7, stagger = 0.9, shove = 42,
	impact = { window = 0.05, core = 0.35, reach = 0.8, cost = 160, most = 2, limit = 3 },
} :: Profile

-- Does somebody of that weight (Kit.weight) or more stand on it?
function Blows.laden(trap: Trap.Trap, io: Trap.Io, weight: number): boolean
	local area = trap:areas()[1]
	for _, body in io.bodies do
		local kit = body.character.kit
		if (kit.weight or 1) >= weight and (Trap.gap(area, body.character.now.frame.Position)) < (kit.radius or 1) then
			return true
		end
	end
	return false
end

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
			return frame * HazardMotion.moved(move, HazardMotion.share(name, times, math.min(starts + t, ends), trap.held))
		end,
	})
end

local GIANT = 2 -- weight from which on a body bears anything; a man does not count
local SLICE, EVERY = 0.25, 3 -- studs, height of a layer; one voxel of so many is looked at
local HELPED = 3 -- times as much at most that a part of a body bears because of the rest
local EARLY = 0.15 -- seconds before it falls at which it is known who holds it up, so that every screen knows it in time
local ASK = 0.1 -- seconds between two looks at that

-- The share of its way at which what stands under something that comes down `falls` studs over the ground of its place would hold it up;
-- nil: nothing does. force: what it breaks until it stands still, from above: durability times cubic studs times how dense that is.
local function holds(trap: Trap.Trap, io: Trap.Io, falls: number, force: number): number?
	local size = trap.size
	local layers, most = {} :: { [number]: number }, 0
	for _, body in io.bodies do
		local s, kit = body.character.structure, body.character.kit
		if (kit.weight or 1) < GIANT or Trap.gap(trap:areas()[1], body.character.now.frame.Position) > 2 * (kit.radius or 1) then
			continue
		end
		local grid = s.grid
		local volume = grid.voxelSize ^ 3
		local cells, dense = grid:occupied(), s.dense or {}
		local own, all, here = {} :: { [number]: number }, 0, 0
		for i = 1, #cells, EVERY do
			local idx = cells[i]
			local p = trap.at:PointToObjectSpace(World.cellPosition(s, idx))
			local bears = buffer.readu8(grid.durability, idx) * volume * EVERY * (dense[buffer.readu8(grid.bone, idx)] or 1)
			all += bears
			if math.abs(p.X) < size.X / 2 and math.abs(p.Z) < size.Z / 2 and p.Y > 0 then
				local layer = math.floor(p.Y / SLICE)
				own[layer] = (own[layer] or 0) + bears
				here += bears
			end
		end
		-- He is of one piece: what is under it is borne by the rest of him, or it would go deepest into whoever has nearly got away.
		local helped = math.min(HELPED, all / math.max(here, 1))
		for layer, bears in own do
			layers[layer] = (layers[layer] or 0) + bears * helped
			most = math.max(most, layer)
		end
	end
	for layer = most, 0, -1 do
		force -= layers[layer] or 0
		if force < 0 then
			return math.max(0, 1 - (layer + 1) * SLICE / falls)
		end
	end
	return nil
end

-- For every step of something that comes down and comes to rest on a giant who is under it (Trap.held). settled: seconds until what it
-- has met there is broken; then it goes no farther.
function Blows.rest(trap: Trap.Trap, io: Trap.Io, falls: number, force: number, settled: number)
	local times, t = trap.times, io.now - (trap.began :: number)
	if t < times.Warning - EARLY or t >= times.Warning + times.Activation then
		return
	end
	local rests = if trap.held then HazardMotion.comes(trap.kind.name, times, trap.held) else math.huge
	if t >= rests then
		if t >= rests + settled and trap.stop then
			trap.stop()
		end
	elseif io.now - (trap.asked[trap] or -math.huge) >= ASK then
		trap.asked[trap] = io.now
		local held = holds(trap, io, falls, force)
		trap.held = if held then math.max(held, trap:share(io.now)) else nil
	end
end

return Blows
