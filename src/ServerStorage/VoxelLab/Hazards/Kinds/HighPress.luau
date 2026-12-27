--!strict
-- A press under a high ceiling: a giant stands under it with his arms up. It comes down on all that is on the plate, and nothing is left of a
-- man. What is hard costs it force: somewhere in a giant it comes to rest, stands on him for a moment and rises again. Whoever stands
-- beside him under it has been lucky.

local VoxelLab = script.Parent.Parent.Parent
local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local World = require(VoxelLab.World)
local Blows = require(script.Parent.Parent.Blows)
local Trap = require(script.Parent.Parent.Trap)

local HEAD = 1.8 -- studs, thickness of the plate that comes down
local DOWN = 4 -- studs above the ground that it and what it hangs on are in the way
-- What it breaks until it stands still, from above: durability times cubic studs times how dense that is. A whole Ravager has 20800. Of a
-- Colossus it takes the head and the shoulders, and rests above his heart; the second one reaches that.
local FORCE = 27000
local SLICE, EVERY = 0.25, 3 -- studs, height of a layer; one voxel of so many is looked at
local HARDEST = 255 -- durability of a plate
local HELPED = 3 -- times as much at most that a part of him bears because of the rest
local EARLY = 0.15 -- seconds before it falls at which it is known who holds it up, so that every screen knows it in time
local ASK, SETTLED = 0.1, 1 / 30 -- seconds between two looks at that; and after which the last step of its way has been swept

local WEIGHT = table.clone(Blows.WEIGHT)
WEIGHT.jars = 1 -- a giant staggers as well

-- The share of its way at which what stands on the plate now would hold it up; nil: nothing does.
local function holds(trap: Trap.Trap, io: Trap.Io): number?
	local size, force = trap.size, trap.set.force
	local layers, most = {} :: { [number]: number }, 0
	for _, body in io.bodies do
		local s, kit = body.character.structure, body.character.kit
		local grid = s.grid
		local volume = grid.voxelSize ^ 3
		if grid.count * volume * HARDEST < force / 2 or Trap.gap(trap:areas()[1], body.character.now.frame.Position) > 2 * (kit.radius or 1) then
			continue -- a man does not count
		end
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
			return math.max(0, 1 - (layer + 1) * SLICE / size.Y)
		end
	end
	return nil
end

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
		local times, t = trap.times, io.now - (trap.began :: number)
		if t < times.Warning - EARLY or t >= times.Warning + times.Activation then
			return
		end
		local rests = if trap.held then HazardMotion.comes(trap.kind.name, times, trap.held) else math.huge
		if t >= rests then
			if t >= rests + SETTLED and trap.stop then
				trap.stop() -- it goes no farther, and what it has met is broken now
			end
		elseif io.now - (trap.asked[trap] or -math.huge) >= ASK then
			trap.asked[trap] = io.now
			local held = holds(trap, io)
			trap.held = if held then math.max(held, trap:share(io.now)) else nil
		end
	end,
	solid = function(trap: Trap.Trap)
		return if trap.state == "Active" and not trap.held then { { at = CFrame.identity, size = Vector3.new(trap.size.X, DOWN, trap.size.Z) } } else {}
	end,
}

return HighPress
